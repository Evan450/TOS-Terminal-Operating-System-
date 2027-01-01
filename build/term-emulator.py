#!/usr/bin/env python3
"""Run TOS in this terminal, on an emulated OpenComputers machine.

    python tos.py emu                 your machine, switched on
    python tos.py emu --fresh         a new one, thrown away when you leave
    python tos.py emu --update        bring TOS on your machine up to TOS-Release
    python tos.py emu --pack          with the Optional Utilities in the disk drive
    python tos.py emu --list          the machines you have

Type `shutdown` in TOS to leave. Ctrl+] opens the emulator's own menu on the
bottom row: quit, power, restart, floppies, a text copy of the screen.

WHY THIS EXISTS. Using TOS meant opening Ocelot Desktop's window, and the
headless tools beside this file only run a script and throw the machine away.
This is the same machine they use (HeadlessTOS.java: Ocelot Brain, the real
OpenComputers machine code with native Lua 5.3) with a person at it. It needs
Ocelot Desktop's jar, never its window.

Two halves. TerminalTOS.java runs the machine and draws its screen on the
terminal. This file owns the console: it reads raw key presses AND releases
(OpenComputers reports both, by the same scan codes Windows does), the mouse
and the terminal's size, and sends them to the other half as lines of text.

YOUR MACHINE is a folder, ~/.tos-emu/<name>, and the same machine every time:
    boot/          its disk, as plain files you can open and edit
    floppies/      its copies of the floppies it was given
    eeprom.lua     its BIOS, and eeprom.dat, what the BIOS remembers
    machine.json   its parts: --profile, --ram, --internet, --seats and
                   --boot-tier are remembered from the last time you gave them
    emulator.log   what the emulator had to say
To start over, delete the folder. --name NAME is a second machine.

THE SCREEN follows the terminal: TOS gets a screen of exactly as many cells,
up to the 160x50 of a Tier 3 screen (50x16 with --profile t1), and is told
when you resize. --size 80x25 pins it instead.

Windows only for now: the keyboard half speaks the Windows console's API. Any
console does (Windows Terminal, PowerShell, cmd, an SSH session into one);
Git Bash's own window is not a console.
"""

from __future__ import annotations

import argparse
import base64
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path
from typing import NamedTuple

HERE = Path(__file__).resolve().parent


def _load(name: str, file: str):
    """A neighbour by path: the hyphens in these names rule out `import`."""
    if name in sys.modules:
        return sys.modules[name]
    spec = importlib.util.spec_from_file_location(name, HERE / file)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


hs = _load("headless_selftest", "headless-selftest.py")
sync = _load("sync_emulator", "sync-emulator.py")

PACK = hs._EXTRAS / "dist" / "optional-utilities"
MIN_W, MIN_H = 50, 16          # a Tier 1 screen, the smallest TOS draws on
NAME = re.compile(r"^[A-Za-z0-9_-]{1,32}$")


class Problem(Exception):
    """Something to tell the person, without a traceback."""


# ── The machine's folder ─────────────────────────────────────────────

HARDWARE = {"profile": "t3", "ram": None, "internet": False, "seats": 1, "boot_tier": "3"}


