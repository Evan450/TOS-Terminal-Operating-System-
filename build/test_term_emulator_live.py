"""term-emulator.py end to end: a real console, a real machine, real keys.

WHY THIS EXISTS. The emulator is a chain -- a terminal's bytes, Windows'
console events, this side's commands, OpenComputers' signals, and the picture
all the way back -- and every link is somebody else's format. Tests of one
side against a stand-in for the other would pass with the chain broken. So
the program runs here in a pseudo-console (conpty.py, what Windows Terminal
uses itself) on the real Ocelot Brain.

Most of it does not need TOS. PROBE below is a BIOS that prints every signal
it is sent and draws a few awkward things, and boots in about a second. One
test boots TOS itself, because that is what the emulator is for.

Skipped where there is no Windows console, no Ocelot jar or no Java, which
includes GitHub's runners.

Run: pytest TOS-Dev/build/test_term_emulator_live.py
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import sys
import time
from pathlib import Path

import pytest

HERE = Path(__file__).resolve().parent


def _load(name: str, file: str):
    spec = importlib.util.spec_from_file_location(name, HERE / file)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


te = _load("term_emulator", "term-emulator.py")
conpty = _load("conpty", "conpty.py")
hs = te.hs

# Marks, not a skip at import: that leaves pytest nothing to collect, which it
# calls exit 5 and run_tests.py calls a failure.
pytestmark = [
    pytest.mark.skipif(os.name != "nt", reason="needs a Windows console"),
    pytest.mark.skipif(not (hs.find_jar(None) and hs.find_java(None) and hs.find_javac(None)),
                       reason="needs Ocelot Desktop's jar, a Java and a JDK"),
]

ORANGE = (255, 176, 0)         # the emulator's own bar

PROBE = r"""
local gpu = component.proxy(component.list("gpu")())
gpu.bind((component.list("screen")()))
local chip = component.proxy(component.list("eeprom")())
local boots = (tonumber(chip.getData()) or 0) + 1
chip.setData(tostring(boots))
local w, h, row
local function fit()
  w, h = gpu.maxResolution()
  gpu.setResolution(w, h)
  gpu.setBackground(0x000000) gpu.setForeground(0xFFFFFF)
  gpu.fill(1, 1, w, h, " ")
  gpu.set(1, 1, "PROBE " .. w .. "x" .. h .. " boot " .. boots .. " at " .. computer.address() .. " drive "
    .. tostring(component.list("disk_drive")() ~= nil))
  gpu.setForeground(0xFF0000) gpu.setBackground(0x0000FF)
  gpu.set(1, 2, "RED ON BLUE")
  gpu.setForeground(0xFFFFFF) gpu.setBackground(0x000000)
  gpu.set(1, 3, "wide \u{65E5}\u{672C}|after")
  gpu.set(1, 4, "escape \27[2J\27]0;title\7|harmless")
  gpu.set(w, h, "#")
  row = 5
end
fit()
local function say(text)
  if row > h - 2 then row = 5 end
  gpu.fill(1, row, w, 1, " ")
  gpu.set(1, row, text)
  row = row + 1
end
while true do
  local e = table.pack(computer.pullSignal())
  local name = e[1]
  if name == "screen_resized" then
    fit()
    say("resized to " .. e[3] .. "x" .. e[4])
  elseif name == "key_down" then
    say("down " .. math.tointeger(e[4]) .. " " .. math.tointeger(e[3]))
    if e[3] == 120 then computer.shutdown() end       -- x
    if e[3] == 99 then error("boom") end              -- c
  elseif name == "key_up" then
    say("up " .. math.tointeger(e[4]) .. " " .. math.tointeger(e[3]))
  elseif name == "clipboard" then
    say("paste [" .. e[3]:gsub("\n", "$") .. "]")
  elseif name == "touch" or name == "drag" or name == "drop" or name == "scroll" then
    say(name .. " " .. math.floor(e[3]) .. "," .. math.floor(e[4]) .. " " .. math.floor(e[5]))
  elseif name == "component_added" or name == "component_removed" then
    say(name .. " " .. e[3])
  end
