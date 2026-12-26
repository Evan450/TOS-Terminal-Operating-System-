-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  Regression Test: a mailbox is never lost to its own size         ║
-- ║                                                                    ║
-- ║  An inbox was written at any size but only read back up to 256 KB. ║
-- ║  58 long mails were enough: the box read as empty, and the next    ║
-- ║  delivery saved a box of one over all of them. On a full disk a    ║
-- ║  delivery emptied inbox.dat, failed to write it, and told the      ║
-- ║  sender the mail had arrived (2026-12-22).                         ║
-- ║                                                                    ║
-- ║  The real mail.lua on the real kernel.net and kernel.fs, over a    ║
-- ║  fake modem and disk (fixture_lan.lua).                            ║
-- ╚══════════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_mail_box_limits.lua   (from TOS-Dev)

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

-- Beside TOS-Dev here, inside it on the public dev branch.
local MAIL = "../TOS-Extras/modules/mail/usr/lib/%s.lua"
do
  local inside = io.open("TOS-Extras/README.md", "rb")
  if inside then inside:close(); MAIL = "TOS-Extras/modules/mail/usr/lib/%s.lua" end
end
do
  local f = io.open((MAIL:format("mail")), "rb")
  if not f then
    print("  SKIP: TOS-Extras is not beside TOS-Dev")
    print("Results: 0 passed, 0 failed"); print("All tests passed."); return
  end
  f:close()
end

local LAN = dofile("usr/lib/tests/fixture_lan.lua")
local A, B = "aaaa0000-0000-0000-0000-00000000000a", "bbbb0000-0000-0000-0000-00000000000b"
local BOX = "/var/mail/bob/inbox.dat"
local kernelUser = { currentSession = function() return { isKernel = true, tier = 3 } end }

local function machine(lan, name, addr, disk)
  local n = lan:node(name, addr, { disk = disk, loaded = { ["kernel.users"] = kernelUser },
    config = { hostname = name } })
  n.mail = n.require("mail")
  return n
end

local function one(capacity)
  local lan = LAN.new({ paths = { MAIL } })
  return machine(lan, "b", B, LAN.disk({ capacity = capacity }))
end

local function letter(i, len)
  return { id = "m" .. i, from = A, fromUser = "alice", to = B, user = "bob", ts = i, sealed = true,
    readable = true, how = "sealed", payload = { subject = "mail " .. i, body = ("words "):rep(1000):sub(1, len) } }
end