class Box:
    """One emulated machine on disk."""

    def __init__(self, root: Path):
        self.root = root
        self.boot = root / "boot"
        self.work = root / "work"
        self.eeprom = root / "eeprom.lua"
        self.eeprom_data = root / "eeprom.dat"
        self.config = root / "machine.json"
        self.log = root / "emulator.log"
        self.parts: dict = dict(HARDWARE)
        self.identity = ""

    def exists(self) -> bool:
        return self.config.is_file()

    def create(self, release: Path) -> None:
        # machine.json last: a copy that was interrupted is not a machine,
        # and the next run starts it again instead of booting half a disk.
        if self.boot.exists() and any(self.boot.iterdir()):
            raise Problem(f"{self.root} has a disk in it but no machine.json, so it was never finished "
                          "or is not ours. Move it away, or pick another --name.")
        self.boot.parent.mkdir(parents=True, exist_ok=True)
        staging = self.root / "boot.new"
        if staging.exists():
            shutil.rmtree(staging)       # ours: only an interrupted create leaves it
        shutil.copytree(release, staging)
        # A release somebody armed would run the boot battery, not TOS.
        (staging / "etc" / "selftest.on").unlink(missing_ok=True)
        if self.boot.exists():
            self.boot.rmdir()
        staging.rename(self.boot)
        shutil.copy2(release / "bios.lua", self.eeprom)
        self.identity = str(uuid.uuid4())
        self.save()

    def load(self) -> None:
        try:
            data = json.loads(self.config.read_text(encoding="utf-8"))
            self.identity = data["identity"]
        except (ValueError, KeyError, TypeError) as e:
            raise Problem(f"{self.config} cannot be read ({e!r})")
        self.parts = {k: data.get(k, v) for k, v in HARDWARE.items()}

    def save(self) -> None:
        tmp = self.config.with_suffix(".json.tmp")
        tmp.write_text(json.dumps({"identity": self.identity, **self.parts}, indent=2) + "\n", encoding="utf-8")
        os.replace(tmp, self.config)

    def update(self, release: Path) -> list[str]:
        """TOS's own files from `release`; the person's are left alone."""
        # The chip follows only if it still holds the BIOS this disk came
        # with. One that somebody flashed themselves is theirs.
        old = self.boot / "bios.lua"
        ours = old.is_file() and old.read_bytes() == self.eeprom.read_bytes()
        changes = sync.sync_boot(release, self.boot, dry=False)
        new = (release / "bios.lua").read_bytes()
        if self.eeprom.read_bytes() != new:
            if ours:
                shutil.copy2(release / "bios.lua", self.eeprom)
                changes.append("  the EEPROM  (update)")
            else:
                changes.append("  the EEPROM was flashed by you, and was left as it is")
        return changes

    def add_floppy(self, name: str, source: Path) -> None:
        """A copy, kept: what the machine writes to a floppy stays on it, and
        the folder it came from (the published pack, say) is never touched."""
        if not NAME.match(name):
            raise Problem(f"--floppy takes NAME=DIR with a plain NAME: {name!r}")
        if not source.is_dir():
            raise Problem(f"--floppy {name}: no folder at {source}")
        dest = self.root / "floppies" / name
        if not dest.exists():
            staging = dest.with_name(name + ".new")
            if staging.exists():
                shutil.rmtree(staging)   # ours: only an interrupted copy leaves it
            shutil.copytree(source, staging)
            staging.rename(dest)

    def floppies(self) -> list[str]:
        d = self.root / "floppies"
        return sorted(p.name for p in d.iterdir() if p.is_dir() and NAME.match(p.name)) if d.is_dir() else []


def lock(box: Box):
    """One emulator to a machine: two would write the same disk. Held by the
    open file, so it goes when the process does, however that happens."""
    box.root.mkdir(parents=True, exist_ok=True)
    f = open(box.root / "lock", "a+b")
    try:
        if os.name == "nt":
            import msvcrt
            f.seek(0)
            msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        f.close()
        raise Problem(f"the machine {box.root.name!r} is already running in another terminal. "
                      "--name NAME starts a second one.")
    return f


# ── Keys ─────────────────────────────────────────────────────────────

class Key(NamedTuple):
    """A KEY_EVENT_RECORD: what the Windows console says about a key."""
    down: bool
    vk: int
    scan: int
    char: int
    state: int = 0


class Mouse(NamedTuple):
    x: int
    y: int
    buttons: int
    flags: int


class Focus(NamedTuple):
    gained: bool


ENHANCED, CTRL, ALT = 0x100, 0x04 | 0x08, 0x01 | 0x02
VK_MENU = 0x12
# LWJGL's codes ARE the keyboard's scan codes, with 0x80 added for the keys
# the PC/AT added (Windows' "enhanced" flag). These are the exceptions, and
# the arrow block by name: a terminal that makes up its key events (SSH, a
# web terminal) does not always flag those, and unflagged they are the
# number pad's.
BY_VK = {0x25: 203, 0x26: 200, 0x27: 205, 0x28: 208, 0x24: 199, 0x23: 207, 0x21: 201, 0x22: 209,
         0x2D: 210, 0x2E: 211, 0x90: 69, 0x13: 197, 0xA1: 54}
