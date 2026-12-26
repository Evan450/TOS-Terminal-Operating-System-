-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  HELPER - remembers the commands a person runs                 ║
-- ║                                                                ║
-- ║  The part that stays loaded, and only for people who switched  ║
-- ║  HELPER on. The shell tells it each line (S.habit); it adds    ║
-- ║  one line to ~/.helper.log. What to make of them is in         ║
-- ║  helper/book.lua and helper/model.lua, loaded when asked.      ║
-- ╚══════════════════════════════════════════════════════════════╝

local computer, component = require("computer"), require("component")

local M = {}

-- The log is there while HELPER is on; `helper off` calls it OFF.
M.LOG, M.OFF, M.CFG = "/.helper.log", "/.helper.off", "/.helper.cfg"
M.MOST = 24 * 1024                       -- bytes of log; the oldest quarter goes then

function M.home(S)
  return require("shell.panels.helpers").homeOf(S)
end

-- ── What is not remembered ─────────────────────────────────────────

-- The log is a file. Any line that could hold a password stays out of it: a
-- compass.lua lost costs nothing.
local SECRET = { "pass", "secret", "token", "vault", "keychain", "trust", "crypt", "tape-auth",
                 "enroll", "usermod", "://[^%s/]*@" }
-- What follows one of these can be anything, and is set once, not each day.
local SETS = { export = true, set = true, env = true, alias = true, unalias = true }
-- Nothing that deletes, stops or logs out is offered at one key; and HELPER's
-- own lines, and those about the screen, are nobody's routine.
local NOT_OURS = {}
for w in ([[rm rmdir del delete remove trash format wipe erase clean reset flash userdel kill
  reclaim strip overlay uninstall reboot shutdown halt logout exit quit cli tui helper cls clear
  history why sudo desktop umount unmount restore merge forget eject stop disable destroy
  scram]]):gmatch("%S+") do NOT_OURS[w] = true end

local function clean(text)
  local low = text:lower()
  for _, s in ipairs(SECRET) do if low:find(s, 1, s:sub(1, 3) ~= "://") then return false end end
  for w in low:gmatch("[%w_%-]+") do if NOT_OURS[w] then return false end end
  return not SETS[low:match("^%s*(%S+)%s+%S")]
end

--- Is this a line to remember?
--! As it is typed and as it runs: `ta log add hunter2 hello`, with `ta` an
--! alias of tape-auth, went into the log with its passphrase, and `zap x`, an
--! alias of rm, was offered at one key. (test_helper_session.lua)
function M.worth(S, line)
  if #line < 2 or #line > 160 or line:find("%c") or not clean(line) then return false end
  local helpers = require("shell.panels.helpers")
  for part in line:gmatch("[^|&]+") do
    local runs = helpers.expandAlias(S, helpers.splitLine(part))
    if #runs > 0 and not clean(table.concat(runs, " ")) then return false end
  end
  return true
end

local function quoted(path)
  return path:find("[^%w/._~%-]") and '"' .. path .. '"' or path
end

