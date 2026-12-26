-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a task means the same wherever it runs          ║
-- ║                                                                    ║
-- ║  A cluster task runs on the Manager or on one of its OpenOS        ║
-- ║  workers, and whoever submits it does not choose which. The two    ║
-- ║  disagreed: "return 6*7" was 42 on the Manager and "" on a worker, ║
-- ║  _input was nil on a worker, where it was called inputs and only   ║
-- ║  arrived when it was a table, and print existed on one of them     ║
-- ║  (2026-12-22).                                                     ║
-- ║                                                                    ║
-- ║  Every case below is submitted once, as one job of two tasks: one  ║
-- ║  for the Manager, one for the worker. Both must answer the same.   ║
-- ║  Real clusterd, cluster-manager and openos/cluster-worker.lua.     ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_cluster_task_parity.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- Beside TOS-Dev here, inside it on the public dev branch.
local CLUSTER = "../TOS-Extras/cluster/"
do
  local inside = io.open("TOS-Extras/cluster/README.md", "rb")
  if inside then inside:close(); CLUSTER = "TOS-Extras/cluster/" end
end
local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a"); f:close()
  return s
end
if not read(CLUSTER .. "openos/cluster-worker.lua") then
  print("  SKIP: TOS-Extras is not beside TOS-Dev")
  print("Results: 0 passed, 0 failed"); print("All tests passed."); return
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local PATHS = { CLUSTER .. "master-skeleton/%s.lua", CLUSTER .. "master-skeleton/lib/%s.lua",
  CLUSTER .. "manager-skeleton/usr/lib/%s.lua" }
local MA = "aaaa0000-0000-0000-0000-00000000000a"
local WA = "bbbb0000-0000-0000-0000-00000000000b"
local OA = "dddd0000-0000-0000-0000-00000000000d"
local SECRET = "worker-shared-secret-0123456789"

local lan = LAN.new({ paths = PATHS })
local m, w = lan:node("master", MA), lan:node("w1", WA)
w.disk.put("/etc/cluster-manager.cfg", ([[return { master_address = %q, hostname = "w1",
  worker_bridge_enabled = true, worker_bridge_secret = %q }]]):format(MA, SECRET))
lan:trust(m, w)
m.d, m.api, w.d = m.require("clusterd"), m.require("cluster.api"), w.require("cluster-manager")
assert(m.d.start()); assert(w.d.start())
lan:openos("ow1", OA, CLUSTER .. "openos/cluster-worker.lua",
  ("return { domain_id = 0, hostname = 'ow1', shared_secret = %q }"):format(SECRET))
