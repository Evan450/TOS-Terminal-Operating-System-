-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: scp and rsh bring back what they promise        ║
-- ║                                                                    ║
-- ║  scp serves files up to 6144 bytes and rsh returns up to 5 KB of   ║
-- ║  output, each in one packet, and about 4 KB is what one packet     ║
-- ║  holds once it is sealed. Above that the modem refused the answer, ║
-- ║  the machine that had it wrote a line in its own log, and the one  ║
-- ║  that asked waited 30 s for "Timeout". Output past 5 KB was cut    ║
-- ║  without a word (2026-12-23).                                      ║
-- ║                                                                    ║
-- ║  Two machines with the real kernel.net, transfer and remote on     ║
-- ║  each, from fixture_lan.lua; neither has a data card.              ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_net_long_answers.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local AA, BB = "aaaa0000-0000-0000-0000-00000000000a", "bbbb0000-0000-0000-0000-00000000000b"

local function pair()
  local lan = LAN.new()
  local a, b = lan:node("one", AA), lan:node("two", BB)
  lan:trust(a, b)
  for _, n in ipairs({ a, b }) do
    n.disk.mkdir("/public"); n.disk.mkdir("/tmp")
    -- As the fileshare and rshd services arm them; each wires itself up.
    n.net.setServiceArm("fileshare", true); n.net.setServiceArm("rshd", true)
    n.transfer, n.remote = n.require("kernel.net.transfer"), n.require("kernel.net.remote")
  end
  local p = {}
  -- ok, error, the file as it arrived, seconds taken
  function p.scp(from, to)
    a.disk.files[to or "/tmp/f"] = nil
    local t = lan.clock
    local ok, err = lan:call(a, function() return a.transfer.request(BB, from, to or "/tmp/f") end)
    return ok, err, a.disk.files[to or "/tmp/f"], lan.clock - t
  end
  function p.rsh(code)
    local t = lan.clock
    local out, code2 = lan:call(a, function() return a.remote.execute(BB, code) end)
    return out, code2, lan.clock - t
  end
  return p, lan, a, b
end

print("=== scp and rsh bring back what they promise ===")