ESCAPE_CHAR, ESCAPE_CODE = 0x1D, 27          # Ctrl+]
# This many characters in one read were not typed, they were pasted: a
# terminal types a paste into the console key by key, all at once.
PASTE_AT = 8


def lwjgl(k: Key) -> int:
    if k.vk in BY_VK:
        return BY_VK[k.vk]
    if k.scan == 0x36:
        return 54                            # right Shift, flagged or not
    return (k.scan & 0x7F) | (0x80 if k.state & ENHANCED else 0)


def pasted_text(events: list) -> str | None:
    """The text of a burst of key events, or None if it was ordinary typing."""
    chars = []
    for e in events:
        if not isinstance(e, Key) or not e.char:
            continue
        # A character the keyboard has no key for arrives as Alt+number pad,
        # and the character itself on the release of Alt.
        if e.down and not (e.state & ALT and not e.state & CTRL) or (not e.down and e.vk == VK_MENU):
            if e.char < 0x20 and e.char not in (0x0A, 0x0D, 0x09):
                return None                  # Ctrl+something: a person, not a paste
            chars.append(e.char)
    if len(chars) < PASTE_AT:
        return None
    text = b"".join(c.to_bytes(2, "little") for c in chars).decode("utf-16-le", "replace")
    return text.replace("\r\n", "\n").replace("\r", "\n")


class Controls:
    """Turns console events into TerminalTOS commands, menu included."""

    def __init__(self, floppies: list[str] = (), seats: int = 1, shots: Path | None = None):
        self.floppies, self.seats, self.shots = list(floppies), seats, shots
        self.held: dict[int, int] = {}       # LWJGL code -> character, keys down now
        self.menu: str | None = None         # None, "main" or "floppy"
        self.message = False                 # a one-off line is on the bar
        self.swallow: set[int] = set()       # keys the menu took: their release is not TOS's
        self.buttons = 0
        self.at = (-1, -1)

    def feed(self, events: list) -> list[str]:
        out: list[str] = []
        text = pasted_text(events) if self.menu is None else None
        if text is not None:
            self._release_all(out)
            out.append("paste " + base64.b64encode(text.encode("utf-8")).decode("ascii"))
            events = [e for e in events if not isinstance(e, Key)]
        for e in events:
            if isinstance(e, Key):
                self._key(e, out)
            elif isinstance(e, Mouse):
                self._mouse(e, out)
            elif isinstance(e, Focus) and not e.gained:
                # The release of a key let go in another window never comes
                # here: Alt+Tab would leave Alt held down inside TOS.
                self._release_all(out)
        return out

    def _release_all(self, out: list[str]) -> None:
        for code, char in self.held.items():
            out.append(f"u {code} {char}")
        self.held.clear()

    def _key(self, k: Key, out: list[str]) -> None:
        code = lwjgl(k)
        if not k.down:
            if code in self.swallow:
                self.swallow.discard(code)
            elif code in self.held:
                out.append(f"u {code} {self.held.pop(code)}")
            elif k.vk == VK_MENU and k.char and self.menu is None:
                out += [f"d 0 {k.char}", f"u 0 {k.char}"]     # Alt+number pad
            return
        if self.message:
            self.message = False
            out.append("bar")
        if self.menu is not None:
            if k.char or k.vk in BY_VK or k.vk == 0x1B:       # not a bare Shift or Ctrl
                self.swallow.add(code)
                self._menu_key(k, out)
            return
        if k.char == ESCAPE_CHAR and k.state & CTRL:
            self._release_all(out)
            self.swallow.add(code)
            self.menu = "main"
            out.append("bar " + self._main_menu())
            return
        if code == 0 and not k.char:
            return
        self.swallow.discard(code)           # the menu's release of it was lost
        self.held[code] = k.char
        out.append(f"d {code} {k.char}")

    def _main_menu(self) -> str:
        # The least needed last: a narrow terminal cuts the end off.
        items = ["Esc back", "Q quit", "P power", "R restart"]
        if self.floppies:
            items.append("F floppy")
        items.append("S save as text")
        if self.seats > 1:
            items.append("1-2 screen")
        return "EMULATOR " + " | ".join(items + ["Ctrl+] send Ctrl+]"])

    def _menu_key(self, k: Key, out: list[str]) -> None:
        menu, self.menu = self.menu, None
        ch = chr(k.char).lower() if k.char else ""
        if menu == "floppy":
            if ch == "0":
                out.append("eject")
            elif ch.isdigit() and int(ch) <= len(self.floppies):
                out.append("insert " + self.floppies[int(ch) - 1])
        elif ch == "q":
            out.append("quit")
            return
        elif ch == "p":
            out.append("power")
        elif ch == "r":
            out.append("reset")
        elif ch == "f" and self.floppies:
            self.menu = "floppy"
            out.append("bar DISK DRIVE Esc back | 0 empty | " + " | ".join(
                f"{i} {n}" for i, n in enumerate(self.floppies[:9], 1)))
            return
        elif ch == "s" and self.shots:
            name = self.shots / time.strftime("screen-%Y%m%d-%H%M%S.txt")
            self.message = True
            out += [f"shot {name}", f"bar Saved {name}"]
            return
        elif ch.isdigit() and 1 <= int(ch) <= self.seats:
            out.append("view " + ch)
        elif k.char == ESCAPE_CHAR:
            out += ["d 29 0", f"d {ESCAPE_CODE} {ESCAPE_CHAR}", f"u {ESCAPE_CODE} {ESCAPE_CHAR}", "u 29 0"]
        out.append("bar")

    def _mouse(self, m: Mouse, out: list[str]) -> None:
        if m.flags & 0x4:                    # the wheel; the sign is the high word's
            out.append(f"scroll {m.x} {m.y} {-1 if m.buttons & 0x80000000 else 1}")
            return
        # Windows: bit 0 left, bit 1 right. OpenComputers: 0 left, 1 right.
        for bit in (0, 1):
            was, now = self.buttons >> bit & 1, m.buttons >> bit & 1
            if now and not was:
                out.append(f"down {m.x} {m.y} {bit}")
            elif was and not now:
                out.append(f"up {m.x} {m.y} {bit}")
            elif now and (m.x, m.y) != self.at:
                out.append(f"drag {m.x} {m.y} {bit}")
        self.buttons, self.at = m.buttons & 3, (m.x, m.y)