--- `edit notes.txt` means something else in every folder. A line that names
--- something in the folder it was typed in is remembered with that folder,
--- as "cd ~/src && edit notes.txt": what is offered is a line anybody can
--- read, and it does what it did.
function M.whole(S, line, cwd)
  local home = M.home(S)
  local function short(p)
    if p == home then return "~" end
    return p:sub(1, #home + 1) == home .. "/" and "~" .. p:sub(#home + 1) or p
  end
  if line:match("^cd%s+%S") and not line:find("[&|;]") then return "cd " .. quoted(short(S.cwd)) end
  --! The shell's own rules for a word: `date >out.txt` and `cat 'my notes'`
  --! named nothing here, and run in another folder they wrote, or missed, a
  --! file there. (test_helper_session.lua)
  local words = require("shell.panels.helpers").splitLine((line:gsub("[|&<>]+", " %0 ")))
  for i = 2, #words do
    local word = words[i]
    if word:match("^%.%.?/") or word == "." or word == ".."
       or word ~= "" and not word:find("^[/~%-&|<>]") and S.F.exists(S.F.join(cwd, word)) then
      return "cd " .. quoted(short(cwd)) .. " && " .. line
    end
  end
  return line
end

-- ── Where and when ─────────────────────────────────────────────────

--- The machine and screen, and with a navigation upgrade (a tablet) the
--- 32-block square of the map as well.
function M.spot(S)
  local id = ""
  pcall(function() id = computer.address():sub(1, 4) end)
  id = id .. "-" .. tostring(S.displayIdx or 1)
  pcall(function()
    local nav = component.list("navigation", true)()
    local x, _, z = component.invoke(nav, "getPosition")
    if x then id = ("%s@%d,%d"):format(id, math.floor(x / 32), math.floor(z / 32)) end
  end)
  return id
end

--- Minutes since 1970 and the minute of the Minecraft day, or nil when this
--- machine cannot tell the real time. os.time() is the game's clock.
function M.clock()
  local fs = _G._TOS and _G._TOS.fs
  local real = fs and fs.hostTime and fs.hostTime()
  if not real then return nil end
  return math.floor(real / 60), math.floor(os.time() / 60) % 1440
end

-- ── The log ────────────────────────────────────────────────────────

--- Hand `fn` each line of the log, the newest `bytes` of it at most.
function M.each(S, bytes, fn)
  local path = M.home(S) .. M.LOG
  local size = S.F.exists(path) and S.F.size(path) or 0
  local h = size > 0 and S.F.open(path, "r")
  if not h then return end
  local skip = size > bytes
  if skip then h:seek("set", size - bytes) end
  local rest = ""
  while true do
    local piece = h:read(2048)
    if not piece then break end
    rest = rest .. piece
    local from = 1
    while true do
      local at = rest:find("\n", from, true)
      if not at then break end
      if skip then skip = false                 -- the half line it began in
      else fn(rest:sub(from, at - 1)) end
      from = at + 1
    end
    rest = rest:sub(from)
    if #rest > 4096 then rest = "" end          -- not a log
  end
  h:close()
end

--- Keep the lines `keep` says yes to, of the newest `bytes`. Written beside
--- and then put in its place, so a full disk costs nothing; the name is the
--- one the boot finishes after a power cut (fs.sweepAtomic).
function M.rewrite(S, bytes, keep)
  local path = M.home(S) .. M.LOG
  local out = S.F.open(path .. ".tos-tmp", "w")
  if not out then return false, "cannot write " .. path end
  local buf, ok = {}, true
  local function flush()
    if #buf > 0 then
      local called, wrote = pcall(out.write, out, table.concat(buf, "\n") .. "\n")
      ok, buf = ok and called and wrote ~= nil and wrote ~= false, {}
    end
  end
  M.each(S, bytes, function(l)
    if not keep or keep(l) then buf[#buf + 1] = l end
    if #buf >= 20 then flush() end
  end)
  flush()
  out:close()
  if not ok then S.F.remove(path .. ".tos-tmp"); return false, "the disk is full" end
  S.F.remove(path)
  return S.F.rename(path .. ".tos-tmp", path)
end

--- Add one entry. `kind`: see model.lua.
--! No log, no entry: this person switched HELPER off, or had it forget them,
--! at another screen. Writing one put it back on for good, with what `helper
--! off` had kept beside it, where nothing read it. (test_helper_session.lua)
function M.note(S, line, kind, folder)
  local path = M.home(S) .. M.LOG
  if not S.F.exists(path) then M.unwatch(S); return false end
  local t, g = M.clock()
  if not t then return false end
  local function plain(s) return (tostring(s):gsub("%c", " ")) end
  local ok = S.F.appendFile(path, ("%d %d %s %s.\t%s\t%s\n"):format(t, g, kind or "-",
    M.spot(S), plain(folder or S.cwd), plain(line)))
  if ok and S.F.size(path) > M.MOST then pcall(M.rewrite, S, math.floor(M.MOST * 3 / 4)) end
  return ok
end

-- ── What the shell calls ───────────────────────────────────────────

--- Told a line before it runs; returns what to call when it is done. nil: it
--- is not remembered.
local function habit(S, line)
  line = line:match("^%s*(.-)%s*$")
  local mine = S._helper
  if S._sudo or not M.worth(S, line) then return nil end
  local cwd = S.cwd
  local picked = mine.picked == line
  local whole = picked and mine.whole or M.whole(S, line, cwd)
  local kind = picked and "p" or not mine.prev and "f" or "-"
  mine.picked, mine.whole = nil, nil
  return function()
    if S.lastFailure then
      -- Not a habit, but worth knowing: helper offers a way on.
      mine.failed = { line = line, at = computer.uptime(), what = S.lastFailure }
      return
    end
    mine.failed = nil
    -- Again: where a cd led to, or a file it made. A pick stays the line it is.
    if not picked and (line:match("^cd%s") or whole == line) then whole = M.whole(S, line, cwd) end
    if M.note(S, whole, kind, cwd) then mine.prev, mine.at = whole, computer.uptime() end
  end
end

-- What was done last, by seat: `cli` and `tui` make a shell each, and going
-- from one to the other is not a new session.
local seats = {}

--- Begin or stop remembering for the person at this shell.
function M.watch(S)
  local seat = S.displayIdx or 1
  if not (seats[seat] and seats[seat].token == S.st) then seats[seat] = { token = S.st } end
  S._helper = seats[seat]
  S.habit = habit
end
function M.unwatch(S) S.habit = nil end

return M
