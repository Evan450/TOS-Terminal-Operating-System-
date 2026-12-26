-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a share that fails says so                      ║
-- ║                                                                    ║
-- ║  `mv /mnt/data/many /public/many`, 300 files on another machine:   ║
-- ║  the listing did not fit one packet, the server dropped the        ║
-- ║  reply, the client read that as an EMPTY folder, copied nothing,   ║
-- ║  said "Moved" and deleted the server's folder (two headless        ║
-- ║  machines, 2026-12-22). Each failure of a remote share had an      ║
-- ║  innocent twin: a lost list was an empty folder, a lost read was   ║
-- ║  the end of the file, a refused last write was a finished copy.    ║
-- ║                                                                    ║
-- ║  Two machines with the real kernel.net, .event, .fs, .securefs     ║
-- ║  and .netfs, over fake modems and disks (fixture_lan.lua).         ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_netfs_honest.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local SRV, CLI = "5e550000-0000-0000-0000-00000000000a", "c11e0000-0000-0000-0000-00000000000b"
local count = function(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

-- A server exporting /srv/data and /srv/more, and a client with both mounted.
local function pair(opts)
  opts = opts or {}
  local lan = LAN.new()
  local sdisk, cdisk = LAN.disk({ capacity = opts.capacity }), LAN.disk()
  for p, d in pairs(opts.remote or {}) do sdisk.put("/srv/data" .. p, d) end
  for p, d in pairs(opts.more or {}) do sdisk.put("/srv/more" .. p, d) end
  for p, d in pairs(opts.localFiles or {}) do cdisk.put(p, d) end
  sdisk.mkdir("/srv/data"); sdisk.mkdir("/srv/more"); cdisk.mkdir("/public"); cdisk.mkdir("/mnt")
  sdisk.put("/etc/netfs-exports.cfg", 'return {'
    .. '{ name = "data", path = "/srv/data", mode = "rw", allow = { "*paired*" } },'
    .. '{ name = "more", path = "/srv/more", mode = "rw", allow = { "*paired*" } } }')
  local srv, cli = lan:node("srv", SRV, { disk = sdisk }), lan:node("cli", CLI, { disk = cdisk })
  lan:trust(srv, cli)
  srv.net.setServiceArm("netfsd", true)
  local nf = cli.require("kernel.netfs")
  assert(cli.fs.mount("/mnt/data", nf.attach(SRV, "data")))
  assert(cli.fs.mount("/mnt/more", nf.attach(SRV, "more")))
  -- the shell's `mv` and `cp` go through securefs, which walks folders itself
  cli.loaded["kernel.users"] = { TIER = { ADMIN = 2 },
    canAccessAs = function() return true end, currentSession = function() return { tier = 3 } end }
  local sfs = cli.require("kernel.securefs")
  sfs.init({ fs = cli.fs, users = cli.loaded["kernel.users"], log = cli.loaded["kernel.log"] })
  lan:call(cli, function() return cli.fs.exists("/mnt/data") end)
  return lan, srv, cli, sfs
end

local isReply = function(from, data) return from.addr == SRV and data:find('"nfs_res"', 1, true) end

print("=== a share that fails says so ===")

print("\n-- a folder whose listing does not fit one packet --")
do
  local many = {}
  for i = 1, 300 do many[("/many/a-longer-file-name-%04d.txt"):format(i)] = "file " .. i end
  many["/many/sub/deep.txt"] = "deep"
  local lan, srv, cli, sfs = pair({ remote = many })
  local names, seen = lan:call(cli, function() return cli.fs.list("/mnt/data/many") end), {}
  for _, n in ipairs(names) do seen[n] = true end
  test("every entry is listed", #names == 301 and count(seen) == 301, #names .. " entries")
  test("...a folder still ends in /", seen["sub/"] == true)
  local ok, err = lan:call(cli, function() return sfs.copy("/mnt/data/many", "/public/many") end)
  test("securefs copies the folder", ok == true, err)
  local got = 0
  for i = 1, 300 do
    if cli.disk.files[("/public/many/a-longer-file-name-%04d.txt"):format(i)] == "file " .. i then got = got + 1 end
  end
  test("...all of it", got == 300 and cli.disk.files["/public/many/sub/deep.txt"] == "deep", got)
  test("...and no packet was too big for the modem", (srv.tooBig or 0) == 0, srv.tooBig)
end

print("\n-- the last bytes a card takes --")
do
  -- The kernel let through what the card then refused, two bytes under 8192.
  local _, srv = pair()
  local P = srv.net.getProtocol()
  local size, wrong, near = nil, nil, 0
  local serialize = P.serialize
  P.serialize = function(...) local s = serialize(...); size = #s; return s end
  srv.tooBig = nil
  for n = 7900, 8192 do
    local pkt = P.makePacket(P.TYPE.PONG, { fill = ("x"):rep(n) }, { to = CLI })
    local sent = srv.net.send(CLI, pkt)
    if (sent == true) ~= (size + 2 <= 8192) then wrong = size end
    if math.abs(size - 8190) < 5 then near = near + 1 end
  end
  P.serialize = serialize
  test("the kernel refuses what the card would", srv.tooBig == nil, srv.tooBig)
  test("...and nothing smaller", wrong == nil and near > 0, tostring(wrong) .. ", " .. near)
end

print("\n-- a folder that could not be listed --")
do
  local lan, _, cli, sfs = pair({ remote = { ["/box/keep.txt"] = "keep me" } })
  lan.filter = function(from, _, data)      -- the server answers everything but the listing
    return not (isReply(from, data) and lan.dropList)
  end
  local fs = cli.fs
  -- stat works, list does not: the worst case, since the folder is known to exist
  local calls = 0
  local net = cli.net
  local realSend = net.send
  net.send = function(to, pkt, port)
    if type(pkt.payload) == "table" then lan.dropList = pkt.payload.op == "list"; calls = calls + 1 end
    return realSend(to, pkt, port)
  end
  local items, lerr = lan:call(cli, function() return fs.list("/mnt/data/box") end)
  test("fs.list gives a reason with its empty list", #items == 0 and type(lerr) == "string", lerr)
  local ok, err = lan:call(cli, function() return sfs.copy("/mnt/data/box", "/public/box") end)
  test("securefs.copy of it fails", ok == false, tostring(ok) .. " " .. tostring(err))
  ok, err = lan:call(cli, function() return fs.copy("/mnt/data/box", "/public/box2") end)
  test("kernel.fs.copy of it fails", ok == false, tostring(ok) .. " " .. tostring(err))
end

print("\n-- reads --")
do
  local big = {}
  for i = 1, 2000 do big[i] = ("%05d,"):format(i) end
  big = table.concat(big)
  local lan, srv, cli = pair({ remote = { ["/big.txt"] = big, ["/one.txt"] = ("ONE."):rep(3000) },
    more = { ["/two.txt"] = ("two."):rep(3000) } })
  local fs = cli.fs

  -- the third block's reply is lost on the way
  local nth = 0
  lan.filter = function(from, _, data)
    if isReply(from, data) and #data > 1500 then nth = nth + 1; return nth ~= 3 end
  end
  local ok, err = lan:call(cli, function() return fs.copy("/mnt/data/big.txt", "/public/big.txt") end)
  test("one lost reply does not cut a copy short", ok == true and cli.disk.files["/public/big.txt"] == big,
    tostring(ok) .. " " .. tostring(err) .. ", " .. #(cli.disk.files["/public/big.txt"] or "") .. " of " .. #big)
  test("...and it really was lost", nth >= 3, nth)

  -- the server goes away half way through
  nth = 0
  lan.filter = function(from, _, data)
    if isReply(from, data) and #data > 1500 then nth = nth + 1 end
    return nth < 4
  end
  ok, err = lan:call(cli, function() return fs.copy("/mnt/data/big.txt", "/public/half.txt") end)
  test("a server that goes away mid-copy is a failed copy", ok == false, tostring(ok) .. " " .. tostring(err))
  local data, rerr = lan:call(cli, function() return fs.readFile("/mnt/data/big.txt") end)
  test("...and a failed readFile", data == nil and type(rerr) == "string", rerr)
  lan.filter = nil
  lan:run(130)

  -- a read the server's own disk refuses is not the end of the file either
  local realRead = srv.disk.proxy.read
  local reads = 0
  srv.disk.proxy.read = function(h, n)
    reads = reads + 1
    if reads > 3 then return nil, "disk removed" end
    return realRead(h, n)
  end
  ok, err = lan:call(cli, function() return fs.copy("/mnt/data/big.txt", "/public/bad.txt") end)
  test("a read the server's disk refuses fails the copy, and says why",
    ok == false and tostring(err):find("disk removed", 1, true) ~= nil, tostring(ok) .. " " .. tostring(err))
  srv.disk.proxy.read = realRead

  -- two mounts of one host, read at the same moment
  local nf = cli.require("kernel.netfs")
  cli.fs.mount("/mnt/a", nf.attach(SRV, "data")); cli.fs.mount("/mnt/b", nf.attach(SRV, "more"))
  local a = lan:spawn(cli, function() return fs.readFile("/mnt/a/one.txt") end)
  local b = lan:spawn(cli, function() return fs.readFile("/mnt/b/two.txt") end)
  test("two mounts of one host finish", lan:join({ a, b }, 120))
  test("...with the first file's bytes", a.res and a.res[2] == ("ONE."):rep(3000))
  test("...and the second's", b.res and b.res[2] == ("two."):rep(3000))

  -- seek counts from what the program has read, not from what was fetched
  local pos, nxt, back = lan:call(cli, function()
    local h = assert(fs.open("/mnt/data/big.txt", "r"))
    h:read(12)
    local at = h:seek("cur", 0)
    local six = h:read(6)
    h:seek("cur", -12)
    local again = h:read(6)
    h:close()
    return at, six, again
  end)
  test("seek(\"cur\", 0) after reading 12 bytes is 12", pos == 12, pos)
  test("...and the next bytes are the 13th on", nxt == "00003,", nxt)
  test("...and seeking back goes back from there", back == "00002,", back)
end

print("\n-- writes --")
do
  local lan, srv, cli, sfs = pair({ capacity = 3000 + 400, remote = { ["/fill.bin"] = ("f"):rep(3000) },
    localFiles = { ["/public/note.txt"] = ("n"):rep(3500) } })
  local fs = cli.fs
  local ok, err = lan:call(cli, function() return sfs.copy("/public/note.txt", "/mnt/data/note.txt") end)
  test("a copy to a full remote disk fails", ok == false, tostring(ok))
  test("...and says the disk is full", tostring(err):find("not enough space", 1, true) ~= nil, err)
  ok, err = lan:call(cli, function() return fs.writeFile("/mnt/data/w.txt", ("w"):rep(900)) end)
  test("writeFile to it fails", ok == false, tostring(ok) .. " " .. tostring(err))
  ok, err = lan:call(cli, function() return fs.appendFile("/mnt/data/fill.bin", ("a"):rep(900)) end)
  test("appendFile to it fails", ok == false, tostring(ok) .. " " .. tostring(err))
  test("...and the file it could not add to is whole", #srv.disk.files["/srv/data/fill.bin"] == 3000)
  local wrote, closed, why = lan:call(cli, function()
    local h = assert(fs.open("/mnt/data/h.txt", "w"))
    local w = h:write(("x"):rep(900))
    local c, cerr = h:close()
    return w, c, cerr
  end)
  test("a program's close() reports the write that did not happen",
    wrote == true and closed == false and type(why) == "string", tostring(closed) .. " " .. tostring(why))

  srv.disk.capacity = 1e6
  local zeros, mixed = ("\0"):rep(10000), {}
  for i = 1, 9000 do mixed[i] = string.char((i * 7 + i // 256) % 256) end
  mixed = table.concat(mixed)
  cli.disk.put("/public/zeros.bin", zeros); cli.disk.put("/public/mixed.bin", mixed)
  for name, want in pairs({ zeros = zeros, mixed = mixed }) do
    ok, err = lan:call(cli, function() return fs.copy("/public/" .. name .. ".bin", "/mnt/data/" .. name) end)
    test(name .. ": a binary file can be written", ok == true and srv.disk.files["/srv/data/" .. name] == want,
      tostring(err) .. ", " .. #(srv.disk.files["/srv/data/" .. name] or ""))
    ok, err = lan:call(cli, function() return fs.copy("/mnt/data/" .. name, "/public/back") end)
    test(name .. ": ...and read back", ok == true and cli.disk.files["/public/back"] == want, err)
  end

  -- one lost acknowledgement must not write a block twice
  local text = {}
  for i = 1, 2500 do text[i] = ("%05d,"):format(i) end
  text = table.concat(text)
  cli.disk.put("/public/text", text)
  local nth = 0
  lan.filter = function(from, _, data) if isReply(from, data) then nth = nth + 1; return nth ~= 5 end end
  ok, err = lan:call(cli, function() return fs.copy("/public/text", "/mnt/data/text") end)
  lan.filter = nil
  local got = srv.disk.files["/srv/data/text"] or ""
  test("a lost acknowledgement: the copy is right, or it says it failed", ok == false or got == text,
    tostring(ok) .. ", " .. #got .. " of " .. #text)
  test("...and here it is right", ok == true and got == text, tostring(err) .. ", " .. #got .. " of " .. #text)
end

print("\n-- who is asking --")
do
  local lan, _, cli = pair({ remote = { ["/a.txt"] = "aaa" }, more = { ["/b.txt"] = "bbb" } })
  lan:run(70)     -- the server's proof of who we are is good for 60 s
  local a = lan:spawn(cli, function() return cli.fs.readFile("/mnt/data/a.txt") end)
  local b = lan:spawn(cli, function() return cli.fs.readFile("/mnt/more/b.txt") end)
  lan:join({ a, b }, 60)
  test("two requests at once are both answered, not one refused",
    a.res and a.res[2] == "aaa" and b.res and b.res[2] == "bbb",
    tostring(a.res and a.res[3] or a.res and a.res[2]) .. " / " .. tostring(b.res and b.res[3] or b.res and b.res[2]))
end

print("\n-- an export file that does not load --")
do
  local lan, srv, cli = pair({ remote = { ["/a.txt"] = "aaa" } })
  local read = function() return lan:call(cli, function() return cli.fs.readFile("/mnt/data/a.txt") end) end
  test("the share is served", read() == "aaa")
  local good = srv.disk.files["/etc/netfs-exports.cfg"]
  local nf = srv.require("kernel.netfs")
  srv.disk.put("/etc/netfs-exports.cfg", "not-a-table")
  local ok = nf.loadExports(srv.fs)            -- what `netfs exports` runs
  test("a broken file is rejected", ok == false)
  test("...and then nothing is served, as the command says", read() == nil and #nf.getExports() == 0)
  test("...and the server does not say it is serving", nf.isEnabled() == false)
  srv.disk.put("/etc/netfs-exports.cfg", good)
  test("a mended file is accepted", nf.loadExports(srv.fs) == true)
  test("...and served", read() == "aaa")
  srv.net.setServiceArm("netfsd", false)
  nf.loadExports(srv.fs)
  test("checking the file does not start a stopped service", nf.isEnabled() == false and read() == nil)
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
