#!/usr/bin/env python3
"""Drive a fresh TOS at the keyboard on a headless OpenComputers machine.

WHY THIS EXISTS. Most of TODO's "Emulator checklist" items are not battery
material: they are shell sessions -- type a command, read what the screen
says, reboot, look again -- and the battery runs before the shell exists.
They stayed open because each one meant a person at Ocelot's window. This
runs the same kind of session from a script, on the same headless machine
headless-selftest.py uses (HeadlessTOS.java on Ocelot Brain), and reads the
answers off the real screen.

    python TOS-Dev/build/headless-session.py SCRIPT [--profile t3|t1]
        [--ram KB[,KB]] [--disk DIR] [--put PATH=TEXT] [--timeout SECS]
        [--os tos|openos] [--install-disk] [--boot-tier N]
        [--extra-disk DIR] [--extra-disk-tier N]
        [--floppy NAME=DIR]... [--floppy-in NAME]
        [--trace|--trace-ticks] [--keep] [--internet] [--geolyzer] [--transposer]
        [--robot [--robot-chest [--robot-rubbish]]]
        [--chip FILE [--chip-data TEXT]]
        [--arch 5.2|5.3|5.4]
        [--ocelot DIR] [--java PATH] [--javac PATH] [--config FILE]

A script is one step per line (HeadlessTOS.java's runScript lists them):
`wait SECS REGEX`, `gone SECS REGEX`, `maybe SECS REGEX` (run the next step
only if the text appears), `type TEXT` (\\n is Enter), `key NAME [N]`
(ctrl+q, f10, up, ...), `paste TEXT`, `click X Y [right]`, `touch X Y` (a click
with no release, which is all a screen block touched by hand sends),
`drag X Y X2 Y2 [X3 Y3 ...]`, `sleep SECS`, `mark NAME`,
`snap NAME`, `off SECS`, `powercycle`, `eject`, `insert NAME`, `pullcard`
(the internet card out of its slot), `pullcard KIND` / `putcard` (another
part of machine 1 out and in again: gpu, net, data, or disk, the one of --disk),
`resolution W H` (resize the screen
from outside, which raises the same screen_resized a real resize does),
`redin SIDE LEVEL` / `redout` (with --redstone: set what the card hears on
a side; print what it is emitting on each),
`bootraw` (with --raw-drive: the next boot is from that drive),
`bootaddr ADDRESS` (the next boot is from that disk),
`seat N` (with --seats 2: type at and read screen N from then on),
`machine N` (with --machines 2 or 3: the same, for that computer), and
`hostmv FROM TO` (rename a file on the boot disk from outside the machine,
e.g. take the kernel away to see the BIOS's K4). Two more are expanded here:

    firstboot [PASSWORD]   set root's password at First Boot Setup, skip the
                           tutorial, and wait for the shell prompt
    login USER PASSWORD    log in at the login screen, skipping the tour an
                           account's first login opens

Every round boots a FRESH copy of TOS-Release (unarmed: no battery), with
--disk copied in as a second disk at a fixed address, so TOS mounts it at
/mnt/disk_5e55 and a script can type paths on it. --profile t1 is a T1 CPU, GPU and screen
on one stick (192K unless --ram says otherwise) with no data card.

--floppy NAME=DIR (repeatable) adds a disk drive beside the case and a
floppy labelled NAME over a copy of DIR; TOS mounts a labelled disk at
/mnt/NAME. --floppy-in NAME is the one in the drive at power-on, and a
script swaps them with `eject` and `insert NAME` -- the multi-floppy
install flows, which a fixed second disk cannot reach.

--extra-disk DIR adds a THIRD disk (a copy of DIR; --extra-disk-tier 1-3, default
2 = 2 MB; 1 is too small for TOS), which OpenOS mounts at /mnt/e7a. With
--install-disk that is a machine with a boot drive, an install source and
somewhere else to put TOS: the installer's drive picker.

--os openos boots OpenOS instead -- the copy inside Ocelot's jar, with
OpenComputers' own Lua BIOS -- which is where a player installs TOS from.
--install-disk inserts a copy of TOS-Release as the second disk at a fixed
address, so OpenOS mounts it at /mnt/d15 and a script can type
`/mnt/d15/install.lua`. --boot-tier 2 makes the boot drive 2 MB.

Prints each step with its time (a `wait` after a `mark` also reports the
time since the mark, which is how timings come back), every beep the
machine makes as a `[beep]` line (a POST fault's beep code can be read off
a run), then every `snap`.
Each snap also leaves snap-NAME.colors in the run's work directory (keep
it with --keep): every cell's foreground/background as RRGGBB/RRGGBB, for
a check that needs a syntax colour, a selection or the cursor.
Exit: 0 the script completed, 5 a step failed -- the screen at that moment
is printed with the tail of kernel.log -- anything else the machine itself.
"""

