-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Kernel - Time slices for programs                     ║
-- ║                                                            ║
-- ║  OpenComputers gives an OS no way to interrupt a program:  ║
-- ║  debug.sethook is not there. So a program that computes    ║
-- ║  without waiting held every seat, no Ctrl+C reached it,    ║
-- ║  and after 5 seconds the machine stopped it.               ║
-- ║                                                            ║
-- ║  A program is Lua SOURCE when it is loaded, and that can   ║
-- ║  be read on the way in. This puts a small countdown at the ║
-- ║  top of every loop body and before every goto; when it     ║
-- ║  runs out, proc.turn looks at the clock, and gives the     ║
-- ║  others a turn if the program has had its 50 ms.           ║
-- ║                                                            ║
-- ║  Cooperative scheduling stays underneath. Whatever cannot  ║
-- ║  be read here, or does not load afterwards, is loaded as   ║
-- ║  it was written and yields when it chooses to. The kernel  ║
-- ║  and the shell are never touched: theirs yield by hand.    ║
-- ╚══════════════════════════════════════════════════════════╝
--
--! The technique is Cynosure 2's (Ocawesome101): its loader rewrites source
--! too. The three reasons process.lua gave for not taking it up, answered:
--!   * its rewriter guesses at Lua's lexer with patterns. This one knows
--!     strings, long brackets and comments, and gives up on what it does
--!     not know;
--!   * a rewritten copy costs time and memory at every load. Here nothing is
--!     copied: load() is handed the source in pieces as they are read;
--!   * a call and a look at the clock at every loop. Here it is a
--!     subtraction and a comparison, and a call once in some hundred.
-- (test_instrument.lua, test_time_slices.lua)

local computer = require("computer")

local instrument = {}

-- Two locals of the chunk, so an upvalue and not a global: a program that
-- swaps its _ENV, or walks _G, never meets them. All on one line, so an
-- error still names the line the author wrote.
local TICK = " _tk=_tk-1 if _tk<0 then _tk=_tY()end "
local HEAD = "local _tY,_tk=...,0 return function(...)"
local TAIL = "\nend"

--! OpenComputers runs find and match in Lua instead of C once a string has
--! 500 characters, so a long line (a minified program is all long lines) is
--! looked at through a window.
local WINDOW = 440

--- Read Lua source and call put(piece) with the pieces of the same program
--- plus its countdowns, in order. Returns how many countdowns went in, or
--- nil when it met something it does not understand.
--- With `calls` the start of every function gets one too: for code that must
--- not run on by calling itself. It costs a program some 20% where it calls
--- small functions, and as much memory again, so programs go without.
function instrument.scan(src, put, calls)
  local find, sub, match = string.find, string.sub, string.match
  local ticks = 0
  local sent = 1          -- everything before this has been put
  local pos, size = 1, #src
  local close = nil       -- inside a long string or comment: what ends it
  local quote = nil       -- inside a string that goes on to the next line
  local params = false    -- between `function` and the end of its parameters

  local function tickAt(at)      -- the countdown goes before character `at`
    if at > sent then put(sub(src, sent, at - 1)) end
    put(TICK)
    sent, ticks = at, ticks + 1
  end

  while pos <= size do
    if close then
      local _, e = find(src, close, pos, true)
      if not e then break end           -- never closed: load says so
      close, pos = nil, e + 1
    end
    local eol = find(src, "\n", pos, true) or size + 1
    local at = pos                      -- the line is src[at .. eol-1]

    -- Most lines have nothing in them that matters: a few plain searches of
    -- one line say so, and none of its tokens are looked at.
    local line = sub(src, at, eol - 1)
    local plain = not quote and not params
      and not (calls and find(line, "function", 1, true)) and not find(line, "do", 1, true) and not find(line, "repeat", 1, true)
      and not find(line, "goto", 1, true) and not find(line, "[[", 1, true)
      and not find(line, "[=", 1, true) and not find(line, "\\", 1, true)

    if not plain then
      local base, w = at, #line <= WINDOW and line or sub(line, 1, WINDOW)
      -- Look at the line from `at` on. The window moves up when what is
      -- left in it could cut a word in two.
      local function look()
        if at - base > WINDOW - 60 and base + #w < eol then
          base, w = at, sub(src, at, math.min(eol - 1, at + WINDOW - 1))
        end
        return at - base + 1
      end
      while at < eol do
        local i = look()
        if quote then
          local s = find(w, "[\\" .. quote .. "]", i)
          if not s then
            at = base + #w                -- the rest of this window
            if at >= eol then return nil end   -- a string left open
            base, w = at, sub(src, at, math.min(eol - 1, at + WINDOW - 1))
          else
            at = base + s
            if sub(w, s, s) == quote then quote = nil
            else
              local c = sub(src, at, at)
              at = at + 1
              if c == "z" then            -- \z: skips space, lines and all
                local e = at - 1
                while e < size and match(sub(src, e + 1, e + 1), "%s") do e = e + 1 end
                at = e + 1
                if at > eol then eol = find(src, "\n", at, true) or size + 1 end
                base, w = at, sub(src, at, math.min(eol - 1, at + WINDOW - 1))
              end
              -- A backslash at the end of the line leaves at == eol + 1 and
              -- `quote` set: the string goes on.
            end
          end
        else
          local s = find(w, params and "[%a_\"'%-%[)]" or "[%a_\"'%-%[]", i)
          if not s then
            at = base + #w
            if at < eol then base, w = at, sub(src, at, math.min(eol - 1, at + WINDOW - 1)) end
          else
            at = base + s - 1
            local c = sub(w, s, s)
            if c == ")" then
              params, at = false, at + 1
              tickAt(at)
            elseif c == '"' or c == "'" then
              quote, at = c, at + 1
            elseif c == "-" then
              if sub(src, at, at + 1) == "--" then
                local eq = match(sub(src, at + 2, at + 60), "^%[(=*)%[")
                if eq then
                  close, at = "]" .. eq .. "]", at + 4 + #eq
                else at = eol end
              else at = at + 1 end
            elseif c == "[" then
              local eq = match(sub(src, at, at + 58), "^%[(=*)%[")
              if eq then close, at = "]" .. eq .. "]", at + 2 + #eq
              else at = at + 1 end
            else
              i = look()
              local word = match(w, "^[%w_]+", i)
              if word == "goto" then tickAt(at) end
              at = at + #word
              if word == "do" or word == "repeat" then tickAt(at)
              elseif calls and word == "function" then params = true end
            end
            if close then
              local _, e = find(src, close, at, true)
              if not e then at = size + 1; break end
              close, at = nil, e + 1
              if at > eol then eol = find(src, "\n", at, true) or size + 1 end
              base, w = at, sub(src, at, math.min(eol - 1, at + WINDOW - 1))
            end
          end
        end
      end
    else
      at = eol
    end
    pos = math.max(at, eol + 1)
  end
  if sent <= size then put(sub(src, sent)) end
  return ticks
