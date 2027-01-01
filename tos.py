#!/usr/bin/env python3
"""tos - one entry point for working on TOS.

The tools were fine; the choreography was not. Building a release, building
the add-on pack, regenerating its index, signing a package and running the
suite all lived in different directories with different runtimes, so any
real task turned into a sequence of `cd`s that you had to remember in the
right order. This does not replace any of them -- it finds them, runs them
from the right place, and tells you what it ran.

    python tos.py test [--serial]     build, then the whole suite
    python tos.py build               strip TOS-Dev -> TOS-Release
    python tos.py pack [--sign]       build the add-on disks + repo index
    python tos.py sign <dir>|--all    sign package manifests
    python tos.py key                 print the public key you sign as
    python tos.py check               the drift-sensitive checks, quickly
    python tos.py emu [opts]          run TOS in this terminal, on an emulated
                                      machine that keeps its disk (--help)
    python tos.py selftest [opts]     build, then run the boot battery on a
                                      headless OpenComputers machine
    python tos.py floorcheck [opts]   build, then boot at every memory size the
                                      README names and check what it says
    python tos.py roadmap             regenerate the queue + ROADMAP.md
    python tos.py publish [args...]   hand off to the publisher (maintainer)

Run it from anywhere: every path is resolved from this file, not from the
working directory.
"""

from __future__ import annotations

import argparse
import getpass
import os
import shutil
import subprocess
import sys
from pathlib import Path

DEV = Path(__file__).resolve().parent
ROOT = DEV.parent

# TOS-Extras sits in one of two places and both are correct: a SIBLING of
# TOS-Dev in the monorepo, and INSIDE the repo root on the published dev
# branch (a contributor gets one clone, so a sibling would be outside it).
# Same rule run_tests.py follows; they must not disagree about where the
# add-ons are.
_SIBLING = ROOT / "TOS-Extras"
_NESTED = DEV / "TOS-Extras"
EXTRAS = _SIBLING if _SIBLING.is_dir() else _NESTED
RELEASE = ROOT / "TOS-Release"

WINDOWS = os.name == "nt"


class Fail(Exception):
    """A problem worth reporting plainly rather than as a traceback."""


def say(msg: str) -> None:
    # Flushed: the tools run() starts write to the same terminal unbuffered.
    print(f"==> {msg}", flush=True)


def run(cmd: list[str], cwd: Path, env: dict | None = None) -> int:
    """Run a child process, echoing exactly what is being run and where.

    Echoed because the point of this script is to stop people memorising
    the choreography -- printing it means they can still learn it, and can
    reproduce a failure without this wrapper.
    """
    printable = " ".join(cmd)
    print(f"    $ {printable}")
    print(f"      (in {cwd})")
    completed = subprocess.run(cmd, cwd=str(cwd), env=env)
    return completed.returncode


def need(tool: str, hint: str) -> None:
    if shutil.which(tool) is None:
        raise Fail(f"{tool!r} is not on PATH.\n       {hint}")


def need_extras() -> Path:
    if not (EXTRAS / "build" / "build-disk.lua").is_file():
        raise Fail(
            f"no add-on source at {EXTRAS}.\n"
            "       TOS-Extras is a sibling of TOS-Dev in the monorepo and\n"
            "       lives inside the repo root on the dev branch; neither was found."
        )
    return EXTRAS


def read_masked(prompt: str, getch, out, newline: str = "\n") -> str:
    """Read a line from `getch`, echoing one * per character typed.

    getpass echoed nothing at all, so there was no telling whether the
    passphrase had been typed, or a paste had landed, before Enter was
    pressed. Backspace takes a character (and its *) back; Ctrl+C stops;
    other control keys are ignored, and so is the second code an arrow or
    function key sends on Windows. (build/test_tospy_secret.py)
    """
    out.write(prompt)
    out.flush()
    chars: list[str] = []
    while True:
        ch = getch()
        if ch in ("\r", "\n"):
            break
        if ch == "\x03":
            raise KeyboardInterrupt
        if ch in ("", "\x04", "\x1a") and not chars:
            raise EOFError
        if ch in ("\x00", "\xe0"):
            getch()
            continue
        if ch in ("\b", "\x7f"):
            if chars:
                chars.pop()
                out.write("\b \b")
                out.flush()
            continue
        if ch < " ":
            continue
        chars.append(ch)
        out.write("*")
        out.flush()
    out.write(newline)
    out.flush()
    return "".join(chars)


