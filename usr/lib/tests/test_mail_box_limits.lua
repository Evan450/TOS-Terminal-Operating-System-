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
  local n = lan:node(name, addr, { disk = disk, loaded = { ["kernel.users"] = kernelUser } })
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
  test("the box never empties itself", worst > 30, "down to " .. worst)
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
  for i = 1, 203 do n.mail._onMeshMail(letter(i, 600)) end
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
  test("...and joins what was there", #subj > 30 and subj[#subj] == "mail 101", #subj)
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

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1)
else print("All tests passed."); return true end
