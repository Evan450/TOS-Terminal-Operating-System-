"""A Windows terminal with nobody at it, for testing a console program.

ConPTY is what Windows Terminal itself runs programs in: the program gets a
real console -- raw key events, mouse, modes -- and this end gets what a
terminal would be told to draw. `Terminal` starts a program in one, types at
it as a terminal does, and keeps the picture, so a test can ask what is on
the screen. It understands the sequences ConPTY sends, which is not all of
them. (test_term_emulator_live.py)
"""

from __future__ import annotations

import ctypes
import re
import subprocess
import threading
import time
from ctypes import wintypes as w

_TOKEN = re.compile(r"\x1b\[([?>=]?)([\d;:]*)[ -/]*([@-~])|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[()][0-9A-B]"
                    r"|\x1b[78=>cM]|[\x00-\x1f]|[^\x00-\x1f\x1b]+")
_PARTIAL = re.compile(r"\x1b(?:\[[?>=]?[\d;:]*[ -/]*|\][^\x07\x1b]*\x1b?|[()])?$")


class Picture:
    """The cells a stream of terminal output leaves on a WxH screen."""

    def __init__(self, width: int, height: int):
        self.modes = {7, 25}           # wrapping and the cursor, on as in any terminal
        self.pending = ""
        self.style: tuple = (None, None)
        self.resize(width, height)

    def resize(self, width: int, height: int) -> None:
        self.w, self.h, self.x, self.y = width, height, 0, 0
        self.cells = [[" "] * width for _ in range(height)]
        self.styles = [[(None, None)] * width for _ in range(height)]

    def text(self) -> str:
        return "\n".join("".join(r).rstrip() for r in self.cells)

    def _erase(self, y: int, a: int, b: int) -> None:
        for x in range(max(a, 0), min(b, self.w)):
            self.cells[y][x], self.styles[y][x] = " ", (None, self.style[1])

    def feed(self, data: str) -> None:
        data = self.pending + data
        self.pending = ""
        if m := _PARTIAL.search(data):
            self.pending, data = data[m.start():], data[:m.start()]
        for m in _TOKEN.finditer(data):
            t = m.group(0)
            if m.group(3):
                self._csi(m.group(1), m.group(2), m.group(3))
            elif t == "\r":
                self.x = 0
            elif t == "\n":
                self._down()
            elif t == "\b":
                self.x = max(0, self.x - 1)
            elif t[0] >= " ":
                for ch in t:
                    if self.x >= self.w:
                        if 7 in self.modes:
                            self.x = 0
                            self._down()
                        else:
                            self.x = self.w - 1
                    self.cells[self.y][self.x], self.styles[self.y][self.x] = ch, self.style
                    self.x += 1

    def _down(self) -> None:
        if self.y < self.h - 1:
            self.y += 1
        else:
            self.cells = self.cells[1:] + [[" "] * self.w]
            self.styles = self.styles[1:] + [[(None, None)] * self.w]

    def _csi(self, private: str, params: str, final: str) -> None:
        n = [int(p) if p.isdigit() else 0 for p in params.split(";")]
        one = n[0] or 1
        if private == "?":
            for p in n:
                if final == "h":
                    self.modes.add(p)
                elif final == "l":
                    self.modes.discard(p)
            return
        if final in "Hf":
            self.y = min(max(one, 1), self.h) - 1
            self.x = min(max(n[1] if len(n) > 1 and n[1] else 1, 1), self.w) - 1
        elif final == "A":
            self.y = max(0, self.y - one)
        elif final == "B":
            self.y = min(self.h - 1, self.y + one)
        elif final == "C":
            self.x = min(self.w - 1, self.x + one)
        elif final == "D":
            self.x = max(0, self.x - one)
        elif final == "G":
            self.x = min(one, self.w) - 1
        elif final == "d":
            self.y = min(one, self.h) - 1
        elif final == "X":
            self._erase(self.y, self.x, self.x + one)
        elif final == "K":
            a, b = {0: (self.x, self.w), 1: (0, self.x + 1)}.get(n[0], (0, self.w))
            self._erase(self.y, a, b)
        elif final == "J":
            for y in range(self.h):
                if n[0] >= 2 or (n[0] == 0 and y > self.y) or (n[0] == 1 and y < self.y):
                    self._erase(y, 0, self.w)
            if n[0] == 0:
                self._erase(self.y, self.x, self.w)
        elif final == "m":
            self._sgr(n)

    def _sgr(self, n: list[int]) -> None:
        fg, bg = self.style
        i = 0
        while i < len(n):
            if n[i] == 0:
                fg = bg = None
            elif n[i] in (38, 48) and n[i + 1:i + 2] == [2]:
                rgb = tuple(n[i + 2:i + 5])
                fg, bg = (rgb, bg) if n[i] == 38 else (fg, rgb)
                i += 4
            elif n[i] in (38, 48) and n[i + 1:i + 2] == [5]:
                i += 2
            elif n[i] == 39:
                fg = None
            elif n[i] == 49:
                bg = None
            i += 1
        self.style = (fg, bg)