from __future__ import annotations

import argparse
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent


def _load_selftest_driver():
    # The tool-finding and compile cache are headless-selftest.py's; one
    # copy, loaded by path because the hyphen rules out `import`.
    spec = importlib.util.spec_from_file_location("headless_selftest", HERE / "headless-selftest.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules.setdefault("headless_selftest", mod)
    spec.loader.exec_module(mod)
    return mod


hs = _load_selftest_driver()

DEFAULT_PASSWORD = "headless1"
# OpenOS mounts a disk at /mnt/<first three characters of its address>.
INSTALL_DISK_ADDRESS = "d15c0000-0000-4000-8000-000000000000"
# The --extra-disk: OpenOS mounts it at /mnt/e7a.
EXTRA_DISK_ADDRESS = "e7a00000-0000-4000-8000-000000000000"
# TOS mounts an unlabelled disk at /mnt/disk_<first four characters of its
# address> (kernel/init.lua sanitizeLabel). A random address would put
# --disk somewhere a script cannot name.
SESSION_DISK_ADDRESS = "5e550000-0000-4000-8000-000000000000"
OPENOS_PREFIX = "assets/opencomputers/loot/openos/"
OC_BIOS = "assets/opencomputers/lua/bios.lua"


def expand(lines: list[str]) -> list[str]:
    """Expand `firstboot` and `login` into the steps they stand for."""
    out: list[str] = []
    for raw in lines:
        line = raw.strip()
        word = line.split(None, 1)[0] if line else ""
        if word == "firstboot":
            parts = line.split()
            pw = parts[1] if len(parts) > 1 else DEFAULT_PASSWORD
            out += [
                "# firstboot: root's password, then skip the tutorial",
                "wait 120 New password:",
                f"type {pw}\\n",
                f"type {pw}\\n",
                # The tour is NOT always there: a machine too small to load
                # it (768 KB, where the command line starts by itself) goes
                # straight to the prompt, and waiting only for the tour
                # timed out on exactly the machines floorcheck measures.
                # root@tos:/$ in the panels shell, root:/$ in the CLI.
                r"wait 60 root(@\S+)?:\S*\$|Welcome to TOS v",
                "maybe 1 Welcome to TOS v",
                "key ctrl+q",
                r"maybe 5 Skip tutorial\?",
                "type y",
                r"wait 30 root(@\S+)?:\S*\$",
            ]
        elif word == "login":
            parts = line.split()
            if len(parts) != 3:
                raise ValueError(f"login takes USER PASSWORD: {line!r}")
            prompt = rf"{re.escape(parts[1])}(@\S+)?:\S*[$#]"
            out += [
                f"# login {parts[1]}",
                "wait 120 (?i)(login|username|user name):",
                f"type {parts[1]}\\n",
                "wait 15 (?i)password:",
                f"type {parts[2]}\\n",
                # An account's first login opens its tour; skip it if so.
                f"wait 60 {prompt}|Welcome to TOS v",
                "maybe 1 Welcome to TOS v",
                "key ctrl+q",
                r"maybe 5 Skip tutorial\?",
                "type y",
                f"wait 60 {prompt}",
            ]
        else:
            out.append(raw.rstrip("\r\n"))
    return out


def stage_boot(boot: Path, release: Path, put: list[str] | None) -> None:
    """A fresh copy of `release` at `boot`, unarmed, with PATH=TEXT puts."""
    shutil.copytree(release, boot)
    marker = boot / "etc" / "selftest.on"
    if marker.exists():
        marker.unlink()
    for spec in put or []:
        path, sep, text = spec.partition("=")
        if not sep or not path.startswith("/") or ".." in path.split("/"):
            raise ValueError(f"--put takes /ABSOLUTE/PATH=TEXT: {spec!r}")
        target = boot / path.lstrip("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")


def stage(run: Path, release: Path, disk: Path | None,
          put: list[str] | None = None) -> tuple[Path, Path | None, Path]:
    """A fresh, UNARMED machine: no /etc/selftest.on, so no battery runs.

    `put` is PATH=TEXT pairs written onto the boot disk first -- a boot.cfg
    to try a profile, a config file a checklist item needs.
    """
    boot, work = run / "boot", run / "work"
    stage_boot(boot, release, put)
    staged = None
    if disk is not None:
        staged = run / "disk"
        shutil.copytree(disk, staged)
    work.mkdir()
    return boot, staged, work


FLOPPY_NAME = re.compile(r"^[A-Za-z0-9_-]{1,32}$")


def stage_floppies(run: Path, specs: list[str], floppy_in: str | None) -> list[str]:
    """Copy each NAME=DIR floppy into the run and return the runner's args.

    A copy, like --disk: a session writes to its floppies (an install
    stages, a picker leaves a marker), and the source folder -- often the
    published pack -- must come back untouched.
    """
    out: list[str] = []
    names: set[str] = set()
    for spec in specs:
        name, sep, src = spec.partition("=")
        if not sep or not FLOPPY_NAME.match(name):
            raise ValueError(f"--floppy takes NAME=DIR with a plain NAME: {spec!r}")
        if name in names:
            raise ValueError(f"--floppy {name} given twice")
        if not Path(src).is_dir():
            raise ValueError(f"--floppy {name}: no directory at {src}")
        names.add(name)
        dest = run / "floppies" / name
        shutil.copytree(src, dest)
        out += ["--floppy", f"{name}={dest}"]
    if floppy_in is not None:
        if floppy_in not in names:
            raise ValueError(f"--floppy-in {floppy_in}: no --floppy by that name")
        out += ["--floppy-in", floppy_in]
    return out


def stage_openos(run: Path, jar: Path) -> tuple[Path, Path, Path]:
    """A fresh OpenOS boot disk from the jar's loot copy: (boot, work, bios)."""
    import zipfile
    boot, work = run / "boot", run / "work"
    boot.mkdir(parents=True)
    work.mkdir()
    with zipfile.ZipFile(jar) as z:
        for name in z.namelist():
            if name.startswith(OPENOS_PREFIX) and not name.endswith("/"):
                rel = name[len(OPENOS_PREFIX):]
                if not rel or ".." in rel.split("/"):
                    continue
                target = boot / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(z.read(name))
        bios = work / "oc-bios.lua"
        bios.write_bytes(z.read(OC_BIOS))
    return boot, work, bios


def main(argv: list[str] | None = None) -> int:
    # Screens are box-drawing and Unicode; a Windows console or pipe defaults
    # to cp1252 and would crash printing the first frame.
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("script", help="the steps to run")
    ap.add_argument("--profile", choices=["t3", "t1"], default="t3")
    ap.add_argument("--ram", help="memory sticks in KB, e.g. 256 or 384,384 "
                    "(192/256/384/512/768/1024; default 1024,1024, or 192 for t1)")
    ap.add_argument("--disk", help="a folder to insert as a second disk (copied first)")
    ap.add_argument("--os", choices=["tos", "openos"], default="tos",
                    help="what boots: a fresh TOS-Release (default), or OpenOS from the jar")
    ap.add_argument("--install-disk", action="store_true",
                    help="insert a copy of TOS-Release as the second disk, mounted by "
                         "OpenOS at /mnt/d15")
    ap.add_argument("--extra-disk", help="a folder to insert as a THIRD disk (copied first); with "
                    "--os openos it mounts at /mnt/e7a")
    ap.add_argument("--extra-disk-tier", choices=["1", "2", "3"], default="2",
                    help="the third disk's tier (1 = 1 MB, too small for TOS; 2 = 2 MB; 3 = 4 MB)")
    ap.add_argument("--boot-tier", choices=["1", "2", "3"], default="3",
                    help="the boot drive's tier (3 = 4 MB, 2 = 2 MB)")
    ap.add_argument("--put", action="append", metavar="PATH=TEXT",
                    help="write TEXT to PATH on the boot disk before it boots, e.g. "
                         "--put '/etc/boot.cfg=return { ui = \"cli\" }' (repeatable)")
    ap.add_argument("--timeout", type=float, default=600.0, help="seconds for the whole script (600)")
    ap.add_argument("--trace", action="store_true", help="keep every distinct screen in frames.txt")
    ap.add_argument("--trace-ticks", action="store_true",
                    help="like --trace, but looking every tick instead of every fifth: "
                    "what a player sees of something as quick as the BIOS's POST")
    ap.add_argument("--keep", action="store_true", help="keep the run directory even on success")
    ap.add_argument("--internet", action="store_true", help="give the machine an internet card")
    ap.add_argument("--line", action="store_true",
                    help="with --machines 3: 1 is wired, 3 has only a radio, 2 has both, "
                         "so 1 and 3 cannot hear each other")
    ap.add_argument("--raw-drive", action="store_true",
                    help="an unmanaged drive in the third disk's slot, sectors and no filesystem")
    ap.add_argument("--readonly-boot", action="store_true",
                    help="boot from a locked disk, which is read-only the way a loot disk is")
    ap.add_argument("--tape", action="store_true",
                    help="a tape drive beside the (first) machine, with a blank tape in it")
    ap.add_argument("--geolyzer", action="store_true",
                    help="a stand-in geolyzer over a small built-in site")
    ap.add_argument("--robot", action="store_true",
                    help="a stand-in robot component, printing each block it places")
    ap.add_argument("--chip", metavar="FILE",
                    help="a robot with no OS, booting FILE from its EEPROM, wireless on both "
                         "ends; it says where it ended up as the run ends")
    ap.add_argument("--chip-data", metavar="TEXT",
                    help="with --chip: the EEPROM's data field, as `flash --data` leaves it")
    ap.add_argument("--arch", choices=["5.2", "5.3", "5.4"],
                    help="the main machine's CPU architecture (default: OC's, Lua 5.3); "
                         "sets TOS_HEADLESS_ARCH for HeadlessTOS.java")
    ap.add_argument("--transposer", action="store_true",
                    help="a stand-in transposer with a small chest to the north")
    ap.add_argument("--redstone", action="store_true",
                    help="a Tier 1 redstone card; steps `redin SIDE LEVEL` and `redout`")
    ap.add_argument("--robot-chest", action="store_true",
                    help="with --robot: starts empty, with an inventory controller and a chest")
    ap.add_argument("--robot-rubbish", action="store_true",
                    help="with --robot-chest: a pickaxe, and four blocks in the way of the test hut")
    ap.add_argument("--release", metavar="DIR",
                    help="boot a copy of DIR instead of TOS-Release (a stripped tree, say)")
    ap.add_argument("--machines", choices=["1", "2", "3"], default="1",
                    help="2 or 3: more computers, each with its own fresh TOS, joined by "
                         "network cards and one relay; `machine N` picks which one")
    ap.add_argument("--peer-disk", metavar="DIR",
                    help="like --disk, a copy of DIR as a second disk in each EXTRA machine")
    ap.add_argument("--peer-put", action="append", metavar="PATH=TEXT",
                    help="like --put, onto each EXTRA machine's disk (repeatable)")
    ap.add_argument("--seats", choices=["1", "2"], default="1",
                    help="2 adds a second GPU, screen and keyboard: two seats, picked by `seat N`")
    ap.add_argument("--floppy", action="append", metavar="NAME=DIR",
                    help="a floppy labelled NAME over a copy of DIR, swapped through a disk "
                         "drive by the script's `eject` / `insert NAME` steps; TOS mounts it "
                         "at /mnt/NAME (repeatable)")
    ap.add_argument("--floppy-in", metavar="NAME", help="the floppy in the drive at power-on")
    ap.add_argument("--ocelot", help="Ocelot Desktop's jar, or the folder holding it")
    ap.add_argument("--java", help="the java to run the machine on")
    ap.add_argument("--javac", help="the javac to compile the runner with")
    ap.add_argument("--config", help="an OpenComputers.conf (default: the one beside the jar)")
    args = ap.parse_args(argv)
    if args.release:
        hs.RELEASE = Path(args.release).resolve()

    script = Path(args.script)
    if not script.is_file():
        print(f"error: no script at {script}", file=sys.stderr)
        return 1
    if not (hs.RELEASE / "init.lua").is_file():
        print("error: TOS-Release not found -- run `python tos.py build` first", file=sys.stderr)
        return 1
    jar = hs.find_jar(args.ocelot)
    java, javac = hs.find_java(args.java), hs.find_javac(args.javac)
    if not jar or not java or not javac:
        print("error: needs Ocelot Desktop's jar (--ocelot), a JDK and a Java; "
              "see headless-selftest.py --help", file=sys.stderr)
        return 1
    try:
        steps = expand(script.read_text(encoding="utf-8").splitlines())
        classes = hs.compile_runner(javac, jar)
    except (ValueError, RuntimeError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1

    if args.install_disk and args.disk:
        print("error: --install-disk and --disk both name the second disk", file=sys.stderr)
        return 1
    run = Path(tempfile.mkdtemp(prefix="tos-session-"))
    bios = hs.RELEASE / "bios.lua"
    disk_src = hs.RELEASE if args.install_disk else (Path(args.disk) if args.disk else None)
    try:
        if args.os == "openos":
            boot, work, bios = stage_openos(run, jar)
            disk = None
            if disk_src is not None:
                disk = run / "disk"
                shutil.copytree(disk_src, disk)
        else:
            boot, disk, work = stage(run, hs.RELEASE, disk_src, args.put)
        peers = range(2, int(args.machines) + 1)
        for n in peers:
            if args.os != "tos":
                raise ValueError("--machines boots TOS on every machine")
            stage_boot(run / f"boot{n}", hs.RELEASE, args.peer_put)
            if args.peer_disk:
                shutil.copytree(args.peer_disk, run / f"disk{n}")
        if not peers and (args.peer_disk or args.peer_put):
            raise ValueError("--peer-disk and --peer-put need --machines 2 or 3")
    except (ValueError, KeyError) as e:
        shutil.rmtree(run, ignore_errors=True)
        print(f"error: {e}", file=sys.stderr)
        return 1
    try:
        floppy_args = stage_floppies(run, args.floppy or [], args.floppy_in)
    except ValueError as e:
        shutil.rmtree(run, ignore_errors=True)
        print(f"error: {e}", file=sys.stderr)
        return 1
    (work / "script.txt").write_text("\n".join(steps) + "\n", encoding="utf-8")
    config = Path(args.config) if args.config else jar.parent / "OpenComputers.conf"
    cmd = [java, "-Xmx1G", "-cp", f"{classes}{os.pathsep}{jar}", "HeadlessTOS",
           "--boot", str(boot), "--bios", str(bios), "--work", str(work),
           "--timeout", str(args.timeout), "--profile", args.profile,
           "--script", str(work / "script.txt"), "--boot-tier", args.boot_tier]
    if args.extra_disk:
        extra = run / "disk3"
        shutil.copytree(args.extra_disk, extra)
        cmd += ["--disk2", str(extra), "--disk2-address", EXTRA_DISK_ADDRESS,
                "--disk2-tier", args.extra_disk_tier]
    if disk is not None:
        cmd += ["--disk", str(disk)]
    if args.install_disk:
        cmd += ["--disk-address", INSTALL_DISK_ADDRESS]
    elif disk is not None:
        cmd += ["--disk-address", SESSION_DISK_ADDRESS]
    if args.ram:
        cmd += ["--ram", args.ram]
    if config.is_file():
        shutil.copy2(config, work / "OpenComputers.conf")
        cmd += ["--config", str(work / "OpenComputers.conf")]
    if args.internet:
        cmd.append("--internet")
    if args.readonly_boot:
        cmd.append("--readonly-boot")
    if args.raw_drive:
        cmd.append("--raw-drive")
    if args.line:
        cmd.append("--line")
    if args.tape:
        cmd.append("--tape")
    if args.geolyzer:
        cmd.append("--geolyzer")
    if args.robot:
        cmd.append("--robot")
    if args.robot_chest:
        cmd.append("--robot-chest")
    if args.robot_rubbish:
        cmd.append("--robot-rubbish")
    if args.transposer:
        cmd.append("--transposer")
    if args.redstone:
        cmd.append("--redstone")
    if args.chip:
        cmd += ["--chip", str(Path(args.chip).resolve())]
        if args.chip_data:
            cmd += ["--chip-data", args.chip_data]
    if args.seats != "1":
        cmd += ["--seats", args.seats]
    for n in peers:
        cmd += ["--peer-boot", str(run / f"boot{n}")]
        if args.peer_disk:
            cmd += ["--peer-disk", str(run / f"disk{n}")]
    cmd += floppy_args
    if args.trace:
        cmd.append("--trace")
    if args.trace_ticks:
        cmd.append("--trace-ticks")
    stamp = hs.build_stamp(hs.RELEASE)
    print(f"release: build {stamp or '?'}   os: {args.os}   profile: {args.profile}   machine: {run}")

    try:
        env = dict(os.environ)
        if args.arch:
            env["TOS_HEADLESS_ARCH"] = args.arch
        done = subprocess.run(cmd, capture_output=True, text=True, errors="replace",
                              timeout=args.timeout + 60, env=env)
        code, out = done.returncode, done.stdout + done.stderr
    except subprocess.TimeoutExpired as e:
        code, out = 2, str(e.stdout or "") + "\n(the JVM itself had to be killed)"
    for line in out.splitlines():
        if line.startswith(("[step]", "[headless]", "[beep]", "[redstone]")):
            print(line)

    for snap in sorted(work.glob("snap-*.txt"), key=lambda p: p.stat().st_mtime):
        print(f"\n--- {snap.stem[5:]}")
        print(snap.read_text(encoding="utf-8", errors="replace").rstrip())
    if code != 0:
        print("\n--- screen when it stopped")
        print(hs.tail(work / "fail-screen.txt" if (work / "fail-screen.txt").exists()
                      else work / "screen.txt", 60).rstrip())
        print("--- kernel.log (last 30 lines)")
        print(hs.tail(boot / "var" / "log" / "kernel.log", 30))
        other = [l for l in out.splitlines() if not l.startswith(("[step]", "[headless]", "[beep]", "[redstone]"))]
        if other:
            print("--- runner output (last 20 lines)")
            print("\n".join(other[-20:]))
    if code == 0 and not args.keep:
        shutil.rmtree(run, ignore_errors=True)
    else:
        print(f"\nkept: {run}")
    return code


if __name__ == "__main__":
    sys.exit(main())
