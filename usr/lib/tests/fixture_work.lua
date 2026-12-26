-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Test fixture: how much work a piece of code does                 ║
-- ║                                                                    ║
-- ║  OpenComputers stops a machine that computes for five seconds      ║
-- ║  without yielding. Seconds depend on the server, so this counts    ║
-- ║  Lua instructions instead, and charges for what costs far more     ║
-- ║  there than here: on a string of 500 characters or more, find,     ║
-- ║  match, gmatch and gsub with a real pattern run in a matcher       ║
-- ║  written in Lua (machine.lua), about 540 instructions for each     ║
-- ║  character they pass (its own code, counted on a 292 KB file).     ║
-- ║  The headless machine ran about 95 million instructions a second.  ║
-- ║                                                                    ║
-- ║  gsub is worse: it builds its answer a character at a time, and    ║
-- ║  each one copies all of the answer so far. That grows with the     ║
-- ║  square of the text: 16, 32, 64 and 128 KB took 0.15, 0.37, 1.1    ║
-- ║  and 4.3 s there (2026-12-24), even with nothing to replace. A     ║
-- ║  byte copied is charged as 1/25 of an instruction, which is what   ║
-- ║  fits those four.                                                  ║
-- ║  Not a test: test_*.lua files dofile it.                           ║
-- ╚══════════════════════════════════════════════════════════════════╝

local WORK = {}
WORK.LONG, WORK.PER_CHAR, WORK.PER_INSTR = 500, 540, 25
local STEP = 1000

local charged = 0
local real = { find = string.find, match = string.match, gmatch = string.gmatch, gsub = string.gsub }

local function charge(s, init, stop)
  charged = charged + WORK.PER_CHAR * math.max(1, stop - init + 1)
end
local function long(s) return type(s) == "string" and #s >= WORK.LONG end

local metered = {}
function metered.find(s, p, init, plain)
  if not long(s) or plain or not real.find(p, "[%^%$%*%+%?%.%(%[%%%-]") then return real.find(s, p, init, plain) end
  local res = table.pack(real.find(s, p, init))
  charge(s, init or 1, res[2] or (real.find(p, "^%^") and (init or 1) or #s))
  return table.unpack(res, 1, res.n)
end
function metered.match(s, p, init)
  if long(s) then
    local _, stop = real.find(s, p, init)
    charge(s, init or 1, stop or (real.find(p, "^%^") and (init or 1) or #s))
  end
  return real.match(s, p, init)
end
function metered.gmatch(s, p, ...)
  if long(s) then charge(s, 1, #s) end
  return real.gmatch(s, p, ...)
end
function metered.gsub(s, p, r, max)
  if long(s) then
    -- One piece is added for each match and for each character in none.
    local at, pieces, n = 1, 0, 0
    while at <= #s and n < (max or math.huge) do
      local a, b = real.find(s, p, at)
      if not a then pieces, at = pieces + #s - at + 1, #s + 1; break end
      if b < a then b = a end
      pieces, n, at = pieces + a - at + 1, n + 1, b + 1
      if real.find(p, "^%^") then break end
    end
    if real.find(p, "^%^") and n == 0 then at, pieces = 1, 0 end
    charge(s, 1, at - 1)
    charged = charged + pieces * (at - 1) // (2 * WORK.PER_INSTR)
  end
  return real.gsub(s, p, r, max)
end

--- Run fn(...) to its end. Returns the instructions it took, then what it
--- returned; raises what it raised. fn may not yield.
function WORK.of(fn, ...)
  local steps, before = 0, charged
  for k, f in pairs(metered) do string[k] = f end
  debug.sethook(function() steps = steps + 1 end, "", STEP)
  local res = table.pack(pcall(fn, ...))
  debug.sethook()
  for k, f in pairs(real) do string[k] = f end
  if not res[1] then error(res[2], 0) end
  return steps * STEP + (charged - before), table.unpack(res, 2, res.n)
end

return WORK