print("\n-- scp --")
do
  local p, _, _, b = pair()
  local h = assert(io.open("tos/kernel/fs.lua", "rb"))
  local source = h:read("*a"); h:close()
  for _, n in ipairs({ 0, 100, 4000, 4500, 5500, 6144 }) do
    b.disk.put("/public/f", source:sub(1, n))
    local ok, err, got, took = p.scp("/public/f")
    test("a program of " .. n .. " bytes arrives whole", ok == true and got == source:sub(1, n) and took < 5,
      ("%s %s after %.0f s, %s bytes"):format(tostring(ok), tostring(err), took, got and #got or "no"))
  end
  -- The worst there is to write out: every byte takes four on the wire.
  b.disk.put("/public/f", ("\0"):rep(6144))
  local ok, err, got = p.scp("/public/f")
  test("so does one that is all zero bytes", ok == true and got == ("\0"):rep(6144), err)
  b.disk.put("/public/f", ("\"\\\n\1779"):rep(1200))
  ok, err, got = p.scp("/public/f")
  test("...or quotes, backslashes and line ends", ok == true and got == ("\"\\\n\1779"):rep(1200), err)

  b.disk.put("/public/f", ("x"):rep(6145))
  local took
  ok, err, got, took = p.scp("/public/f")
  test("one byte more is refused at once, with the limit", ok == false and got == nil and took < 5
    and tostring(err):find("6144", 1, true) ~= nil, tostring(err) .. " after " .. took .. " s")
  ok, err = p.scp("/public/nothing")
  test("a file that is not there says so", ok == false and tostring(err):find("not found", 1, true) ~= nil, err)
  b.disk.put("/public/g", "hello")
  ok, err, got = p.scp("/public/../public//g")
  test("a path written another way is the same file", ok == true and got == "hello", err)
end

print("\n-- rsh --")
do
  local p = pair()
  for _, n in ipairs({ 1, 300, 400, 460 }) do
    local out, code, took = p.rsh("for i = 1, " .. n .. " do print('line ' .. i) end")
    local _, lines = tostring(out):gsub("\n", "")
    test(n .. " lines come back", out and lines == n - 1 and code == 0 and took < 5
      and out:sub(-#("line " .. n)) == "line " .. n,
      out and (#out .. " bytes") or tostring(code) .. " after " .. took .. " s")
  end
  local out, code, took = p.rsh("for i = 1, 900 do print('line ' .. i) end")
  test("900 lines are cut at 5 KB, and it says so", out and took < 5 and out:find("line 1\n", 1, true) == 1
    and #out > 5000 and #out < 5300 and out:match("[^\n]*$"):find("truncated", 1, true) ~= nil,
    out and out:sub(-40) or tostring(code) .. " after " .. took .. " s")
  out, code = p.rsh("for i = 1, 900 do print('line ' .. i) end error('and then it broke')")
  test("...and the error after them is still there", code == 1
    and tostring(out):find("truncated", 1, true) and tostring(out):find("then it broke", 1, true) ~= nil,
    tostring(out):sub(-60))
  out, code = p.rsh("print(('x'):rep(100000))")
  test("one line of 100 KB is cut the same way", tostring(out):find("truncated", 1, true) ~= nil, code)
  out, code = p.rsh("error(('x'):rep(100000))")
  test("an error of 100 KB comes back as an error", code == 1 and tostring(out):find("Runtime error", 1, true) ~= nil,
    code)
  out, code = p.rsh("print(1 + 2)")
  test("(and a short answer is only itself)", out == "3" and code == 0, out)
end

print("\n-- an answer to the command before --")
do
  -- The first command's answer comes after its 30 seconds are over. It must
  -- not be taken for the answer to the second.
  local p, lan = pair()
  local held
  lan.filter = function(from, to, data)
    if from.addr == BB and data:find("remote_res", 1, true) and not held then
      held = { to = to, data = data }
      return false
    end
  end
  local out = p.rsh("print('first')")
  test("(the first one times out)", out == nil)
  lan.filter = function(from, _, data)
    -- Now it arrives, just before the second command's own.
    if from.addr == BB and data:find("remote_res", 1, true) and held then
      local late = held
      held = nil
      lan.nodes[1].queue[#lan.nodes[1].queue + 1] =
        { "modem_message", AA, BB, 42, 1, late.data }
    end
  end
  out = p.rsh("print('second')")
  test("the second gets its own answer", out == "second", out)
end

print("\n-- a machine from before --")
do
  -- It sends no `req`, and takes one packet or nothing.
  local p, lan, a, b = pair()
  local protocol = a.require("kernel.net.protocol")
  local function ask(kind, payload, answers)
    local got
    local ids = {}
    for _, t in ipairs(answers) do
      ids[#ids + 1] = { type = t, id = a.net.on(t, function(pkt) got = got or pkt end) }
    end
    lan:call(a, function()
      a.net.send(BB, protocol.makePacket(kind, payload, { to = BB }))
      a.net.waitFor(function() return got end, 10)
    end)
    a.net.offAll(ids)
    return got and got.type, got and got.payload or {}
  end
  p.rsh("print(1)")            -- both have verified each other
  b.disk.put("/public/f", ("say \"hi\"\n"):rep(20))
  local kind, pl = ask("file_req", { path = "/public/f" }, { "file_res", "file_deny" })
  test("it still gets a file that fits", kind == "file_res" and pl.data == ("say \"hi\"\n"):rep(20), kind)
  b.disk.put("/public/f", ("say \"hi\"\n"):rep(600))
  kind, pl = ask("file_req", { path = "/public/f" }, { "file_res", "file_deny" })
  test("...and a refusal, not silence, for one that does not", kind == "file_deny"
    and tostring(pl.reason):find("update", 1, true) ~= nil, tostring(kind) .. " " .. tostring(pl.reason))
  kind, pl = ask("remote_exec", { cmd = "for i = 1, 520 do print('line ' .. i) end" }, { "remote_res" })
  test("...and the start of a long output, marked as cut", kind == "remote_res"
    and tostring(pl.output):find("line 1\n", 1, true) == 1
    and tostring(pl.output):find("truncated", 1, true) ~= nil, kind)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed.") end
