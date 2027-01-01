"""Tests for term-emulator.py: what it makes of a key, and how it treats a disk.

WHY THIS EXISTS. Two halves of this file fail quietly:

  Controls   turns Windows console events into OpenComputers' signals. A
             wrong code is a key that does nothing in TOS, a release that is
             lost is a key held down for ever, and a paste taken for typing
             runs each of its lines.
  Box        is somebody's machine. An update that touched their password
             file, or a half-made copy that booted, would cost them it.

No console and no Java here: test_term_emulator_live.py runs the real thing.

Run: pytest TOS-Dev/build/test_term_emulator.py
"""

from __future__ import annotations

import base64
import importlib.util
import json
import os
import re
import subprocess
import sys
from pathlib import Path

import pytest

HERE = Path(__file__).resolve().parent
DEV = HERE.parent


def _load_module():
    spec = importlib.util.spec_from_file_location("term_emulator", HERE / "term-emulator.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["term_emulator"] = mod
    spec.loader.exec_module(mod)
    return mod


te = _load_module()
Key, Mouse, Focus = te.Key, te.Mouse, te.Focus
SHIFT, LCTRL, LALT, RALT = 0x10, 0x08, 0x02, 0x01


def tap(vk, scan, char=0, state=0):
    return [Key(True, vk, scan, char, state), Key(False, vk, scan, char, state)]


def typed(text):
    """The events a terminal makes of `text`: a press and a release each."""
    return [e for ch in text for e in tap(0x0D if ch == "\r" else ord(ch.upper()) & 0xFF, 30, ord(ch))]


ESCAPE = tap(0xDD, 27, 29, LCTRL)
ESC = tap(0x1B, 1, 27)


def decoded(line):
    word, _, rest = line.partition(" ")
    assert word == "paste", line
    return base64.b64decode(rest).decode("utf-8")


# ============================================================
# Keys
# ============================================================

@pytest.mark.parametrize("name, vk, scan, state, code", [
    ("a", 0x41, 30, 0, 30),
    ("enter", 0x0D, 28, 0, 28),
    ("keypad enter", 0x0D, 28, 0x100, 156),
    ("right ctrl", 0x11, 29, 0x104, 157),
    ("up", 0x26, 72, 0x100, 200),
    ("up, unflagged, as some terminals send it", 0x26, 72, 0, 200),
    ("delete", 0x2E, 83, 0x100, 211),
    ("f12", 0x7B, 88, 0, 88),
    ("right shift, flagged", 0xA1, 54, 0x110, 54),
    ("num lock", 0x90, 69, 0x120, 69),
    ("pause", 0x13, 69, 0, 197),
])
def test_key_codes_are_lwjgls(name, vk, scan, state, code):
    assert te.Controls().feed(tap(vk, scan, 0, state)) == [f"d {code} 0", f"u {code} 0"]


def test_the_codes_are_the_ones_tos_names():
    # TOS's own table, so a key here is the key it is waiting for there.
    names = dict(re.findall(r"(\w+)=(\d+)", (DEV / "tos/compat/keyboard.lua").read_text(encoding="utf-8")))
    vks = {"left": 0x25, "up": 0x26, "right": 0x27, "down": 0x28, "home": 0x24, "pageUp": 0x21, "pageDown": 0x22,
           "insert": 0x2D, "delete": 0x2E}
    seen = {n: te.BY_VK[vk] for n, vk in vks.items() if n in names}
    assert len(seen) >= 6, sorted(names)
    assert seen == {n: int(names[n]) for n in seen}


def test_a_release_repeats_the_character_of_its_press():
    # Shift let go first: Windows says "a" on the release of what was "A".
    c = te.Controls()
    assert c.feed([Key(True, 0x41, 30, ord("A"), SHIFT)]) == ["d 30 65"]
    assert c.feed([Key(False, 0x41, 30, ord("a"))]) == ["u 30 65"]


def test_ctrl_c_is_a_key():
    assert te.Controls().feed(tap(0x43, 46, 3, LCTRL)) == ["d 46 3", "u 46 3"]


def test_losing_the_focus_lets_go_of_every_key():
    c = te.Controls()
    c.feed([Key(True, 0x12, 56, 0, LALT), Key(True, 0x41, 30, 97)])
    assert c.feed([Focus(False)]) == ["u 56 0", "u 30 97"]
    assert c.feed([Key(False, 0x12, 56, 0)]) == [], "its release, when it does come, is not sent twice"


def test_a_character_without_a_key_arrives_on_the_release_of_alt():
    assert te.Controls().feed([Key(True, 0x12, 56, 0, LALT), Key(False, 0x12, 56, 0x65E5)])[-1] == "u 56 0"
    assert te.Controls().feed([Key(False, 0x12, 56, 0x65E5)]) == ["d 0 26085", "u 0 26085"]


# ============================================================
# Pastes
# ============================================================

def test_a_burst_of_characters_is_a_paste():
    line, = te.Controls().feed(typed("git status\rls -la"))
    assert decoded(line) == "git status\nls -la"


def test_fast_typing_is_not_a_paste():
    out = te.Controls().feed(typed("x" * (te.PASTE_AT - 1)))
    assert len(out) == 2 * (te.PASTE_AT - 1) and out[0].startswith("d ")


def test_a_burst_with_a_control_key_in_it_was_typed():
    out = te.Controls().feed(typed("abcdefgh") + tap(0x53, 31, 0x13, LCTRL))
    assert not any(line.startswith("paste") for line in out)


def test_a_paste_keeps_characters_the_keyboard_lacks():
    alt = [Key(True, 0x12, 56, 0, LALT), *tap(0x60, 82, ord("0"), LALT), Key(False, 0x12, 56, 0x65E5)]
    line, = te.Controls().feed(typed("caf\u00e9 is ") + alt + typed("!"))
    assert decoded(line) == "caf\u00e9 is \u65e5!"


def test_a_paste_keeps_what_altgr_types():
    at = tap(0x51, 16, ord("@"), LCTRL | RALT)
    line, = te.Controls().feed(typed("somebody") + at + typed("here"))
    assert decoded(line) == "somebody@here"


def test_a_paste_keeps_characters_of_two_halves():
    halves = "\U0001F600".encode("utf-16-le")
    pair = [e for i in (0, 2) for e in tap(0, 0, int.from_bytes(halves[i:i + 2], "little"))]
    line, = te.Controls().feed(typed("smile at ") + pair)
    assert decoded(line) == "smile at \U0001F600"


# ============================================================
# The menu
# ============================================================

def test_the_menus_keys_do_not_reach_tos():
    c = te.Controls()
    out = c.feed([Key(True, 0x11, 29, 0, LCTRL), *ESCAPE, Key(False, 0x11, 29, 0)])
    assert out[:2] == ["d 29 0", "u 29 0"] and out[2].startswith("bar EMULATOR") and len(out) == 3
    assert c.feed(ESC) == ["bar"]
    assert c.feed(tap(0x41, 30, 97)) == ["d 30 97", "u 30 97"], "and TOS has the keyboard back"


@pytest.mark.parametrize("letter, sent", [("q", "quit"), ("Q", "quit"), ("p", "power"), ("r", "reset"), ("2", "view 2")])
def test_what_the_menu_does(letter, sent):
    c = te.Controls(seats=2)
    c.feed(ESCAPE)
    assert c.feed(tap(ord(letter.upper()), 16, ord(letter)))[0] == sent


def test_a_menu_key_let_go_in_another_window_is_not_stuck_later():
    c = te.Controls()
    c.feed(ESCAPE)
    c.feed([Key(True, 0x50, 25, ord("p")), Focus(False)])      # its release never comes
    assert c.feed(tap(0x50, 25, ord("p"))) == ["d 25 112", "u 25 112"]


def test_shift_alone_does_not_close_the_menu():
    c = te.Controls()
    c.feed(ESCAPE)
    assert c.feed(tap(0x10, 42)) == []
    assert c.feed(tap(0x51, 16, ord("Q"), SHIFT)) == ["quit"]


def test_twice_sends_the_menu_key_itself():
    c = te.Controls()
    c.feed(ESCAPE)
    assert c.feed(ESCAPE) == ["d 29 0", "d 27 29", "u 27 29", "u 29 0", "bar"]


def test_floppies_are_swapped_by_number():
    c = te.Controls(floppies=["games", "tools"])
    assert "F floppy" in c.feed(ESCAPE)[0]
    assert c.feed(tap(0x46, 33, ord("f"))) == ["bar DISK DRIVE Esc back | 0 empty | 1 games | 2 tools"]
    assert c.feed(tap(0x32, 3, ord("2"))) == ["insert tools", "bar"]
    c.feed(ESCAPE)
    c.feed(tap(0x46, 33, ord("f")))
    assert c.feed(tap(0x39, 10, ord("9"))) == ["bar"], "no such floppy"
    assert "floppy" not in te.Controls().feed(ESCAPE)[0]


def test_the_menu_fits_a_usual_terminal_with_the_way_out_first():
    bar = te.Controls(floppies=["a"], seats=2).feed(ESCAPE)[0][4:]
    assert len(bar) <= 110
    assert bar.index("Esc back") < bar.index("Q quit") < te.MIN_W


# ============================================================
# The mouse
# ============================================================

def test_the_mouse():
    c = te.Controls()
    assert c.feed([Mouse(4, 5, 1, 0)]) == ["down 4 5 0"]
    assert c.feed([Mouse(4, 5, 1, 1)]) == [], "a move inside one cell is no drag"
    assert c.feed([Mouse(6, 5, 1, 1)]) == ["drag 6 5 0"]
    assert c.feed([Mouse(6, 5, 0, 0)]) == ["up 6 5 0"]
    assert c.feed([Mouse(7, 5, 0, 1)]) == [], "nor is a move with nothing pressed"
    assert c.feed([Mouse(7, 5, 2, 0)]) == ["down 7 5 1"]
    assert c.feed([Mouse(1, 2, 0x00780000, 4), Mouse(1, 2, 0xFF880000, 4)]) == ["scroll 1 2 1", "scroll 1 2 -1"]


# ============================================================
# The machine's folder
# ============================================================

@pytest.fixture
def release(tmp_path):
    r = tmp_path / "release"
    for path, text in {"init.lua": 'build="new"', "bios.lua": "-- new bios", "LICENSE.txt": "GPL",
                       "tos/kernel/init.lua": "new kernel", "usr/bin/hello.lua": "hello",
                       "etc/rc.d/10-net.lua": "net", "etc/selftest.on": ""}.items():
        (r / path).parent.mkdir(parents=True, exist_ok=True)
        (r / path).write_text(text)
    return r


@pytest.fixture
def box(tmp_path, release):
    b = te.Box(tmp_path / "home" / "main")
    b.create(release)
    return b


def test_a_new_machine_is_an_unarmed_copy(box, release):
    assert (box.boot / "tos/kernel/init.lua").read_text() == "new kernel"
    assert not (box.boot / "etc/selftest.on").exists() and (release / "etc/selftest.on").exists()
    assert box.eeprom.read_text() == "-- new bios"
    assert box.exists() and len(box.identity) == 36


def test_a_machine_remembers_itself_and_its_parts(box):
    box.parts["ram"] = "512"
    box.save()
    again = te.Box(box.root)
    again.load()
    assert (again.identity, again.parts) == (box.identity, {**te.HARDWARE, "ram": "512"})


def test_a_half_made_machine_is_not_a_machine(tmp_path, release, monkeypatch):
    b = te.Box(tmp_path / "home" / "main")
    monkeypatch.setattr(te.shutil, "copy2", lambda *a: (_ for _ in ()).throw(KeyboardInterrupt))
    with pytest.raises(KeyboardInterrupt):
        b.create(release)
    assert not b.exists()


def test_a_disk_without_its_machine_is_never_written_over(tmp_path, release):
    b = te.Box(tmp_path / "home" / "main")
    (b.boot / "home").mkdir(parents=True)
    (b.boot / "home" / "diary.txt").write_text("mine")
    with pytest.raises(te.Problem, match="never finished"):
        b.create(release)
    assert (b.boot / "home" / "diary.txt").read_text() == "mine"


def test_an_unreadable_machine_is_reported_not_replaced(box):
    box.config.write_text("{")
    with pytest.raises(te.Problem, match="cannot be read"):
        te.Box(box.root).load()


def test_an_update_brings_tos_and_leaves_the_person(box, release):
    (box.boot / "etc/users.dat").write_text("passwords")
    (box.boot / "root").mkdir()
    (box.boot / "root/notes.txt").write_text("notes")
    (box.boot / "etc/rc.d/50-mine.lua").write_text("mine")
    (release / "tos/kernel/init.lua").write_text("newer kernel")
    (release / "bios.lua").write_text("-- newer bios")
    assert box.update(release)
    assert (box.boot / "tos/kernel/init.lua").read_text() == "newer kernel"
    assert box.eeprom.read_text() == "-- newer bios"
    for path, text in {"etc/users.dat": "passwords", "root/notes.txt": "notes", "etc/rc.d/50-mine.lua": "mine"}.items():
        assert (box.boot / path).read_text() == text
    assert box.update(release) == [], "and a second one has nothing to do"


def test_an_update_keeps_a_bios_somebody_flashed(box, release):
    box.eeprom.write_text("-- my own")
    (release / "bios.lua").write_text("-- newer bios")
    assert "flashed by you" in box.update(release)[-1]
    assert box.eeprom.read_text() == "-- my own"


def test_a_floppy_is_a_copy_that_is_kept(box, tmp_path):
    source = tmp_path / "pack"
    source.mkdir()
    (source / "a.txt").write_text("original")
    box.add_floppy("pack", source)
    ours = box.root / "floppies/pack/a.txt"
    ours.write_text("written by the machine")
    box.add_floppy("pack", source)
    assert ours.read_text() == "written by the machine" and (source / "a.txt").read_text() == "original"
    assert box.floppies() == ["pack"]


@pytest.mark.parametrize("name", ["", "../up", "two words", "a=b"])
def test_a_floppy_needs_a_plain_name(box, tmp_path, name):
    with pytest.raises(te.Problem):
        box.add_floppy(name, tmp_path)


def test_one_emulator_to_a_machine(box):
    held = te.lock(box)
    with pytest.raises(te.Problem, match="already running"):
        te.lock(box)
    held.close()
    te.lock(box).close()


# ============================================================
# The other half, and tos.py
# ============================================================

JAVA = (HERE / "TerminalTOS.java").read_text(encoding="utf-8")


def test_both_halves_speak_the_same_commands():
    c = te.Controls(floppies=["a"], seats=2, shots=Path("shots"))
    lines = c.feed(tap(0x41, 30, 97)) + c.feed(typed("a pasted line")) + ["size 80 25"]
    for m in (Mouse(1, 1, 1, 0), Mouse(2, 1, 1, 1), Mouse(2, 1, 0, 0), Mouse(1, 1, 0x780000, 4)):
        lines += c.feed([m])
    for keys in ("q", "p", "r", "s", "2", "f0", "f1"):
        lines += c.feed(ESCAPE)
        for ch in keys:
            lines += c.feed(tap(ord(ch.upper()), 16, ord(ch)))
    words = {line.split()[0] for line in lines}
    assert words == set(re.findall(r'case "(\w+)":', JAVA)), "every command is sent, and every one sent is known"


def test_the_screen_is_sized_by_tos_own_rule():
    defaults = (DEV / "tos/kernel/screen.lua").read_text(encoding="utf-8")
    cols, rows = re.search(r"colsPerBlock = (\d+), rowsPerBlock = (\d+)", defaults).groups()
    assert f"COLS_PER_BLOCK = {cols}, ROWS_PER_BLOCK = {rows};" in JAVA


def test_the_command_line_carries_the_machine(box, tmp_path):
    box.parts.update(ram="512,512", internet=True, seats=2)
    (box.root / "floppies/games").mkdir(parents=True)
    cmd = te.command("java", tmp_path / "classes", tmp_path / "no-config-here" / "o.jar", box, (120, 30),
                     size="80x25", mute=True, floppy_in="games")
    options = dict(zip(cmd, cmd[1:]))
    assert options["--identity"] == box.identity and options["--boot"] == str(box.boot)
    assert (options["--term"], options["--size"], options["--ram"], options["--seats"]) == ("120x30", "80x25", "512,512", "2")
    assert options["--floppy"] == f"games={box.root / 'floppies' / 'games'}" and options["--floppy-in"] == "games"
    assert "--internet" in cmd and "--mute" in cmd and "--config" not in cmd
    box.parts.update(ram=None, internet=False)
    cmd = te.command("java", tmp_path, tmp_path / "x" / "o.jar", box, (80, 25), size=None, mute=False, floppy_in=None)
    assert not {"--ram", "--internet", "--mute", "--size", "--floppy-in"} & set(cmd)


def test_tos_py_hands_every_option_on(tmp_path):
    # argparse would not take an option as the first word of `emu`'s own.
    done = subprocess.run([sys.executable, str(DEV / "tos.py"), "emu", "--list", "--home", str(tmp_path / "none")],
                          capture_output=True, text=True, encoding="utf-8")
    assert done.returncode == 0 and "no machines in" in done.stdout, done.stderr


def test_list_shows_the_machines(box, capsys):
    assert te.main(["--list", "--home", str(box.root.parent)]) == 0
    out = capsys.readouterr().out
    assert "main" in out and "build new" in out and "1024,1024 KB" in out


@pytest.mark.parametrize("bad", [["--name", "../x"], ["--size", "80"], ["--profile", "t9"]])
def test_bad_options_are_refused(bad):
    with pytest.raises(SystemExit):
        te.parse(bad)


def test_machine_json_is_plain(box):
    assert set(json.loads(box.config.read_text())) == {"identity", *te.HARDWARE}


def test_the_live_tests_skip_without_failing(tmp_path):
    # Skipping the whole file while it is imported leaves pytest nothing to
    # collect: exit 5, which run_tests.py counts as a failure. GitHub's CI went
    # red on that. An empty home hides Ocelot here; on Linux there is no
    # Windows console to begin with.
    env = {**os.environ, "USERPROFILE": str(tmp_path), "HOME": str(tmp_path)}
    env.pop("OCELOT_EMULATOR", None)
    done = subprocess.run([sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider",
                           str(HERE / "test_term_emulator_live.py")],
                          capture_output=True, text=True, encoding="utf-8", errors="replace", env=env)
    assert done.returncode == 0 and "skipped" in done.stdout, done.stdout + done.stderr
