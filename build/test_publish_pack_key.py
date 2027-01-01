"""publish.ps1 -Utils lets out only a pack signed with the release key.

On 2026-12-31 a pack went public signed by a stranger's key: the passphrase
was mistyped, any passphrase derives a perfectly good key, and the publisher
printed "signed throughout by 07779c8d..." and carried on. TOS counts the key
as part of a package's name, so nothing installed from that pack can upgrade.

This runs the real publish.ps1 on a small made-up tree, without -Push, so it
never reaches the network. The script is not on the published branch, so the
tests skip there.

Run: pytest TOS-Dev/build/test_publish_pack_key.py
"""

from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[3] / "Working_Dir" / "tos-repo-push" / "publish.ps1"
SHELL = shutil.which("pwsh") or shutil.which("powershell")
pytestmark = [
    pytest.mark.skipif(not SCRIPT.exists(), reason="the publisher is not on the published branch"),
    pytest.mark.skipif(SHELL is None, reason="needs PowerShell"),
]

RELEASE, OTHER = "ab" * 32, "cd" * 32


def publish(tmp_path, keys, *flags, pin=f'local RELEASE_KEY = "{RELEASE}"\n'):
    """Run `publish.ps1 -Utils` over a pack with one package per key."""
    here = tmp_path / "Working_Dir" / "tos-repo-push"
    pack = tmp_path / "Minecraft" / "TOS-Extras" / "dist" / "optional-utilities"
    dev = tmp_path / "Minecraft" / "TOS-Dev"
    for d in (here, pack, dev):
        d.mkdir(parents=True)
    shutil.copy(SCRIPT, here)
    (dev / "bootstrap.lua").write_text(pin)
    (pack / "programs.cfg").write_text("{}\n")
    for i, key in enumerate(keys):
        d = pack / "disk1" / f"pkg{i}"
        d.mkdir(parents=True)
        (d / "package.lua").write_text("return {}\n")
        (d / "package.sig").write_text(f'return {{\n  ["v"] = 1,\n  ["key"] = "{key}",\n  ["signer"] = "discover"\n}}\n')
    done = subprocess.run([SHELL, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(here / "publish.ps1"),
                           "-Utils", *flags], capture_output=True, text=True, encoding="utf-8", errors="replace")
    # PowerShell colours an error, and wraps it with a | down the side.
    out = re.sub(r"\x1b\[[0-9;]*m|\|", " ", done.stdout + done.stderr)
    return done, " ".join(out.split()), (here / "staging").exists()


@pytest.mark.parametrize("keys, flags", [
    ([OTHER, OTHER], []),
    ([OTHER, OTHER], ["-Force"]),
    ([RELEASE, OTHER], []),
], ids=["all of it", "even with -Force", "one package"])
def test_another_key_is_refused(tmp_path, keys, flags):
    done, out, staged = publish(tmp_path, keys, *flags)
    assert done.returncode != 0 and not staged, out
    assert "not signed with the release key" in out and OTHER[:16] in out and "pack --sign" in out, out


def test_the_release_key_goes_through(tmp_path):
    # It stops later, at the index check: this is not a real pack.
    _, out, _ = publish(tmp_path, [RELEASE, RELEASE])
    assert "signed with the release key" in out and "not signed with" not in out, out


def test_no_key_to_compare_with_is_refused(tmp_path):
    done, out, staged = publish(tmp_path, [RELEASE], pin="-- nothing here\n")
    assert done.returncode != 0 and not staged and "RELEASE_KEY" in out, out