def ask_secret(prompt: str) -> str:
    """A passphrase from the terminal, shown as stars; getpass when stdin is
    not a terminal (a pipe, or Git Bash's mintty, which is not a console)."""
    if not sys.stdin.isatty():
        return getpass.getpass(prompt)
    if os.name == "nt":
        import msvcrt
        return read_masked(prompt, msvcrt.getwch, sys.stdout)
    import termios
    import tty
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setraw(fd)
        return read_masked(prompt, lambda: sys.stdin.read(1), sys.stdout, "\r\n")
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)


def passphrase_env() -> dict:
    """Environment carrying the signing passphrase, prompting if needed.

    Never taken from argv, and only a * per character reaches the screen.
    The key is DERIVED from this string rather than stored, so it is the
    private key: argv reaches shell history, `ps` output and CI logs.
    """
    env = dict(os.environ)
    if not env.get("TOS_SIGNING_PASSPHRASE"):
        try:
            entered = ask_secret("Signing passphrase (shown as *): ")
        except (EOFError, KeyboardInterrupt):
            raise Fail("no passphrase given.")
        if not entered:
            raise Fail("no passphrase given.")
        env["TOS_SIGNING_PASSPHRASE"] = entered

    # The publisher label SALTS the key, so it is not optional and not
    # cosmetic: the same passphrase under a different label derives a
    # different identity. Prompted plainly rather than masked -- it is
    # public, printed in the repo README beside the key people trust --
    # but it is asked for, because silently defaulting it would be a way
    # to publish under a key nobody recognises and not notice.
    if not (env.get("TOS_SIGNING_NAME") or "").strip():
        try:
            label = input("Publisher label (salts the key, e.g. discover): ").strip()
        except (EOFError, KeyboardInterrupt):
            raise Fail("no publisher label given.")
        if not label:
            raise Fail("no publisher label given. It salts the key; there is no default.")
        env["TOS_SIGNING_NAME"] = label
    return env


# ── Commands ─────────────────────────────────────────────────────────

def cmd_test(args) -> int:
    """Build the release, then run the whole suite.

    Building first because several tests read TOS-Release, not the source:
    test_release_budget weighs it against a 2 MB drive. Run against a stale
    build, the suite passed for a day of commits that had taken the real
    release past its budget, and build-99ad262 shipped over it (TODO, THE
    RAM FLOOR IS 1 MB). A build takes about two seconds.
    """
    if not args.no_build:
        say("build")
        rc = cmd_build(args)
        if rc != 0:
            return rc
        print()
    extra = ["--serial"] if args.serial else []
    return run([sys.executable, "run_tests.py", *extra, *args.rest], cwd=DEV)


def _build_release() -> int:
    if WINDOWS and (DEV / "build" / "build-release.cmd").is_file():
        need("lua", "install with:  winget install DEVCOM.Lua")
        return run(["cmd", "/c", str(DEV / "build" / "build-release.cmd")], cwd=ROOT)
    need("bash", "use Git Bash, or run build/build-release.cmd directly")
    need("lua", "install with:  winget install DEVCOM.Lua")
    return run(["bash", "build/build-release.sh"], cwd=DEV)