class _StartupInfoEx(ctypes.Structure):
    class _StartupInfo(ctypes.Structure):
        _fields_ = [("cb", w.DWORD), ("r1", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR),
                    ("rest", w.DWORD * 8), ("show", w.WORD), ("cb2", w.WORD), ("r2", ctypes.c_void_p),
                    ("hin", w.HANDLE), ("hout", w.HANDLE), ("herr", w.HANDLE)]
    _fields_ = [("info", _StartupInfo), ("attributes", ctypes.c_void_p)]


class _ProcessInfo(ctypes.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]


class Terminal:
    def __init__(self, cmd: list[str], width: int = 100, height: int = 30, cwd: str | None = None):
        self.k = k = ctypes.WinDLL("kernel32", use_last_error=True)
        k.CreatePseudoConsole.argtypes = [w._COORD, w.HANDLE, w.HANDLE, w.DWORD, ctypes.POINTER(w.HANDLE)]
        k.ResizePseudoConsole.argtypes = [w.HANDLE, w._COORD]
        k.ClosePseudoConsole.argtypes = [w.HANDLE]
        k.UpdateProcThreadAttribute.argtypes = [ctypes.c_void_p, w.DWORD, ctypes.c_size_t, ctypes.c_void_p,
                                                ctypes.c_size_t, ctypes.c_void_p, ctypes.c_void_p]
        for name in ("CloseHandle", "WaitForSingleObject", "TerminateProcess", "GetExitCodeProcess"):
            getattr(k, name).argtypes = {"CloseHandle": [w.HANDLE], "WaitForSingleObject": [w.HANDLE, w.DWORD],
                                         "TerminateProcess": [w.HANDLE, w.UINT],
                                         "GetExitCodeProcess": [w.HANDLE, w.LPDWORD]}[name]
        self.picture = Picture(width, height)
        self.raw = bytearray()
        in_r, self.in_w, self.out_r, out_w = (w.HANDLE() for _ in range(4))
        self._check(k.CreatePipe(ctypes.byref(in_r), ctypes.byref(self.in_w), None, 0))
        self._check(k.CreatePipe(ctypes.byref(self.out_r), ctypes.byref(out_w), None, 0))
        self.pc = w.HANDLE()
        if k.CreatePseudoConsole(w._COORD(width, height), in_r, out_w, 0, ctypes.byref(self.pc)):
            raise OSError("CreatePseudoConsole failed")
        size = ctypes.c_size_t()
        k.InitializeProcThreadAttributeList(None, 1, 0, ctypes.byref(size))
        self._attributes = ctypes.create_string_buffer(size.value)
        self._check(k.InitializeProcThreadAttributeList(self._attributes, 1, 0, ctypes.byref(size)))
        self._check(k.UpdateProcThreadAttribute(self._attributes, 0, 0x20016, self.pc,
                                                ctypes.sizeof(w.HANDLE), None, None))
        si, pi = _StartupInfoEx(), _ProcessInfo()
        si.info.cb = ctypes.sizeof(si)
        si.info.rest[7] = 0x100      # STARTF_USESTDHANDLES with none given: take the console's, not ours
        si.attributes = ctypes.addressof(self._attributes)
        line = ctypes.create_unicode_buffer(subprocess.list2cmdline(cmd))
        self._check(k.CreateProcessW(None, line, None, None, False, 0x80000, None, cwd,
                                     ctypes.byref(si), ctypes.byref(pi)))
        k.CloseHandle(pi.thread)
        k.CloseHandle(in_r)
        k.CloseHandle(out_w)
        self.process = w.HANDLE(pi.process)
        self._lock = threading.Lock()
        self._reader = threading.Thread(target=self._read, daemon=True)
        self._reader.start()

    def _check(self, ok: int) -> None:
        if not ok:
            raise ctypes.WinError(ctypes.get_last_error())

    def _read(self) -> None:
        import codecs
        decode = codecs.getincrementaldecoder("utf-8")("replace").decode
        buf, n = ctypes.create_string_buffer(65536), w.DWORD()
        while self.k.ReadFile(self.out_r, buf, len(buf), ctypes.byref(n), None) and n.value:
            with self._lock:
                self.raw += buf.raw[:n.value]
                self.picture.feed(decode(buf.raw[:n.value]))

    def send(self, text: str) -> None:
        """Bytes as a terminal sends them: text, or a key's escape sequence."""
        data = text.encode("utf-8")
        self._check(self.k.WriteFile(self.in_w, data, len(data), ctypes.byref(w.DWORD()), None))

    def key(self, vk: int, scan: int, char: int = 0, state: int = 0) -> None:
        """One press and release with everything Windows Terminal says about
        a key (its win32-input-mode: vk, scan code, character, down, state).

        From the first of these on, ConPTY takes a lone ESC byte for the
        start of another and holds it, so Esc has to be pressed this way too."""
        for down in (1, 0):
            self.send(f"\x1b[{vk};{scan};{char};{down};{state};1_")

    def type(self, text: str) -> None:
        """Typed by a person: one key at a time."""
        for ch in text:
            self.send("\r" if ch == "\n" else ch)
            time.sleep(0.03)

    def text(self) -> str:
        with self._lock:
            return self.picture.text()

    def wait(self, pattern: str, seconds: float = 30) -> re.Match:
        """Until the screen matches; the match. The failure shows the screen."""
        end = time.monotonic() + seconds
        ended = False
        while True:
            text = self.text()
            if m := re.search(pattern, text, re.M):
                return m
            if time.monotonic() > end:
                raise AssertionError(f"never saw {pattern!r} (exit {self.exit_code()}) on:\n{text}")
            if not ended and self.exit_code() is not None:
                ended, end = True, time.monotonic() + 0.5     # only what it drew last is still to come
            time.sleep(0.05)

    def resize(self, width: int, height: int) -> None:
        with self._lock:
            self.picture.resize(width, height)
        self.k.ResizePseudoConsole(self.pc, w._COORD(width, height))

    def exit_code(self) -> int | None:
        code = w.DWORD()
        if self.k.WaitForSingleObject(self.process, 0) != 0:
            return None
        self.k.GetExitCodeProcess(self.process, ctypes.byref(code))
        return code.value

    def wait_exit(self, seconds: float = 20) -> int:
        end = time.monotonic() + seconds
        while (code := self.exit_code()) is None:
            if time.monotonic() > end:
                raise AssertionError(f"still running, with:\n{self.text()}")
            time.sleep(0.05)
        time.sleep(0.2)                # the last of what it drew
        return code

    def close(self) -> None:
        if self.exit_code() is None:
            self.k.TerminateProcess(self.process, 1)
            self.k.WaitForSingleObject(self.process, 5000)
        self.k.CloseHandle(self.in_w)
        self.k.ClosePseudoConsole(self.pc)     # which ends the reader
        self._reader.join(5)
        self.k.CloseHandle(self.out_r)
        self.k.CloseHandle(self.process)