-- The box as the next program to open it would see it.
local function inbox(n) return n.mail.inbox("bob") end
local function subjects(list)
  local out = {}
  for _, m in ipairs(list or {}) do out[#out + 1] = m.subject end
  return out
end

print("=== a mailbox is never lost to its own size ===")

print("\n-- many long mails --")
do
  local n = one()
  local worst, last, allTaken = math.huge, 0, true
  for i = 1, 230 do
    allTaken = n.mail._onMeshMail(letter(i, 4096)) and allTaken
    local now = #(inbox(n) or {})
    if now < last then worst = math.min(worst, now) end
    last = now
  end
  test("every delivery is accepted", allTaken)
  test("the box never empties itself", worst > 25, "down to " .. worst)
  local subj = subjects(inbox(n))
  test("the newest mail is the last one", subj[#subj] == "mail 230", subj[#subj])
  local inARow = true
  for i = 2, #subj do
    if tonumber(subj[i]:match("%d+")) ~= tonumber(subj[i - 1]:match("%d+")) + 1 then inARow = false end
  end
  test("only the oldest were dropped", inARow)
  test("the file stays small enough to read back", #n.disk.files[BOX] <= 256 * 1024, #n.disk.files[BOX])
end

print("\n-- 200 ordinary mails, as promised --")
do
  local n = one()
  for i = 1, 203 do n.mail._onMeshMail(letter(i, 300)) end
  local subj = subjects(inbox(n))
  test("200 are kept", #subj == 200, #subj)
  test("...the newest 200", subj[1] == "mail 4" and subj[200] == "mail 203", subj[1])
end

print("\n-- a box an older version let grow too big --")
do
  local n = one()
  local old = {}
  for i = 1, 100 do
    local m = letter(i, 4096)
    old[i] = { id = m.id, from = A, fromUser = "alice", user = "bob", subject = m.payload.subject,
      body = m.payload.body, readable = true, read = false }
  end
  n.disk.put(BOX, n.require("kernel.serialize").encode(old))
  test("it is over the old limit", #n.disk.files[BOX] > 256 * 1024)
  test("it opens", #(inbox(n) or {}) == 100, #(inbox(n) or {}))
  test("a new mail is accepted", n.mail._onMeshMail(letter(101, 100)) == true)
  local subj = subjects(inbox(n))
  test("...and joins what was there", #subj > 25 and subj[#subj] == "mail 101", #subj)
end

print("\n-- a box that cannot be read --")
do
  local n = one()
  n.disk.put(BOX, '{ { id = "m1", subject = "half a fi')
  local list, err = inbox(n)
  test("opening it says so, instead of showing an empty inbox",
    list == nil and type(err) == "string", tostring(list) .. " " .. tostring(err))
  test("a new mail is still accepted", n.mail._onMeshMail(letter(2, 100)) == true)
  local kept = false
  for p, d in pairs(n.disk.files) do if p ~= BOX and d:find("half a fi", 1, true) then kept = p end end
  test("...and the damaged file is kept beside the new one", kept ~= false)
  test("the new box holds the new mail", #(inbox(n) or {}) == 1)

  -- a disk that will not give the file up right now is not a damaged file
  local realRead = n.disk.proxy.read
  n.disk.proxy.read = setmetatable({}, { __call = function() error("computer.halted?", 0) end })
  local ok = n.mail._onMeshMail(letter(3, 100))
  n.disk.proxy.read = realRead
  test("a read error refuses the delivery", ok == false, tostring(ok))
  test("...and leaves the box alone", #(inbox(n) or {}) == 1)
end

print("\n-- a power cut in the middle of a save --")
do
  local n = one()
  n.mail._onMeshMail(letter(1, 100))
  n.disk.files[BOX .. ".tos-tmp"], n.disk.files[BOX] = n.disk.files[BOX], nil
  test("the box is found again", #(inbox(n) or {}) == 1)

  -- The very first save has no old box beside it to tell that it is half done.
  local cuts, bad = 0, {}
  while true do
    n = one()
    local real, left, off = {}, cuts, false
    for _, op in ipairs({ "open", "write", "remove", "rename", "makeDirectory", "close" }) do
      real[op] = n.disk.proxy[op]
      n.disk.proxy[op] = setmetatable({}, { __call = function(_, a, b)
        off, left = off or left == 0, left - 1
        if off then error("the power went", 0) end
        if op == "write" then b = b:sub(1, 60) end      -- a block, not the whole mail
        return real[op](a, b)
      end })
    end
    pcall(n.mail._onMeshMail, letter(1, 3000))
    for op, f in pairs(real) do n.disk.proxy[op] = f end
    if not off then break end
    n.fs.sweepAtomic({ "/var/mail" }, true)
    local list, why = inbox(n)
    if why or #list > 1 then bad[#bad + 1] = cuts .. ": " .. tostring(why) end
    cuts = cuts + 1
  end
  test("a first save cut short is no box, not a damaged one", cuts > 5 and #bad == 0, table.concat(bad, "; "))
end

print("\n-- a full disk --")
do
  local lan = LAN.new({ paths = { MAIL } })
  local disk = LAN.disk({ capacity = 40000 })
  local a, b = machine(lan, "a", A), machine(lan, "b", B, disk)
  lan:trust(a, b)
  assert(b.mail.start())
  for i = 1, 4 do b.mail._onMeshMail(letter(i, 2000)) end
  local before = #(inbox(b) or {})
  disk.put("/filler.bin", ("x"):rep(disk.capacity - disk.proxy.spaceUsed() - 300))
  assert(lan:call(a, function()
    return a.mail.send({ to = B, user = "bob", fromUser = "alice", subject = "urgent", body = ("b"):rep(2000) })
  end))
  local function wait(seconds)
    for _ = 1, seconds do lan:run(1, 0.25); a.mail.tick(); b.mail.tick() end
  end
  wait(20)
  test("the mails already there survive", before == 4 and #(inbox(b) or {}) == 4,
    before .. " then " .. #(inbox(b) or {}))
  test("the sender is not told it arrived", a.mail.pending() == 1, a.mail.pending() .. " pending")
  local said = false
  for _, l in ipairs(b.logs) do if l:find("W mail:", 1, true) then said = true end end
  test("the log says a mail could not be saved", said)

  local box = b.mail.inboxBox("bob")
  test("a mail can still be deleted to make room", box:delete(1) == true and #(inbox(b) or {}) == 3,
    #(inbox(b) or {}))

  disk.files["/filler.bin"] = nil
  wait(400)
  local subj = subjects(inbox(b))
  test("once there is room the mail arrives", subj[#subj] == "urgent", subj[#subj])
  test("...and the sender hears of it", a.mail.pending() == 0, a.mail.pending() .. " pending")
end

-- The mail is in the box, and the power goes before the network has written
-- down that it was delivered, and before the sender heard.
print("\n-- a mail that is offered again --")
do
  local lan = LAN.new({ paths = { MAIL } })
  local a, b = machine(lan, "a", A), machine(lan, "b", B)
  lan:trust(a, b)
  assert(b.mail.start())
  lan.filter = function(from) if from == b then return false end end
  assert(lan:call(a, function()
    return a.mail.send({ to = B, user = "bob", fromUser = "alice", subject = "once", body = "x" })
  end))
  local box
  for _ = 1, 40 do
    lan:run(0.25)
    box = b.disk.files[BOX]
    if box then break end
  end
  test("(it is in the box, and the sender does not know)", box ~= nil and a.mail.pending() == 1)
  for p in pairs(b.disk.files) do if p:find("mesh", 1, true) then b.disk.files[p] = nil end end
  lan.filter = nil
  b = lan:reboot(b, 5, { loaded = { ["kernel.users"] = kernelUser }, config = { hostname = "b" } })
  b.mail = b.require("mail")
  assert(b.mail.start())
  for _ = 1, 400 do lan:run(1, 0.25); a.mail.tick(); b.mail.tick() end
  test("the sender hears that it arrived", a.mail.pending() == 0, a.mail.pending() .. " pending")
  test("...and the mail is there once", table.concat(subjects(inbox(b)), ",") == "once",
    table.concat(subjects(inbox(b)), ","))
end

-- Seen on a 2 MB machine with 900 KB free: a string is built in a buffer that
-- doubles, beside the pieces it is made of, so a 186 KB inbox could not be
-- read and a 143 KB one could be read but not saved ("not enough memory").
-- A mailbox nobody can open or shorten is as good as gone.
print("\n-- a machine that cannot hold the file as one string --")
local function small(n)
  local fs, ser = n.require("kernel.fs"), n.require("kernel.serialize")
  local LIMIT = 64 * 1024
  local OOM = "not enough memory for buffer allocation"
  local readFile, writeFile = fs.readFile, fs.writeFile
  fs.readFile = function(p)
    if fs.size(p) > LIMIT then return nil, OOM end
    return readFile(p)
  end
  fs.writeFile = function(p, d)
    if #d > LIMIT then error(OOM, 0) end
    return writeFile(p, d)
  end
  for _, name in ipairs({ "encode", "compact" }) do
    local real = ser[name]
    ser[name] = function(t)
      local s = real(t)
      if #s > LIMIT then error(OOM, 0) end
      return s
    end
  end
  return n
end
do
  local plain, n = one(), one()
  local old = {}
  for i = 1, 70 do
    old[i] = { id = "old" .. i, from = A, fromUser = "alice", user = "bob", readable = true, read = i < 60,
      subject = "mail " .. i, body = ('a "quoted" } line { \\ ' .. i .. "\n  }, {\n"):rep(110) }
  end
  -- as every version up to 1.0.1 wrote it
  n.disk.put(BOX, plain.require("kernel.serialize").encode(old))
  test("the file is a big one", #n.disk.files[BOX] > 256 * 1024, #n.disk.files[BOX])
  small(n)
  local list, err = inbox(n)
  test("it opens", type(list) == "table" and #list == 70, err or #(list or {}))
  local same = type(list) == "table"
  for i, m in ipairs(list or {}) do
    if m.body ~= old[i].body or m.id ~= old[i].id or m.read ~= old[i].read then same = false end
  end
  test("...with every mail as it was, in order", same)

  local okA, took = pcall(n.mail._onMeshMail, letter(71, 4096))
  test("a new mail is accepted", okA and took == true, took)
  local subj = subjects(inbox(n))
  test("...after the ones that were there", #subj > 25 and subj[#subj] == "mail 71", #subj)
  local count = #subj
  local okD, gone = pcall(function() return n.mail.inboxBox("bob"):delete(1) end)
  test("a mail can be deleted", okD and gone == true and #(inbox(n) or {}) == count - 1, gone)
  local okR, read = pcall(function() return n.mail.inboxBox("bob"):markRead(count - 1) end)
  list = inbox(n) or {}
  test("a mail can be marked read", okR and read == true and list[#list].read == true, read)

  -- still a file any version reads
  local back = plain.require("kernel.serialize").decode(n.disk.files[BOX] or "", { maxBytes = 1e6 })
  test("the file is still an ordinary table", type(back) == "table" and #back == #list
    and #list > 0 and back[1].body == list[1].body, type(back))
end

print("\n-- a small machine keeps a smaller box --")
do
  local n = one()
  n.require("computer").totalMemory = function() return 512 * 1024 end
  for i = 1, 60 do n.mail._onMeshMail(letter(i, 4096)) end
  test("at most a sixteenth of its memory", #n.disk.files[BOX] <= 32 * 1024, #n.disk.files[BOX])
  local subj = subjects(inbox(n))
  test("...the newest", #subj >= 5 and subj[#subj] == "mail 60", #subj)
end

-- The inbox screen holds the box it opened, and every mail read on it is saved.
print("\n-- mail that arrives while the inbox is open --")
do
  local n = one()
  for i = 1, 3 do n.mail._onMeshMail(letter(i, 100)) end
  local open = n.mail.inboxBox("bob")
  test("the screen shows three", #open:list() == 3)
  assert(n.mail._onMeshMail(letter(4, 100)))
  test("reading one marks it", open:markRead(2) == true)
  local list = inbox(n) or {}
  test("...and the new mail is still there", table.concat(subjects(list), ",") == "mail 1,mail 2,mail 3,mail 4",
    table.concat(subjects(list), ","))
  test("...with the right one marked", #list > 1 and list[2].read == true and list[1].read == false)

  open = n.mail.inboxBox("bob")
  open:list()
  assert(n.mail._onMeshMail(letter(5, 100)))
  test("deleting one", open:delete(1) == true)
  local left = table.concat(subjects(inbox(n)), ",")
  test("...deletes that one only", left == "mail 2,mail 3,mail 4,mail 5", left)
  -- somebody else (an admin, a second screen) deleted it first
  local one_, two = n.mail.inboxBox("bob"), n.mail.inboxBox("bob")
  one_:list(); two:list()
  one_:delete(1)
  test("a mail that is gone already is not another one", two:delete(1) == false)
  left = table.concat(subjects(inbox(n)), ",")
  test("...and the next one stays", left == "mail 3,mail 4,mail 5", left)
end

-- The desktop reads the inbox again while its tab is in front. A machine that
-- held a 292 KB box from an older version there was stopped, "too long without
-- yielding", when a mail came in (headless, 2026-12-23): each reading took a
-- third of the time a machine may compute, and there was no room for the
-- delivery's own copy of the box, so it began again and again.
print("\n-- a big old box open on the desktop while a mail arrives --")
do
  local WORK = dofile("usr/lib/tests/fixture_work.lua")
  -- What OC allows is five seconds; the headless machine did about 95 million
  -- instructions in one. A hundredth of that leaves room for a slow server.
  local LIMIT = 5000000
  local plain, n = one(), one()
  local old = {}
  for i = 1, 70 do
    old[i] = { id = "old" .. i, from = A, fromUser = "alice", user = "bob", readable = true, read = true,
      subject = "mail " .. i, body = ("mail " .. i .. " "):rep(500):sub(1, 4000) }
  end
  n.disk.put(BOX, plain.require("kernel.serialize").encode(old))
  test("the file is a big one", #n.disk.files[BOX] > 256 * 1024, #n.disk.files[BOX])

  -- How many mails are in memory at once: each table the decoder made that is
  -- still held somewhere.
  local ser, made = n.require("kernel.serialize"), setmetatable({}, { __mode = "k" })
  local decode = ser.decode
  ser.decode = function(...)
    local res = table.pack(decode(...))
    if type(res[1]) == "table" then made[res[1]] = true end
    return table.unpack(res, 1, res.n)
  end
  local function held()
    collectgarbage(); collectgarbage()
    local c = 0
    for _ in pairs(made) do c = c + 1 end
    return c
  end

  n.loaded["shell.panels.ui"], n.loaded["shell.panels.tabs"] = {}, { find = function() end }
  local app = n.require("mailapp")
  local tab = {}
  local S = { who = "bob", tabs = { tab }, activeTab = 1 }
  local opens, open = 0, n.fs.open
  n.fs.open = function(p, ...)
    if p == BOX then opens = opens + 1 end
    return open(p, ...)
  end

  collectgarbage(); collectgarbage()
  local memory = collectgarbage("count")
  local work = WORK.of(app.refresh, S, tab)
  test("the tab shows it all", tab._box and #tab._box:list() == 70, tab._err)
  collectgarbage(); collectgarbage()
  memory = collectgarbage("count") - memory
  -- On a 2 MB machine the 70 mails left 10 KB free, and mail was turned away
  -- for as long as the tab was open.
  test("...and holds the list, not the mails", memory < 80, string.format("%.0f KB", memory))
  test("...which it can still read", tab._box:get(70).body == old[70].body)
  test("...without much work", work < LIMIT, work)
  opens = 0
  for _ = 1, 5 do app.refresh(S, tab) end
  test("a box nobody touched is not read again", opens == 0 and #tab._box:list() == 70, opens)

  local most, writeTo = 0, n.fs.open
  n.fs.open = function(p, mode, ...)
    if mode == "w" then most = math.max(most, held()) end
    return writeTo(p, mode, ...)
  end
  local took
  work, took = WORK.of(n.mail._onMeshMail, letter(71, 4096))
  test("a new mail is accepted", took == true, took)
  test("...without much work", work < LIMIT, work)
  test("...and without a copy of the box in memory", most > 0 and most <= 72, most)
  n.fs.open = writeTo

  work = WORK.of(app.refresh, S, tab)
  local subj = subjects(tab._box:list())
  test("the tab shows it", #subj > 25 and subj[#subj] == "mail 71" and subj[1] == "mail " .. (72 - #subj), subj[#subj])
  test("...without much work", work < LIMIT, work)
  local same = true
  for i, m in ipairs(tab._box:list()) do
    if i < #subj and m.body ~= old[70 - (#subj - 1) + i].body then same = false end
  end
  test("the mails it kept are as they were", same)

  -- the same mail, offered once more
  local before = n.disk.files[BOX]
  test("a mail it has is acknowledged", n.mail._onMeshMail(letter(71, 4096)) == true)
  test("...and not taken twice: the box is left alone", n.disk.files[BOX] == before)
end

-- A delivery reads the box twice and may read it a third time, on a disk with
-- no room for a copy. Whichever read fails, the box is the old one or the new.
print("\n-- a read that fails somewhere in a delivery --")
local function failing(capacity, why, once)
  local ran, broken, delivered = 0, nil, 0
  for k = 1, 200 do
    local n = one(capacity)
    if capacity then n.require("computer").totalMemory = function() return 512 * 1024 end end
    local ser = n.require("kernel.serialize")
    local old = {}
    for i = 1, 10 do old[i] = { id = "old" .. i, subject = "old " .. i, body = ("x"):rep(4000), read = true } end
    n.disk.put(BOX, ser.encode(old))
    local was = n.disk.files[BOX]
    local reads, open = 0, n.fs.open
    n.fs.open = function(p, mode)
      local h, err = open(p, mode)
      if not h or mode ~= "r" then return h, err end
      return { close = function() return h:close() end, read = function(_, c)
        reads = reads + 1
        if reads == k or (reads > k and not once) then error(why, 0) end
        return h:read(c)
      end }
    end
    local took = n.mail._onMeshMail(letter(11, 100))
    n.fs.open = open
    if reads < k then break end
    ran = k
    local subj, seen = subjects(inbox(n)), {}
    for _, s in ipairs(subj) do if seen[s] then broken = broken or k end; seen[s] = true end
    if took then
      delivered = delivered + 1
      if subj[#subj] ~= "mail 11" or subj[#subj - 1] ~= "old 10" or #subj < (capacity and 5 or 11) then broken = broken or k end
    elseif n.disk.files[BOX] ~= was then broken = broken or k end
  end
  return ran, broken, delivered
end
do
  local OOM = "not enough memory for buffer allocation"
  local ran, broken, delivered = failing(nil, OOM, true)
  test("no memory, once: the mail is kept at the second try", ran > 30 and delivered == ran, delivered .. " of " .. ran)
  test("...and every mail is there once", broken == nil, broken and "read " .. broken)
  local copied = ran
  ran, broken, delivered = failing(nil, "the disk was taken out")
  test("a disk that is gone: the box is as it was", ran > 30 and broken == nil and delivered == 0,
    broken and "read " .. broken or delivered)
  -- 45 KB: the old box is about 41, so there is no room for a copy
  ran, broken, delivered = failing(45000, "the disk was taken out")
  test("...on a full disk too", ran > copied and broken == nil and delivered == 0, broken and "read " .. broken or ran)
  ran, broken, delivered = failing(45000, OOM, true)
  test("no memory, once, on a full disk", ran > copied and broken == nil and delivered == ran,
    broken and "read " .. broken or delivered .. " of " .. ran)
end

-- Nothing is changed when it cannot be, and the screen goes on showing what is
-- there: a delete with no memory for it left "(inbox empty)" over 70 mails.
print("\n-- a change that fails --")
do
  local n = one()
  for i = 1, 3 do n.mail._onMeshMail(letter(i, 3000)) end
  local box, was, open = n.mail.inboxBox("bob"), n.disk.files[BOX], n.fs.open
  box:list()
  for _, why in ipairs({ "not enough memory for buffer allocation", "the disk was taken out" }) do
    n.fs.open = function() error(why, 0) end
    local okD, dwhy = box:delete(2)
    test("a delete says why (" .. why .. ")", okD == false and tostring(dwhy):find(why, 1, true) ~= nil, dwhy)
    local okR, rwhy = box:markRead(2)
    test("...as marking it read does", okR == false and tostring(rwhy):find(why, 1, true) ~= nil, rwhy)
    test("...the list stands", table.concat(subjects(box:list()), ",") == "mail 1,mail 2,mail 3", #box:list())
    test("...with none marked", box:unread() == 3, box:unread())
    test("...and a mail that cannot be read says so", box:get(2).body:find(why, 1, true) ~= nil, box:get(2).body)
    n.fs.open = open
    test("...the file is as it was", n.disk.files[BOX] == was)
  end
  test("afterwards it can be deleted", box:delete(2) == true)
  test("...and that one only", table.concat(subjects(box:list()), ",") == "mail 1,mail 3", #box:list())
  local gone = box:get(1)
  assert(n.mail.inboxBox("bob"):delete(1))
  test("a mail somebody else deleted says so", gone.body:find("no longer", 1, true) ~= nil, gone.body)
end

-- The same, as somebody at each of the three screens sees it.
do
  local theme = setmetatable({}, { __index = function(_, k) return k end })
  local n = one()
  for i = 1, 3 do n.mail._onMeshMail(letter(i, 3000)) end
  n.loaded["shell.panels.helpers"] = { needsTabs = function() end }
  local said, C = {}, {}
  local S = { who = "bob", W = 80, H = 25, T = theme }
  n.require("shell.panels.commands.extras")(C, S, {})
  local function mail(...)
    said = {}
    C.mail({ ... }, function(line) said[#said + 1] = tostring(line) end)
    return table.concat(said, "\n")
  end
  local open = n.fs.open
  local function broken() n.fs.open = function() error("the disk was taken out", 0) end end
  local function mended() n.fs.open = open end

  test("`mail delete` of a number that is not there", mail("delete", "9"):find("No message #9", 1, true) ~= nil)
  broken()
  local out = mail("delete", "2")
  test("...of one that cannot be deleted says why", out:find("the disk was taken out", 1, true) ~= nil
    and not out:find("No message", 1, true), out)
  out = mail("read", "2")
  test("...and so does `mail read`", out:find("the disk was taken out", 1, true) ~= nil
    and not out:find("No message", 1, true), out)
  mended()

  n.loaded["shell.panels.ui"] = { drawRail = function() end, drawRampBar = function() end }
  n.loaded["shell.panels.tabs"] = { find = function() end, create = function(St, _, _, data)
    St.tabs[#St.tabs + 1] = data; St.activeTab = #St.tabs; return data end }
  local screen = {}
  local D = { fill = function() end, clear = function() screen = {} end,
    set = function(_, _, text) screen[#screen + 1] = tostring(text) end,
    getSize = function() return 80, 25 end, getTheme = function() return theme end }
  S.D, S.tabs, S.activeTab = D, {}, 0
  local app = n.require("mailapp")
  local tab = app.open(S)
  app.draw(S, tab)
  broken()
  app.handleKey(S, tab, 100, nil)                      -- d
  screen = {}; app.draw(S, tab)
  local seen = table.concat(screen, "\n")
  test("the tab says why", seen:find("Not deleted", 1, true) and seen:find("the disk was taken out", 1, true), seen)
  test("...above the list", seen:find("mail 1", 1, true) and not seen:find("inbox empty", 1, true), seen)
  mended()
  app.handleKey(S, tab, nil, 208)                      -- down
  screen = {}; app.draw(S, tab)
  test("...until the next key", not table.concat(screen, "\n"):find("Not deleted", 1, true))

  local seenAt, keys = {}, { { 100 }, { nil, 208 }, { 17, 16 } }     -- d, down, ^Q
  n.require("mailui").run({ display = D, me = "bob", event = { pull = function()
    seenAt[#seenAt + 1] = table.concat(screen, "\n")
    screen = {}
    if #seenAt == 1 then broken() else mended() end
    local k = table.remove(keys, 1)
    return "key_down", "kb", k[1], k[2]
  end } })
  test("the full screen says why", seenAt[2]:find("Not deleted", 1, true) and seenAt[2]:find("mail 1", 1, true), seenAt[2])
  test("...until the next key", not seenAt[3]:find("Not deleted", 1, true), seenAt[3])
end

-- A damaged box is read again every time a screen looks.
print("\n-- no file is left open --")
do
  local n = one()
  local opened, open = 0, n.fs.open
  n.fs.open = function(...)
    local h, err = open(...)
    if not h then return h, err end
    opened = opened + 1
    local close, closed = h.close, false
    return setmetatable({ close = function(...)
      if not closed then closed = true; opened = opened - 1 end
      return close(...)
    end }, { __index = h })
  end
  for i = 1, 5 do n.mail._onMeshMail(letter(i, 3000)) end
  local box = n.mail.inboxBox("bob")
  local _ = box:get(1).body, box:markRead(2), box:delete(3)
  test("after reading and changing it", opened == 0, opened)
  n.disk.put(BOX, "return {[1]={id=\"a\"}}}" .. (" "):rep(9000))
  test("a damaged one", inbox(n) == nil and opened == 0, opened)
end

print("\n-- a box written in another order --")
do
  local n = one()
  n.disk.put(BOX, 'return {[3]={["id"]="c",["subject"]="three"},\n  [1] = {id="a",subject="one"},[2]={["id"]="b",["subject"]="two"}}')
  test("a mail joins it", n.mail._onMeshMail(letter(4, 10)) == true)
  local subj = table.concat(subjects(inbox(n)), ",")
  test("...at the end, the rest in order", subj == "one,two,three,mail 4", subj)
end

-- OC stops code that runs five seconds without a pause, by an error in
-- whatever it was doing. Reading a box on a busy server is a likely place.
print("\n-- a machine that ran out of time --")
do
  local n = one()
  for i = 1, 3 do n.mail._onMeshMail(letter(i, 100)) end
  local ser = n.require("kernel.serialize")
  local real = ser.decode
  ser.decode = function(...)
    if select("#", ...) > 0 and tostring((...)):find("mail 2", 1, true) then return nil, "too long without yielding" end
    return real(...)
  end
  local list, err = inbox(n)
  test("the box is not called damaged", list == nil and not tostring(err):find("damaged", 1, true), err)
  test("a new mail waits", n.mail._onMeshMail(letter(4, 100)) == false)
  ser.decode = real
  test("...and the box is as it was", #(inbox(n) or {}) == 3, #(inbox(n) or {}))
end

print("\n-- half a file --")
do
  local n = one()
  for i = 1, 5 do n.mail._onMeshMail(letter(i, 500)) end
  n.disk.put(BOX, n.disk.files[BOX]:sub(1, 1700))
  local list, err = inbox(n)
  test("a box cut short is not a shorter box", list == nil and type(err) == "string", #(list or {}))
  n.disk.put(BOX, ("no table at all "):rep(2000))
  list, err = inbox(n)
  test("nor is a file that is something else", list == nil and type(err) == "string", #(list or {}))
end

print("\n-- a machine named by its hostname, as the manual says --")
do
  local D = "dddd0000-0000-0000-0000-00000000000d"
  local lan = LAN.new({ paths = { MAIL } })
  local a, b, d = machine(lan, "a", A), machine(lan, "office", B), machine(lan, "workshop", D)
  lan:trust(a, b); lan:trust(a, d)
  assert(b.mail.start()); assert(d.mail.start())
  -- a stranger who says so too
  a.net._recordPeer("eeee0000-0000-0000-0000-00000000000e", { hostname = "office" })
  local function send(to)
    local id, why = lan:call(a, function()
      return a.mail.send({ to = to, user = "bob", fromUser = "alice", subject = "to " .. to, body = "x" })
    end)
    lan:run(3)
    return id, why
  end
  local id, why = send("office")
  test("it arrives there", id ~= nil and subjects(inbox(b))[1] == "to office", why)
  test("...and nowhere else", #(inbox(d) or {}) == 0)
  assert(d.net.setHostname("office"))
  lan:call(d, function() return d.net.hello(A) end)
  lan:run(1)
  id, why = send("office")
  test("a name two trusted machines share is refused", id == nil, id)
  test("...and it says so", tostring(why):find("more than one", 1, true) ~= nil, why)
  id = send("bbbb0000")
  test("the start of an address works", id ~= nil and #(inbox(b) or {}) == 2, #(inbox(b) or {}))
end

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