# ── The Windows console ──────────────────────────────────────────────

class Console:
    """The console in raw mode, put back as it was on the way out."""

    ENTER = "\x1b[?1049h\x1b[?25l\x1b[?7l\x1b[0m\x1b[2J"
    LEAVE = "\x1b[0m\x1b[?7h\x1b[?25h\x1b[?1049l"

    def __init__(self):
        import ctypes
        from ctypes import wintypes as w
        self.c, self.w = ctypes, w
        self.k = ctypes.WinDLL("kernel32", use_last_error=True)

        class KeyRecord(ctypes.Structure):
            _fields_ = [("down", w.BOOL), ("repeat", w.WORD), ("vk", w.WORD), ("scan", w.WORD),
                        ("char", w.WORD), ("state", w.DWORD)]

        class MouseRecord(ctypes.Structure):
            _fields_ = [("x", w.SHORT), ("y", w.SHORT), ("buttons", w.DWORD), ("state", w.DWORD),
                        ("flags", w.DWORD)]

        class Event(ctypes.Union):
            _fields_ = [("key", KeyRecord), ("mouse", MouseRecord), ("focus", w.BOOL)]

        class Record(ctypes.Structure):
            _fields_ = [("type", w.WORD), ("event", Event)]

        class Info(ctypes.Structure):
            _fields_ = [("size", w._COORD), ("cursor", w._COORD), ("attributes", w.WORD),
                        ("window", w.SMALL_RECT), ("largest", w._COORD)]

        self.Info = Info
        self.records = (Record * 512)()
        for name in ("GetStdHandle",):
            getattr(self.k, name).restype = w.HANDLE
        self.k.GetStdHandle.argtypes = [w.DWORD]
        self.k.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
        self.k.ReadConsoleInputW.argtypes = [w.HANDLE, ctypes.c_void_p, w.DWORD, w.LPDWORD]
        self.k.GetConsoleMode.argtypes = [w.HANDLE, w.LPDWORD]
        self.k.SetConsoleMode.argtypes = [w.HANDLE, w.DWORD]
        self.k.GetConsoleScreenBufferInfo.argtypes = [w.HANDLE, ctypes.c_void_p]
        self.k.WriteConsoleW.argtypes = [w.HANDLE, w.LPCWSTR, w.DWORD, w.LPDWORD, ctypes.c_void_p]
        self.hin = self.k.GetStdHandle(w.DWORD(-10).value)
        self.hout = self.k.GetStdHandle(w.DWORD(-11).value)
        self.old_in, self.old_out = w.DWORD(), w.DWORD()
        if not (self.k.GetConsoleMode(self.hin, ctypes.byref(self.old_in))
                and self.k.GetConsoleMode(self.hout, ctypes.byref(self.old_out))):
            raise Problem("this needs a real console: Windows Terminal, PowerShell or cmd, with nothing "
                          "piped in or out. Git Bash's own window is not one.")

    def size(self) -> tuple[int, int]:
        info = self.Info()
        self.k.GetConsoleScreenBufferInfo(self.hout, self.c.byref(info))
        r = info.window
        self.origin = (r.Left, r.Top)
        return r.Right - r.Left + 1, r.Bottom - r.Top + 1

    def write(self, text: str) -> None:
        self.k.WriteConsoleW(self.hout, text, len(text), self.c.byref(self.w.DWORD()), None)

    def __enter__(self):
        self.old_cp = self.k.GetConsoleOutputCP()
        # Extended flags with nothing else from that group: no quick edit,
        # which would keep the mouse for selecting. No processed input
        # either, so Ctrl+C is a key for TOS and not a signal for us.
        self.k.SetConsoleMode(self.hin, 0x0008 | 0x0010 | 0x0080)
        self.k.SetConsoleMode(self.hout, self.old_out.value | 0x1 | 0x4 | 0x8)
        self.k.SetConsoleOutputCP(65001)     # the other half writes UTF-8 bytes
        self.write(self.ENTER)
        return self

    def __exit__(self, *exc):
        self.write(self.LEAVE)
        self.k.SetConsoleOutputCP(self.old_cp)
        self.k.SetConsoleMode(self.hout, self.old_out.value)
        self.k.FlushConsoleInputBuffer(self.w.HANDLE(self.hin))
        self.k.SetConsoleMode(self.hin, self.old_in.value)

    def _read(self, ms: int) -> list:
        if self.k.WaitForSingleObject(self.hin, ms) != 0:
            return []
        n = self.w.DWORD()
        if not self.k.ReadConsoleInputW(self.hin, self.records, len(self.records), self.c.byref(n)):
            raise Problem(f"the console stopped answering (error {self.c.get_last_error()})")
        out: list = []
        for r in self.records[:n.value]:
            if r.type == 0x1:
                k = r.event.key
                key = Key(bool(k.down), k.vk, k.scan, k.char, k.state)
                out += [key] * (min(k.repeat, 32) if k.down else 1)
            elif r.type == 0x2:
                m = r.event.mouse
                out.append(Mouse(m.x - self.origin[0], m.y - self.origin[1], m.buttons, m.flags))
            elif r.type == 0x10:
                out.append(Focus(bool(r.event.focus)))
        return out

    def read(self, ms: int) -> list:
        """What happened, waiting at most `ms` for something to."""
        events = self._read(ms)
        if pasted_text(events) is not None:
            while more := self._read(30):    # the rest of the paste
                events += more
        return events