lan:run(15)
assert(#w.d.workers() == 1, "the worker did not register")

local toWorker = 0
lan.filter = function(_, to, data)
  if to == OA and data:find('"TASK"', 1, true) then toWorker = toWorker + 1 end
end

-- { value, error } from the Manager itself and from the worker.
local function both(code, input, spec)
  spec = spec or {}
  spec.retry_policy = "none"
  spec.tasks = { { code = code, input = input }, { code = code, input = input, via_bridge = true } }
  local id = assert(m.api.submit(spec))
  local before = toWorker
  local j
  for _ = 1, 400 do
    lan:run(0.25)
    j = m.api.getJob(id)
    if j.state ~= "pending" and j.state ~= "running" then break end
  end
  local r = j.assignments_list[1].result or {}
  local out, errs = r.output_inline or {}, r.errors or {}
  return { out[1], errs[1] }, { out[2], errs[2] }, toWorker - before == 1
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b and math.type(a) == math.type(b) end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function show(r)
  local v = r[1]
  if type(v) == "string" then v = ("%q"):format(#v > 40 and v:sub(1, 40) .. "..." or v) end
  return tostring(v) .. (r[2] and " error: " .. tostring(r[2]):sub(1, 90) or "")
end

local NOTHING = {}
local function case(name, code, want, input, spec)
  local here, there, sent = both(code, input, spec)
  if want == NOTHING then want = nil end
  test(name, sent and same(here[1], want) and same(there[1], want) and not here[2] and not there[2],
    ("Manager %s, worker %s%s"):format(show(here), show(there), sent and "" or ", worker not asked"))
end
local function fails(name, code, want, input)
  local here, there, sent = both(code, input)
  test(name, sent and here[2] == there[2] and here[1] == nil and there[1] == nil
    and tostring(here[2]):find(want, 1, true) ~= nil,
    ("Manager %s, worker %s"):format(show(here), show(there)))
end

print("=== a task means the same wherever it runs ===")

print("\n-- what it returns --")
case("a number", "return 6*7", 42)
case("a fraction", "return 0.5", 0.5)
case("text", "return 'hello'", "hello")
case("false", "return false", false)
case("a table", "return { 1, 'two', { three = true }, [10] = 4 }", { 1, "two", { three = true }, [10] = 4 })
case("nothing", "local x = 1", NOTHING)
case("only the first of several", "return 1, 2, 3", 1)
do
  local all = {}
  for i = 0, 255 do all[#all + 1] = string.char(i) end
  case("every byte there is", "local t = {} for i = 0, 255 do t[#t + 1] = string.char(i) end return table.concat(t)",
    table.concat(all))
end
case("12 KB of it", "return ('say \"hi\"\\n'):rep(1300)", ('say "hi"\n'):rep(1300))

print("\n-- what it prints --")
case("printing instead of returning", "print('a', 1) print(true)", "a\t1\ntrue")
case("a returned value goes before what was printed", "print('noise') return 5", 5)
do
  local here, there = both("for i = 1, 1000 do print('line number ' .. i) end")
  test("a long print is cut in the same place, and says so", same(here[1], there[1])
    and tostring(here[1]):find("line number 1\n", 1, true) == 1
    and tostring(here[1]):find("cut", 1, true) ~= nil, show(here) .. " / " .. show(there))
end

print("\n-- what it is given --")
case("_input, a number", "return _input * 2", 42, 21)
case("_input, text", "return _input .. '!'", "hey!", "hey")
case("_input, false", "return _input == false", true, false)
case("_input, a table", "return _input.a[2]", "y", { a = { "x", "y" } })
case("the older name, inputs, for a table", "return inputs[1] * 2", 42, { 21 })
case("inputs is a table even when the input is not", "return type(inputs)", "table", 5)
case("no input", "return type(_input) .. ' ' .. type(inputs)", "nil table")
case("the job's own inputs, when the task has none", "return _input.base + 1", 11, nil, { inputs = { base = 10 } })
case("...and not when it has", "return _input.base + 1", 2, { base = 1 }, { inputs = { base = 10 } })

print("\n-- what it can use --")
case("the same names", [[
  local names = {}
  for _, k in ipairs({ "print", "tostring", "tonumber", "type", "pairs", "ipairs", "next", "select",
      "pcall", "xpcall", "error", "assert", "unpack", "table", "string", "math", "os",
      "require", "load", "io", "debug", "component", "computer", "event", "setmetatable",
      "rawset", "getmetatable", "coroutine", "_G", "_ENV" }) do
    local ok, v = pcall(function() return _ENV[k] end)
    names[k] = ok and type(v) or "error"
  end
  return names.print .. names.assert .. names.next .. names.unpack .. names.os .. names.require
    .. names.load .. names.io .. names.component .. names.setmetatable .. names._G]],
  "function" .. "function" .. "function" .. "function" .. "table" .. ("nil"):rep(6))
case("no string.dump", "return type(string.dump) .. type(string.rep)", "nilfunction")
case("no os beyond the clock", "return type(os.time) .. type(os.exit) .. type(os.remove)", "functionnilnil")
case("spoiling a library spoils only its own", "string.format = nil table.concat = nil math.floor = nil return 1", 1)
case("...the next task has them all", "return string.format('%d', math.floor(1.5))", "1")

print("\n-- how it fails --")
fails("an error", "error('no such luck')", "no such luck")
fails("an error in a line", "local x = 1\nreturn x.y.z", ":2:")
fails("an error that says cancelled is still an error", "error('order cancelled')", "order cancelled")
fails("an error of 20 KB", "error(('x'):rep(20000))", "xxx...")
fails("an error that is a table", "error({ code = 5 })", "table")
do
  -- OpenComputers ends code that computes for 5 s without a pause, with an
  -- error that is a table; its own pcall makes a text of it.
  local stop = setmetatable({}, { __tostring = function() return "too long without yielding" end })
  math.stop = function(text) error(text and tostring(stop) or stop, 0) end
  fails("computing for too long says so", "math.stop()", "split it into smaller tasks")
  fails("...however the machine puts it", "math.stop(true)", "split it into smaller tasks")
  math.stop = nil
end
fails("code that does not parse", "return return", "compile")
fails("a result that cannot be sent", "return { f = pairs }", "a function cannot be sent")
fails("one that holds itself", "local t = {} t.t = t return t", "holds itself")
fails("1/0", "return 1/0", "infinite")
fails("one that is far too big", "return ('x'):rep(100000)", "too big")

do
  local here, there = both("print('got this far') error('and no further')")
  test("what it printed before the error is kept", here[1] == "got this far" and there[1] == here[1]
    and here[2] == there[2] and tostring(here[2]):find("no further", 1, true) ~= nil,
    show(here) .. " / " .. show(there))
end

print("\n-- one text in two files --")
do
  local function world(path)
    local s = read(path):gsub("\r\n", "\n")
    return s:match("\n(%-%- == A TASK'S WORLD.-\n%-%- == end of A TASK'S WORLD\n)")
  end
  local a = world(CLUSTER .. "manager-skeleton/usr/lib/cluster-manager.lua")
  test("the Manager's and the worker's copy are the same", a ~= nil
    and a == world(CLUSTER .. "openos/cluster-worker.lua"))
end

print("\n-- a worker and a Manager that do not know each other's new words --")
do
  -- The new worker made to speak as the old one did, to a Manager that is
  -- told nothing about it: both older halves of the wire at once.
  lan.nodes[#lan.nodes].up = false
  local n
  lan:openos("ow2", "eeee0000-0000-0000-0000-00000000000e", CLUSTER .. "openos/cluster-worker.lua",
    ("return { domain_id = 0, hostname = 'ow2', shared_secret = %q }"):format(SECRET),
    function(src)
      local a, b
      src, a = src:gsub("\n    rev          = 2,", "")
      src, b = src:gsub("tonumber%(frame%.rev%) or 1", "1")
      n = a + b
      return src
    end)
  assert(n == 2, "the worker source changed shape")
  OA = "eeee0000-0000-0000-0000-00000000000e"
  lan:run(40)
  local old
  for _, x in ipairs(w.d.workers()) do if x.hostname == "ow2" then old = x end end
  test("the Manager knows it is an older one", old and old.state == "idle" and old.rev == 1, old and old.rev)
  local _, there, sent = both("print(inputs[1] * 2) return 5", { 21 })
  test("it is still given its inputs and still answers in print", sent and there[1] == "42", show(there))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