def cmd_build(args) -> int:
    # A build wipes TOS-Release, signature included (release_sig.lua). That
    # is right when the release changed and wrong when it did not: `tos.py
    # selftest` rebuilds before it boots, and publish.ps1 runs it for main
    # AFTER checking the signature, so a signed release was rebuilt unsigned
    # on its way out. The 2026-11-21 publish hit it (`-Dev -Push` wiped the
    # signature, and the main push that followed stopped); a main-only push
    # would have gone through the gate and published main unsigned, which
    # bootstrap.lua refuses. The build is deterministic, so put the old
    # signature back and keep it only if it still verifies against the new
    # manifest: it never outlives the manifest it covers.
    sig = RELEASE / "tos" / "system_manifest.sig"
    kept = sig.read_bytes() if sig.is_file() else None
    rc = _build_release()
    if rc != 0 or kept is None or not sig.parent.is_dir():
        return rc
    tmp = sig.with_suffix(".sig.tmp")
    tmp.write_bytes(kept)
    os.replace(tmp, sig)
    verified = subprocess.run(["lua", "build/release_sig.lua", "verify"], cwd=str(DEV),
                              capture_output=True, text=True, errors="replace")
    if verified.returncode == 0:
        print("  kept the release signature: it still covers this build")
    else:
        sig.unlink()
        print("  the release changed, so its old signature was dropped; "
              "`python tos.py sign-release` signs this build")
    return rc


def cmd_pack(args) -> int:
    extras = need_extras()
    need("lua", "install with:  winget install DEVCOM.Lua")
    env = passphrase_env() if args.sign else None
    build = ["lua", "build/build-disk.lua"] + (["--sign"] if args.sign else [])
    if args.other_key:
        build.append("--other-key")
    rc = run(build, cwd=extras, env=env)
    if rc != 0:
        return rc
    # The index is not optional bookkeeping: `pkg fetch` reads it, and a
    # pack whose index was not regenerated advertises the previous build.
    return run(["lua", "build/make-repo-index.lua"], cwd=extras)


def cmd_sign(args) -> int:
    extras = need_extras()
    need("lua", "install with:  winget install DEVCOM.Lua")
    targets = list(args.targets)
    if args.all:
        targets.append("--all")
    if not targets:
        raise Fail("give a package directory, or --all.\n"
                   "       e.g. python tos.py sign modules/mything")
    return run(["lua", "build/sign-package.lua", *targets],
               cwd=extras, env=passphrase_env())


def cmd_key(args) -> int:
    extras = need_extras()
    need("lua", "install with:  winget install DEVCOM.Lua")
    return run(["lua", "build/sign-package.lua", "--key"],
               cwd=extras, env=passphrase_env())


def cmd_sign_release(args) -> int:
    # Build first, so what is signed is THIS tree. It signed whatever was in
    # TOS-Release, and the build stamp carries the git HEAD: on 2026-11-21 the
    # operator signed a build made before the last commit, publish rebuilt
    # for its boot battery, the stamp in init.lua differed, and the
    # signature (correctly) no longer covered the release. Commit nothing
    # between this and `publish.ps1 -Push`.
    need("lua", "install with:  winget install DEVCOM.Lua")
    say("build")
    rc = cmd_build(args)
    if rc != 0:
        return rc
    print()
    say("sign")
    return run(["lua", "build/release_sig.lua", "sign"], cwd=DEV, env=passphrase_env())


def cmd_verify_release(args) -> int:
    need("lua", "install with:  winget install DEVCOM.Lua")
    return run(["lua", "build/release_sig.lua", "verify"], cwd=DEV)