# ── Running it ───────────────────────────────────────────────────────

def command(java: str, classes: Path, jar: Path, box: Box, term: tuple[int, int], *, size: str | None,
            mute: bool, floppy_in: str | None) -> list[str]:
    p = box.parts
    cmd = [java, "-Xmx512M", "-Xrs", "-cp", f"{classes}{os.pathsep}{jar}", "TerminalTOS",
           "--boot", str(box.boot), "--bios", str(box.eeprom), "--eeprom-data", str(box.eeprom_data),
           "--work", str(box.work), "--identity", box.identity, "--profile", p["profile"],
           "--boot-tier", str(p["boot_tier"]), "--seats", str(p["seats"]), "--apu", "3", "--term", f"{term[0]}x{term[1]}"]
    if p["ram"]:
        cmd += ["--ram", p["ram"]]
    if p["internet"]:
        cmd.append("--internet")
    if size:
        cmd += ["--size", size]
    if mute:
        cmd.append("--mute")
    for name in box.floppies():
        cmd += ["--floppy", f"{name}={box.root / 'floppies' / name}"]
    if floppy_in:
        cmd += ["--floppy-in", floppy_in]
    conf = jar.parent / "OpenComputers.conf"
    if conf.is_file():
        box.work.mkdir(parents=True, exist_ok=True)
        shutil.copy2(conf, box.work / "OpenComputers.conf")     # Brain may write it back
        cmd += ["--config", str(box.work / "OpenComputers.conf")]
    return cmd


