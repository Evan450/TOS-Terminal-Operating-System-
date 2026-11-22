"""`tos.py build` keeps a release signature only while it still covers the build.

WHY THIS EXISTS. A build wipes TOS-Release, signature included, and
`tos.py selftest` builds before it boots. publish.ps1 checks main's
signature and THEN runs the battery, so a signed release was rebuilt
unsigned on its way out: on 2026-11-21 a `-Dev -Push` wiped the signature
before the main push in the same chain, and a main-only push would have
staged main unsigned, which bootstrap.lua refuses. cmd_build now puts the
old signature back and keeps it only if release_sig.lua still verifies it
against the rebuilt manifest. The real key cannot be used here; the
build and the verify are stood in for, and the scratch-copy run with a
throwaway key (sign, rebuild -> kept; change a file, rebuild -> dropped)
is in the commit that added this.
"""
from __future__ import annotations

import importlib.util
import subprocess
import sys
from pathlib import Path

DEV = Path(__file__).resolve().parent.parent


def _tos():
    spec = importlib.util.spec_from_file_location("tos_cli_build", DEV / "tos.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["tos_cli_build"] = mod
    spec.loader.exec_module(mod)
    return mod


def _setup(tmp_path, monkeypatch, verifies: bool, signed: bool = True, build_rc: int = 0):
    tos = _tos()
    release = tmp_path / "TOS-Release"
    (release / "tos").mkdir(parents=True)
    if signed:
        (release / "tos" / "system_manifest.sig").write_bytes(b"return { sig = 'x' }\n")
    monkeypatch.setattr(tos, "RELEASE", release)

    def fake_build():
        # What build-release does: the whole tree goes, then comes back.
        for p in sorted(release.rglob("*"), reverse=True):
            p.unlink() if p.is_file() else p.rmdir()
        (release / "tos").mkdir(parents=True, exist_ok=True)
        (release / "tos" / "system_manifest.lua").write_text("return {}\n")
        return build_rc

    calls = []

    def fake_run(cmd, **kw):
        calls.append(cmd)
        return subprocess.CompletedProcess(cmd, 0 if verifies else 1, "", "")

    monkeypatch.setattr(tos, "_build_release", fake_build)
    monkeypatch.setattr(tos.subprocess, "run", fake_run)
    return tos, release / "tos" / "system_manifest.sig", calls


def test_a_signature_that_still_verifies_survives_the_rebuild(tmp_path, monkeypatch):
    tos, sig, calls = _setup(tmp_path, monkeypatch, verifies=True)
    assert tos.cmd_build(None) == 0
    assert sig.read_bytes() == b"return { sig = 'x' }\n"
    assert calls and calls[0][-1] == "verify"


def test_a_signature_that_no_longer_verifies_is_dropped(tmp_path, monkeypatch):
    tos, sig, _ = _setup(tmp_path, monkeypatch, verifies=False)
    assert tos.cmd_build(None) == 0
    assert not sig.exists()
    assert not sig.with_suffix(".sig.tmp").exists()


def test_an_unsigned_release_stays_unsigned_and_nothing_is_verified(tmp_path, monkeypatch):
    tos, sig, calls = _setup(tmp_path, monkeypatch, verifies=True, signed=False)
    assert tos.cmd_build(None) == 0
    assert not sig.exists()
    assert calls == []


def test_a_failed_build_returns_its_code_and_restores_nothing(tmp_path, monkeypatch):
    tos, sig, calls = _setup(tmp_path, monkeypatch, verifies=True, build_rc=3)
    assert tos.cmd_build(None) == 3
    assert not sig.exists()
    assert calls == []


def test_sign_release_builds_before_it_signs(tmp_path, monkeypatch):
    # It used to sign whatever TOS-Release held. The build stamp carries the
    # git commit, so a build from before the last commit was signed, publish
    # rebuilt it, and the signature no longer covered it (2026-11-21).
    tos = _tos()
    order = []
    monkeypatch.setattr(tos, "cmd_build", lambda args: order.append("build") or 0)
    monkeypatch.setattr(tos, "passphrase_env", lambda: {})
    monkeypatch.setattr(tos, "run", lambda cmd, cwd, env=None: order.append(cmd[-1]) or 0)
    assert tos.cmd_sign_release(None) == 0
    assert order == ["build", "sign"]


def test_sign_release_signs_nothing_when_the_build_fails(tmp_path, monkeypatch):
    tos = _tos()
    order = []
    monkeypatch.setattr(tos, "cmd_build", lambda args: order.append("build") or 2)
    monkeypatch.setattr(tos, "run", lambda cmd, cwd, env=None: order.append(cmd[-1]) or 0)
    assert tos.cmd_sign_release(None) == 2
    assert order == ["build"]
