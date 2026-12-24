-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: the installer copies bytes, not characters  ║
-- ║                                                                ║
-- ║  install.lua opened both files as text. On OpenOS read(4096)   ║
-- ║  of a text file means 4096 CHARACTERS, and a character that    ║
-- ║  lies across the end of a 2048-byte disk block is read as two  ║
-- ║  halves, each replaced by U+FFFD. A minimal install on the     ║
-- ║  headless machine (2026-12-23) came out with `elseif` as       ║
-- ║  `enseif` in core.lua: the right size, "All 37 files           ║
-- ║  verified", and no `help`, `ls` or `cat`.                      ║
-- ║                                                                ║
-- ║  copyFileChunked, sameBytes and verifyCopy are LIFTED from     ║
-- ║  install.lua and run over files that read as OpenOS 1.8.9's do ║
-- ║  (its lib/buffer.lua and lib/core/full_buffer.lua, read in the ║
-- ║  emulator's jar; the model below is not its code).             ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_install_copy_bytes.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- ── What OpenComputers' unicode library makes of bytes ─────────────
-- A list of { text, bytes taken }: a byte that is no part of a whole
-- character counts as one, and is given back as U+FFFD.
local function characters(s)
  local out, i = {}, 1
  while i <= #s do
    local c = s:byte(i)
    local n = c < 0x80 and 1 or c >= 0xF0 and 4 or c >= 0xE0 and 3 or c >= 0xC0 and 2 or 0
    local whole = n == 1 or (n > 1 and i + n - 1 <= #s
      and s:sub(i + 1, i + n - 1):match("^[\x80-\xBF]+$") ~= nil)
    if whole then out[#out + 1] = s:sub(i, i + n - 1); i = i + n
    else out[#out + 1] = "\u{FFFD}"; i = i + 1 end
  end
  return out
end

-- ── A disk, and files on it that read as OpenOS's do ───────────────
local BLOCK = 2048
local disk = {}
local function open(path, mode)
  if mode:sub(1, 1) == "w" then
    local parts = {}
    return {
      write = function(self, s) parts[#parts + 1] = s; return self end,
      flush = function(self) return self end,
      close = function() disk[path] = table.concat(parts) end,
    }
  end
  local data, pos, buf = disk[path], 1, ""
  if not data then return nil, path end
  local text = not mode:find("b", 1, true)
  local function len(s) return text and #characters(s) or #s end
  local function sub(s, n)
    return text and table.concat(characters(s), "", 1, n) or s:sub(1, n)
  end
  return {
    read = function(_, n)
      local got = ""
      while true do
        local need = n - len(got)
        if need < 1 then return got end
        if buf == "" then
          buf = data:sub(pos, pos + BLOCK - 1)
          pos = pos + #buf
          if buf == "" then return got ~= "" and got or nil end
        end
        local piece = len(buf) > need and sub(buf, need) or buf
        got = got .. piece
        buf = buf:sub(#piece + 1)
      end
    end,
    close = function() end,
  }
end

-- ── The installer's own functions ──────────────────────────────────
local h = assert(io.open("install.lua", "rb"))
local src = h:read("a"):gsub("\r\n", "\n"); h:close()
local function lift(name)
  local from = src:find("local function " .. name .. "(", 1, true)
  local to = from and src:find("\nend\n", from, true)
  return from and to and src:sub(from, to + 4) or ""
end
local env = {
  io = { open = open }, pcall = pcall, tostring = tostring, ipairs = ipairs, string = string,
  fs = {
    exists = function(p) return disk[p] ~= nil end,
    size = function(p) return disk[p] and #disk[p] end,
  },
}
local code = lift("copyFileChunked") .. lift("sameBytes") .. lift("verifyCopy")
  .. "\nreturn copyFileChunked, verifyCopy"
local copy, verify = assert(load(code, "=install.lua", "t", env))()
test("found the copy and the check in install.lua", copy and verify)

print("=== the copy ===")
-- Each file has a dash near its start, so that 4096 characters end a little
-- past 4096 bytes, and another whose three bytes lie across the end of a
-- block: the first inside and two out, or two inside and one out.
local damaged, asText = 0, 0
for _, at in ipairs({ 2047, 2048, 4095, 4096, 6143, 8192, 40960 }) do
  local body = "\u{2014}" .. string.rep("x", at - 4) .. "\u{2014} elseif ax==\"set\" then\n" .. string.rep("y", 9000)
  disk["/a"], disk["/b"] = body, nil
  local ok = copy("/a", "/b")
  if not ok or disk["/b"] ~= body then damaged = damaged + 1 end
  local parts, f = {}, open("/a", "r")
  repeat local s = f:read(4096); parts[#parts + 1] = s until not s
  if table.concat(parts) ~= body then asText = asText + 1 end
end
test("a character across the end of a block arrives whole", damaged == 0, damaged .. " of 7 damaged")
test("(read as text, some of them do not: the model shows the fault)", asText > 0, asText)

local every = {}
for i = 0, 255 do every[#every + 1] = string.char(i) end
disk["/a"] = string.rep(table.concat(every), 40)
copy("/a", "/b")
test("any bytes at all do", disk["/b"] == disk["/a"])

print("=== the check ===")
local manifest = { { path = "/one" }, { path = "/two" } }
disk = { ["/d/one"] = "elseif", ["/one"] = "elseif", ["/d/two"] = "same", ["/two"] = "same" }
local missing, wrong = verify("/d", manifest, "")
test("two good files pass", #missing == 0 and #wrong == 0, wrong[1])
disk["/one"] = "enseif"
missing, wrong = verify("/d", manifest, "")
test("a file of the right size and other bytes does not", #wrong == 1, #wrong)
test("...and is named", (wrong[1] or ""):find("/one", 1, true) ~= nil, wrong[1])
disk["/one"], disk["/d/one"] = "elseif", nil
missing, wrong = verify("/d", manifest, "", { ["/one"] = 6, ["/two"] = 4 })
test("a file that was moved, so has no source left, goes by its size",
  #missing == 0 and #wrong == 0, wrong[1])

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