def play(console: Console, cmd: list[str], box: Box) -> int:
    """Put the machine on the console until it is done; its exit code."""
    controls = Controls(box.floppies(), int(box.parts["seats"]), box.root)
    with open(box.log, "wb") as log, console:
        console.write(f"\x1b[1;2HStarting {box.root.name}...")
        child = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=log)
        size = console.size()
        try:
            while child.poll() is None:
                lines = controls.feed(console.read(50))
                now = console.size()
                if now != size:
                    size = now
                    lines.append(f"size {size[0]} {size[1]}")
                if lines:
                    try:
                        child.stdin.write(("\n".join(lines) + "\n").encode("utf-8"))
                        child.stdin.flush()
                    except OSError:
                        break                # it is on its way out
        finally:
            try:
                child.stdin.close()          # which it takes as `quit`
            except OSError:
                pass
            try:
                child.wait(15)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
        return child.returncode


def parse(argv: list[str] | None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(prog="tos.py emu", description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--name", default="main", help="which machine (default: main)")
    ap.add_argument("--fresh", action="store_true", help="a new machine, deleted when you leave")
    ap.add_argument("--list", action="store_true", help="list your machines and stop")
    ap.add_argument("--update", action="store_true",
                    help="first bring TOS on the machine up to TOS-Release (your files stay)")
    ap.add_argument("--profile", choices=["t3", "t1"], help="t3: the best parts (default); t1: the smallest")
    ap.add_argument("--ram", help="memory sticks in KB, e.g. 512 or 1024,1024 (192/256/384/512/768/1024)")
    ap.add_argument("--boot-tier", choices=["1", "2", "3"], help="the boot drive: 3 is 4 MB (default), 2 is 2 MB")
    ap.add_argument("--internet", action=argparse.BooleanOptionalAction,
                    help="an internet card: real network access from inside TOS")
    ap.add_argument("--seats", type=int, choices=[1, 2], help="2: a second screen and keyboard; Ctrl+] 1 or 2")
    ap.add_argument("--floppy", action="append", default=[], metavar="NAME=DIR",
                    help="give the machine a floppy with a copy of DIR on it, and put it in the drive")
    ap.add_argument("--pack", action="store_true", help="the same, with the Optional Utilities disks")
    ap.add_argument("--size", metavar="WxH", help="a screen of this size, not the terminal's")
    ap.add_argument("--mute", action="store_true", help="no beeps")
    ap.add_argument("--home", type=Path, default=Path.home() / ".tos-emu", help="where machines live (~/.tos-emu)")
    ap.add_argument("--release", type=Path, default=hs.RELEASE, help="the TOS to install (default: TOS-Release)")
    ap.add_argument("--ocelot", help="Ocelot Desktop's jar, or the folder holding it")
    ap.add_argument("--java", help="the java to run the machine on")
    ap.add_argument("--javac", help="the javac to compile the runner with")
    args = ap.parse_args(argv)
    if not NAME.match(args.name):
        ap.error("--name takes letters, digits, - and _")
    if args.size and not re.match(r"^[1-9]\d{0,2}x[1-9]\d{0,2}$", args.size):
        ap.error("--size takes WxH, e.g. 80x25")
    return args


def list_machines(home: Path) -> int:
    boxes = [Box(p) for p in sorted(home.iterdir())] if home.is_dir() else []
    boxes = [b for b in boxes if b.exists()]
    for b in boxes:
        b.load()
        ram = b.parts["ram"] or ("192" if b.parts["profile"] == "t1" else "1024,1024")
        print(f"{b.root.name:<16} TOS build {hs.build_stamp(b.boot) or '?':<10} {b.parts['profile']}  {ram} KB  {b.root}")
    if not boxes:
        print(f"no machines in {home} yet: `python tos.py emu` makes one")
    return 0


def run(args: argparse.Namespace) -> int:
    if args.list:
        return list_machines(args.home)
    if os.name != "nt":
        raise Problem("the terminal emulator reads the keyboard through the Windows console, "
                      "so it does not run here yet. build/headless-session.py does.")
    console = Console()
    w, h = console.size()
    if w < MIN_W or h < MIN_H:
        raise Problem(f"this terminal is {w}x{h}; TOS needs at least {MIN_W}x{MIN_H}.")
    if not (args.release / "init.lua").is_file():
        raise Problem(f"no TOS release at {args.release} -- run `python tos.py build` first")
    jar = hs.find_jar(args.ocelot)
    if not jar:
        raise Problem("Ocelot Desktop's jar was not found. Pass --ocelot, or set OCELOT_EMULATOR to the "
                      "folder holding it. (The jar only: its window is never opened.)")
    java, javac = hs.find_java(args.java), hs.find_javac(args.javac)
    if not java or not javac:
        raise Problem("needs a JDK to compile the runner once (javac) and a Java to run it:\n"
                      "  winget install EclipseAdoptium.Temurin.21.JDK")
    classes = hs.compile_runner(javac, jar)

    home = Path(tempfile.mkdtemp(prefix="tos-emu-")) if args.fresh else args.home
    box = Box(home / args.name)
    held = None
    try:
        held = lock(box)
        new = not box.exists()
        if new:
            print(f"Making a machine in {box.root}")
            box.create(args.release)
        box.load()
        have, newest = hs.build_stamp(box.boot), hs.build_stamp(args.release)
        if args.update and not new:
            changes = box.update(args.release)
            print("\n".join(changes) if changes else "TOS on this machine is already up to date.")
        elif have != newest:
            print(f"This machine has TOS build {have or '?'}; TOS-Release is build {newest or '?'}. "
                  "--update brings it over.")
        for part in HARDWARE:
            if (given := getattr(args, part)) is not None:
                box.parts[part] = given
        box.save()

        wanted = []
        for spec in args.floppy:
            name, sep, source = spec.partition("=")
            if not sep:
                raise Problem(f"--floppy takes NAME=DIR: {spec!r}")
            wanted.append((name, Path(source)))
        if args.pack:
            disks = sorted(PACK.glob("disk*"))
            if not disks:
                raise Problem(f"no Optional Utilities at {PACK} -- `python tos.py pack` builds them")
            wanted += [(f"optutil{d.name[4:]}", d) for d in disks]
        for name, source in wanted:
            box.add_floppy(name, source)

        code = play(console, command(java, classes, jar, box, (w, h), size=args.size, mute=args.mute,
                                     floppy_in=wanted[0][0] if wanted else None), box)
        if code == 0:
            print("TOS shut down.")
        elif code != 10:
            print(f"The emulator stopped with an error ({code}). The end of {box.log}:", file=sys.stderr)
            print(hs.tail(box.log, 25), file=sys.stderr)
            return 1
        return 0
    finally:
        if held:
            held.close()
        if args.fresh:
            shutil.rmtree(home, ignore_errors=True)


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(signal, "SIGBREAK"):
        # Ctrl+Break is the way out of anything stuck, and the default for it
        # ends Python without giving the console back.
        signal.signal(signal.SIGBREAK, signal.default_int_handler)
    try:
        return run(parse(argv))
    except (Problem, RuntimeError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    sys.exit(main())