end

-- How many loops go by between two looks at the clock. It is set by what
-- they turn out to cost: computer.uptime() moves in steps of 50 ms, so a
-- stretch is right when it sees a step now and then, not every time. It
-- starts at one, for the program whose first loop reads whole files, and it
-- stays short for the one whose quick loops are followed by slow ones: 128
-- loops of 5 ms are already more than half a second.
local MOST = 128

local function counter(turn)
  local n, last, hit, quiet = 1, computer.uptime(), false, false
  return function()
    local now = computer.uptime()
    local took = now - last
    if took >= 0.1 then n = math.max(1, n // 4)
    elseif took > 0 then
      if hit then n = math.max(1, n // 2) end
      hit, quiet = true, false
    else
      if quiet and n < MOST then n = n * 2 end
      hit, quiet = false, true
    end
    if turn() then last = computer.uptime() else last = now end
    return n
  end
end

--! On a machine too short of memory the program itself is what matters. A
--! countdown is some 50 bytes once compiled, and the pieces read so far are
--! garbage beside the compiled program until the machine next collects.
local ROOM, TIMES = 32 * 1024, 4

local function machineTurn()
  local cfg = package.loaded["kernel.config"]
  if type(cfg) == "table" and cfg.get and cfg.get("timeSlices") == false then return nil end
  local proc = package.loaded["kernel.process"]
  return type(proc) == "table" and proc.turn or nil
end

--- Are programs given time slices on this machine now?
function instrument.on() return machineTurn() ~= nil end

--- load(src, name, "t", env) for a program: the same function, or the same
--- nil and message, with time slices where they can be had.
--- `turn` is called when a countdown runs out. Left out it is the
--- scheduler's; false loads the program as it is written, which is also what
--- the words tos:cooperative near the top of the program ask for (in a string,
--- where a build takes the comments out). `calls`: see instrument.scan.
--- Returns the function and whether it has countdowns.
function instrument.load(src, name, env, turn, calls)
  if type(src) ~= "string" then return load(src, name, "t", env) end
  if turn == nil and not src:sub(1, 2000):find("tos:cooperative", 1, true) then turn = machineTurn() end
  local need = ROOM + TIMES * #src
  if turn and require("kernel.hal").freeMemory(need) >= need and src:byte(1) ~= 27
     and (calls or src:find("do", 1, true) or src:find("repeat", 1, true) or src:find("goto", 1, true)) then
    local pieces = coroutine.wrap(function()
      coroutine.yield(HEAD)
      local n = instrument.scan(src, coroutine.yield, calls)
      --! Without this the pieces so far could be a whole program that stops
      --! short of its last lines. What no Lua takes makes load refuse.
      coroutine.yield(n and TAIL or " = = ")
    end)
    local fn = load(pieces, name or src, "t", env)
    if fn then return fn(counter(turn)), true end
    -- Too many locals for one function, too little memory, a fault of the
    -- program's own: the plain load knows, or knows how to say it.
  end
  return load(src, name, "t", env)
end

return instrument