def cmd_check(args) -> int:
    """The checks that catch a generated artifact drifting from its source.

    Everything here is also in the suite; this is the fast subset for
    "did I forget to regenerate something", which is the failure this
    project keeps having.
    """
    checks: list[tuple[str, list[str], Path]] = [
        ("release manifest digests", ["lua", "usr/lib/tests/test_manifest_digests.lua"], DEV),
        ("manifest completeness", ["lua", "usr/lib/tests/test_manifest_completeness.lua"], DEV),
        ("release excludes", ["lua", "usr/lib/tests/test_release_excludes.lua"], DEV),
    ]
    if (EXTRAS / "build" / "test_repo_index.lua").is_file():
        checks.append(("add-on repo index", ["lua", "build/test_repo_index.lua"], EXTRAS))
    # Versions agree with their libraries, 0.x stays off the pack, and a
    # version bumped past the signed pack carries its release note.
    if (EXTRAS / "build" / "test_addon_versions.lua").is_file():
        checks.append(("add-on versions + release notes",
                       ["lua", "build/test_addon_versions.lua"], EXTRAS))
    if (DEV / "todo_index.py").is_file():
        checks.append(("open queue freshness", [sys.executable, "todo_index.py", "--check"], DEV))
    if (DEV / "build" / "make_roadmap.py").is_file():
        checks.append(("roadmap freshness", [sys.executable, "build/make_roadmap.py", "--check"], DEV))
    if (DEV / "build" / "make_manual_toc.py").is_file():
        checks.append(("MANUAL contents list",
                       [sys.executable, "build/make_manual_toc.py", "--check"], DEV))
    if (DEV / "build" / "make_apiref.py").is_file():
        checks.append(("API reference + tier marks",
                       [sys.executable, "build/make_apiref.py", "--check"], DEV))
    # Advisory: says whether the Irradiated Circuits loot disk is this
    # release, and exits 0 either way -- the mod is its own repo.
    if (DEV / "build" / "check_lootdisk.py").is_file():
        checks.append(("loot disk (Irradiated Circuits)",
                       [sys.executable, "build/check_lootdisk.py"], DEV))

    need("lua", "install with:  winget install DEVCOM.Lua")
    worst = 0
    for label, cmd, cwd in checks:
        say(label)
        rc = run(cmd, cwd=cwd)
        worst = worst or rc
        print()
    print("OK" if worst == 0 else "Some checks failed - see above.")
    return worst


def cmd_selftest(args) -> int:
    """Build the release, then boot it on a headless machine with the battery.

    Building first is the point: a round that tests a stale TOS-Release
    reports on code you no longer have, which is the failure sync-emulator.py
    was written to stop.
    """
    if not args.no_build:
        say("build")
        rc = cmd_build(args)
        if rc != 0:
            return rc
        print()
    say("boot battery on a headless machine")
    cmd = [sys.executable, "build/headless-selftest.py"]
    for name in ("ocelot", "checks", "only", "timeout"):
        value = getattr(args, name)
        if value is not None:
            cmd += [f"--{name}", str(value)]
    for name in ("no_screen", "internet", "keep"):
        if getattr(args, name):
            cmd.append("--" + name.replace("_", "-"))
    return run(cmd, cwd=DEV)


def cmd_emu(rest: list[str]) -> int:
    """TOS in this terminal. Every option is term-emulator.py's own.

    It does not build first, unlike selftest: what it boots is the person's
    machine, which only changes when they ask (--update).
    """
    return subprocess.run([sys.executable, str(DEV / "build" / "term-emulator.py"), *rest]).returncode


def cmd_floorcheck(args) -> int:
    """Build the release, then check the README's memory claims on it.

    Building first for the reason selftest does: a check of a stale
    TOS-Release measures code you no longer have -- and the figures it
    checks are the ones a player buys memory sticks by.
    """
    if not args.no_build:
        say("build")
        rc = cmd_build(args)
        if rc != 0:
            return rc
        print()
    say("the README's memory claims, on headless machines")
    cmd = [sys.executable, "build/floorcheck.py"]
    if args.only:
        cmd += ["--only", args.only]
    if args.jobs is not None:
        cmd += ["--jobs", str(args.jobs)]
    if args.keep:
        cmd.append("--keep")
    return run(cmd, cwd=DEV)


def cmd_roadmap(args) -> int:
    # Maintainer-only: TODO.txt and these generators are deliberately not
    # published, so a contributor will not have them. Say that rather than
    # failing with a bare "file not found".
    if not (DEV / "todo_index.py").is_file():
        raise Fail("todo_index.py is not present.\n"
                   "       The working notes it reads are maintainer-only and are\n"
                   "       not published; ROADMAP.md ships already generated.")
    rc = run([sys.executable, "todo_index.py"], cwd=DEV)
    if rc != 0:
        return rc
    return run([sys.executable, "build/make_roadmap.py"], cwd=DEV)