end
"""


@pytest.fixture
def probe(tmp_path):
    release = tmp_path / "release"
    release.mkdir()
    (release / "bios.lua").write_text(PROBE, encoding="utf-8", newline="\n")
    (release / "init.lua").write_text('build="probe"', encoding="utf-8")
    return release


@pytest.fixture
def emulator(tmp_path):
    """Start the emulator in a terminal; every one is stopped at the end."""
    started = []

    def start(*args, width=100, height=30):
        t = conpty.Terminal([sys.executable, str(HERE / "term-emulator.py"), "--home", str(tmp_path / "home"),
                             "--mute", *map(str, args)], width, height)
        started.append(t)
        return t
    yield start
    for t in started:
        t.close()


def style_of(t, text: str) -> tuple:
    """(foreground, background) of the first cell of `text` on the screen."""
    with t._lock:
        for y, line in enumerate("".join(r) for r in t.picture.cells):
            if (x := line.find(text)) >= 0:
                return t.picture.styles[y][x]
    raise AssertionError(f"{text!r} is not on:\n{t.text()}")


def press(t, letter: str) -> None:
    t.key(ord(letter.upper()), 0, ord(letter))


def menu(t) -> None:
    t.key(0xDD, 27, 29, 8)
    t.wait("EMULATOR", 15)


def test_the_picture(probe, emulator):
    t = emulator("--release", probe)
    t.wait("PROBE 100x30 boot 1", 60)
    t.wait("#$", 15)
    lines = t.text().splitlines()
    assert lines[29] == " " * 99 + "#", "the last cell of the last row, without scrolling"
    assert style_of(t, "RED ON BLUE") == ((255, 0, 0), (0, 0, 255))
    # A wide character takes two cells, and what follows it stays in place.
    with t._lock:
        row = t.picture.cells[2]
    assert "日" in row and "本" in row
    # What a program puts on the screen is never an instruction to the
    # terminal around it.
    assert re.match(r"escape +\[2J +\]0;title +\|harmless$", lines[3]), lines[3]
    assert b"\x1b]0;title" not in t.raw


def test_keys_paste_and_mouse_reach_the_machine(probe, emulator):
    t = emulator("--release", probe)
    t.wait("PROBE", 60)
    t.key(0x41, 30, 97)                       # a
    t.wait(r"^down 30 97\nup 30 97", 15)
    t.key(0x25, 75, 0, 0x100)                 # left arrow
    t.wait(r"^down 203 0\nup 203 0", 15)
    t.key(0x43, 46, 3, 8)                     # Ctrl+C is a key, not a signal
    t.wait(r"^down 46 3\nup 46 3", 15)
    t.send("first line\rsecond, ünïcode 日本")
    t.wait(r"^paste \[first line\$\]\npaste \[second, ünïcode 日 ?本 ?\]", 15)
    t.send("\x1b[<0;6;20M\x1b[<32;8;20M\x1b[<0;8;20m\x1b[<65;8;20M")
    t.wait(r"^touch 6,20 0\ndrag 8,20 0\ndrop 8,20 0\nscroll 8,20 -1", 15)


def test_a_resize_reaches_the_machine(probe, emulator):
    t = emulator("--release", probe)
    t.wait("PROBE 100x30", 60)
    t.resize(80, 24)
    t.wait("PROBE 80x24 ", 10)
    t.wait("resized to 80x24", 15)
    t.resize(200, 60)                         # past what a Tier 3 screen has
    t.wait("PROBE 160x50 ", 10)
    time.sleep(0.3)
    line = next(l for l in t.text().splitlines() if "PROBE" in l)
    assert line.index("PROBE") == 20, "centred"


def test_the_smallest_machine(probe, emulator):
    # A Tier 1 screen: 50x16, one bit of colour, and no palette to ask about.
    t = emulator("--release", probe, "--profile", "t1", "--ram", "192")
    t.wait("PROBE 50x16 boot 1", 60)
    t.key(0x41, 30, 97)
    t.wait("down 30 97", 15)
    line = next(l for l in t.text().splitlines() if "PROBE" in l)
    assert line.index("PROBE") == 25, "centred"


def test_the_menu_and_the_power(probe, emulator, tmp_path):
    t = emulator("--release", probe)
    t.wait("PROBE 100x30 boot 1", 60)
    menu(t)
    t.key(0x1B, 1, 27)
    t.wait("#$", 15)
    assert "EMULATOR" not in t.text() and "down 1 27" not in t.text(), "the menu's keys are its own"
    menu(t)
    t.key(0xDD, 27, 29, 8)
    t.wait(r"^down 27 29\nup 27 29", 15)
    menu(t)
    press(t, "s")
    t.wait("Saved ", 15)
    time.sleep(0.3)
    shot, = (tmp_path / "home" / "main").glob("screen-*.txt")
    assert "PROBE 100x30 boot 1" in shot.read_text(encoding="utf-8")
    menu(t)
    press(t, "r")
    t.wait("PROBE 100x30 boot 2", 20)
    menu(t)
    press(t, "p")
    t.wait("The machine is off", 10)
    menu(t)
    press(t, "p")
    t.wait("PROBE 100x30 boot 3", 20)
    press(t, "c")                             # a crash stays up, to be read
    t.wait("The machine stopped: .*boom", 10)
    assert style_of(t, "The machine stopped")[1] == ORANGE
    menu(t)
    press(t, "q")
    assert t.wait_exit() == 0


def test_the_same_machine_every_time(probe, emulator, tmp_path):
    boots, addresses = [], []
    for _ in range(2):
        t = emulator("--release", probe)
        m = t.wait(r"PROBE 100x30 boot (\d+) at ([0-9a-f-]{36})", 60)
        boots.append(m.group(1))
        addresses.append(m.group(2))
        press(t, "x")                         # shuts itself down
        assert t.wait_exit() == 0
        assert "TOS shut down." in t.text()
        # The terminal is as it was: cursor, wrapping, the normal screen.
        assert {7, 25} <= t.picture.modes and 1049 not in t.picture.modes
    assert boots == ["1", "2"], "the EEPROM's data is kept"
    assert addresses[0] == addresses[1]
    assert json.loads((tmp_path / "home" / "main" / "machine.json").read_text())["identity"]


def test_floppies_and_one_emulator_to_a_machine(probe, emulator, tmp_path):
    disk = tmp_path / "disk"
    disk.mkdir()
    (disk / "hello.txt").write_text("hi")
    t = emulator("--release", probe, "--floppy", f"games={disk}")
    t.wait("PROBE .* drive true", 60)
    second = emulator("--release", probe)
    second.wait("already running in another terminal", 30)
    assert second.wait_exit() == 1
    menu(t)
    press(t, "f")
    t.wait("DISK DRIVE Esc back | 0 empty | 1 games", 15)
    press(t, "0")
    t.wait("component_removed filesystem", 15)
    menu(t)
    press(t, "f")
    press(t, "1")
    t.wait("component_added filesystem", 15)


def test_tos_boots_and_shuts_down(emulator):
    if not (hs.RELEASE / "init.lua").is_file():
        pytest.skip("no TOS-Release: run tos.py build")
    t = emulator("--fresh", width=120, height=30)
    t.wait("New password:", 90)
    for _ in range(2):
        t.type("headless1\n")
    t.wait("Welcome to TOS v", 60)
    t.key(0x51, 16, 17, 8)                    # Ctrl+Q leaves the tour
    t.wait("Skip tutorial", 20)
    t.type("y")
    t.wait(r"^root@tos:/\$", 30)
    bottom = [l for l in t.text().splitlines() if l.strip()][-1]
    assert len(bottom) == 120, "TOS fills the terminal"
    t.type("echo one and two\n")
    t.wait("^one and two", 15)
    t.type("shutdown\n")
    assert t.wait_exit(40) == 0
    assert "TOS shut down." in t.text()