def cmd_publish(args) -> int:
    # The publisher lives outside the repo (it holds the maintainer's
    # workflow, not the project's), so this is a convenience for one person
    # and must degrade clearly for everyone else.
    script = ROOT.parent / "Working_Dir" / "tos-repo-push" / "publish.ps1"
    if not script.is_file():
        raise Fail(f"no publisher at {script}.\n"
                   "       Publishing is a maintainer workflow and is not part of\n"
                   "       this repository.")
    shell = "pwsh" if shutil.which("pwsh") else "powershell"
    return run([shell, "-NoProfile", "-File", str(script), *args.rest],
               cwd=script.parent)


def main() -> int:
    p = argparse.ArgumentParser(
        prog="tos", description="One entry point for working on TOS.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="Paths resolve from this file, so it works from any directory.")
    sub = p.add_subparsers(dest="cmd", required=True)

    t = sub.add_parser("test", help="build, then run the whole test suite")
    t.add_argument("--serial", action="store_true", help="no parallelism")
    t.add_argument("--no-build", action="store_true", help="test TOS-Release as it is")
    t.add_argument("rest", nargs="*", help="passed through to run_tests.py")
    t.set_defaults(fn=cmd_test)

    b = sub.add_parser("build", help="strip TOS-Dev into TOS-Release")
    b.set_defaults(fn=cmd_build)

    k = sub.add_parser("pack", help="build the add-on disks and repo index")
    k.add_argument("--sign", action="store_true", help="sign every manifest")
    k.add_argument("--other-key", action="store_true",
                   help="with --sign: a pack of your own, signed with a key that is not the release's")
    k.set_defaults(fn=cmd_pack)

    s = sub.add_parser("sign", help="sign package manifests in place")
    s.add_argument("targets", nargs="*", help="package directories")
    s.add_argument("--all", action="store_true", help="every discovered package")
    s.set_defaults(fn=cmd_sign)

    y = sub.add_parser("key", help="print the public key you sign as")
    y.set_defaults(fn=cmd_key)

    g = sub.add_parser("sign-release", help="build TOS-Release and sign it, so main can be published")
    g.set_defaults(fn=cmd_sign_release)

    v = sub.add_parser("verify-release", help="is TOS-Release signed, and valid?")
    v.set_defaults(fn=cmd_verify_release)

    c = sub.add_parser("check", help="fast drift checks (generated vs source)")
    c.set_defaults(fn=cmd_check)

    e = sub.add_parser("selftest", help="build, then run the boot battery headlessly")
    e.add_argument("--no-build", action="store_true", help="test TOS-Release as it is")
    e.add_argument("--ocelot", help="Ocelot Desktop's jar, or the folder holding it")
    e.add_argument("--checks", help="a folder of checks to run instead of the battery's")
    e.add_argument("--only", help="only the checks whose names start with this")
    e.add_argument("--no-screen", action="store_true", help="skip checks that draw")
    e.add_argument("--internet", action="store_true", help="give the machine an internet card")
    e.add_argument("--timeout", type=float, help="seconds before a round counts as stuck")
    e.add_argument("--keep", action="store_true", help="keep the machine's directory")
    e.set_defaults(fn=cmd_selftest)

    # Listed here, run above: argparse will not hand a subcommand's options on
    # untouched (REMAINDER refuses one that comes first).
    sub.add_parser("emu", help="run TOS in this terminal (emu --help)")

    f = sub.add_parser("floorcheck", help="build, then check the README's memory floors")
    f.add_argument("--no-build", action="store_true", help="test TOS-Release as it is")
    f.add_argument("--only", help="sizes in KB, comma-separated (e.g. 768,1024)")
    f.add_argument("--jobs", type=int, help="machines at once (default 3)")
    f.add_argument("--keep", action="store_true", help="keep every machine's directory")
    f.set_defaults(fn=cmd_floorcheck)

    r = sub.add_parser("roadmap", help="regenerate the queue and ROADMAP.md")
    r.set_defaults(fn=cmd_roadmap)

    u = sub.add_parser("publish", help="hand off to the publisher (maintainer)")
    u.add_argument("rest", nargs="*", help="passed through to publish.ps1")
    u.set_defaults(fn=cmd_publish)

    if sys.argv[1:2] == ["emu"]:
        return cmd_emu(sys.argv[2:])
    args = p.parse_args()
    try:
        return args.fn(args)
    except Fail as e:
        print(f"error: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
