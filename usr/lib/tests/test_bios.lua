-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: bios.lua (the 4 KiB EEPROM)                 ║
-- ║                                                                ║
-- ║  1. Compiles (text mode) and fits the EEPROM after the release ║
-- ║     strip (build/strip.lua --minify) — the byte budget.        ║
-- ║  2. Boots END-TO-END from a fake TBFS raw drive: superblock    ║
-- ║     parse, contiguous boot-region read, blob load + run, the   ║
-- ║     _TBFS_BOOT_DRIVE handoff, and the /init.lua chain.         ║
-- ║  3. Boots the managed-FS path (stored address, POST, fn(fs)).  ║
-- ║  4. Fallback approval (#SEC H1): Shift+Enter one-time boot vs  ║
-- ║     Y EEPROM commit vs timeout halt.                           ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_bios.lua   (from the TOS-Dev root)

local passed, failed = 0, 0
local function test(name, cond)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else failed = failed + 1; print("  FAIL: " .. name) end
end
local function eq(name, expected, actual)
  test(name .. "  (got " .. tostring(actual) .. ")", expected == actual)
end

-- Resolve repo-relative paths whether run from TOS-Dev or usr/lib/tests.
local function readAll(path)
  local h = io.open(path, "rb")
  if not h then return nil end
  local s = h:read("*a"); h:close(); return s
end
local function findUp(rel)
  for _, prefix in ipairs({ "", "../", "../../", "../../../" }) do
    local s = readAll(prefix .. rel)
    if s then return s, prefix .. rel end
  end
  return nil
end

print("=== bios.lua (EEPROM) Tests ===")
print()

local biosSrc = findUp("bios.lua")
test("bios.lua readable", biosSrc ~= nil)
if not biosSrc then print(); print("*** TESTS FAILED ***"); os.exit(1) end

-- ── 1. Compile + byte budget ───────────────────────────────────────
test("bios.lua compiles (text mode)", (load(biosSrc, "=bios.lua", "t")) ~= nil)

local stripSrc, stripPath = findUp("build/strip.lua")
test("build/strip.lua readable", stripSrc ~= nil)
if stripSrc then
  -- load() doesn't skip shebang lines (loadfile does) — drop it manually.
  stripSrc = stripSrc:gsub("^#[^\n]*", "")
  local stripM = assert(load(stripSrc, "=strip.lua", "t"))()
  local stripped = stripM.strip(biosSrc, { minify = true })
  test("stripped BIOS still compiles", (load(stripped, "=bios.min", "t")) ~= nil)
  test("stripped BIOS fits 4096-byte EEPROM (" .. #stripped .. " bytes)",
    #stripped <= 4096)
  -- Leave a little headroom for future one-line fixes.
  test("stripped BIOS leaves >= 128 bytes headroom (" .. (4096 - #stripped) .. " free)",
    #stripped <= 4096 - 128)
end

-- ── 1b. Lua architecture probe (5.3 AND 5.4 boot; 5.2 halts) ──────
-- The probe must stay a PARSER-FEATURE probe — load("return 1<<1") —
-- not a _VERSION/getArchitecture() compare: the 5.4 architecture parses
-- 5.3 syntax and must keep booting. Pin the probe source in BOTH boot
-- files, and prove the probe expression itself accepts this (5.3+)
-- interpreter while a 5.2-style parser failure would take the halt
-- branch.
do
  test("BIOS uses the parser-feature probe (5.4-compatible)",
    biosSrc:find('load("return 1<<1")', 1, true) ~= nil)
  -- _VERSION may be SHOWN (the POST line names the interpreter); what must
  -- never come back is a decision made on it.
  test("BIOS does not version-compare the architecture",
    not biosSrc:find("_VERSION%s*[~=<>:]") and not biosSrc:find("[~=<>]=?%s*_VERSION")
    and biosSrc:find("getArchitecture", 1, true) == nil)
  local initSrc = findUp("init.lua")
  test("init.lua readable", initSrc ~= nil)
  if initSrc then
    test("init.lua uses the same parser-feature probe",
      initSrc:find('load("return 1<<1")', 1, true) ~= nil)
    test("init.lua does not version-compare the architecture",
      initSrc:find("getArchitecture", 1, true) == nil)
  end
  test("probe passes on a 5.3+ interpreter (this one)",
    load("return 1<<1") ~= nil)

  -- The two files OpenOS runs before TOS exists. On a Lua 5.2 CPU the
  -- bootstrap died with "unexpected symbol near '>'" and a traceback, and
  -- the installer installed anyway (audit 2026-11-15 B4). Both now probe
  -- the same way and stop before anything changes.
  local installSrc, bootSrc = findUp("install.lua"), findUp("bootstrap.lua")
  test("install.lua and bootstrap.lua readable", installSrc ~= nil and bootSrc ~= nil)
  if installSrc and bootSrc then
    test("install.lua uses the same parser-feature probe",
      installSrc:find('load("return 1<<1")', 1, true) ~= nil)
    test("...and refuses before the install disk is even looked for",
      (installSrc:find("if hw.lua53 == false then", 1, true) or 1e9)
        < (installSrc:find("local srcDisk = ", 1, true) or 0))
    test("bootstrap.lua uses the same parser-feature probe",
      bootSrc:find('load("return 1<<1")', 1, true) ~= nil)
    test("...and stops before it looks for an internet card",
      (bootSrc:find('if not load("return 1<<1") then', 1, true) or 1e9)
        < (bootSrc:find("local card = internetCard()", 1, true) or 0))
  end

  -- What a 5.2 parser cannot read: 5.3's bitwise and integer-division
  -- operators. No Lua 5.2 here or in CI, so scan the code outside strings
  -- and comments of every file that must get as far as its probe on 5.2.
  -- (A probe after a parse error never runs: that is the whole of B4.)
  local function codeOnly(src)
    local out, i, n = {}, 1, #src
    while i <= n do
      local c = src:sub(i, i)
      local lvl = src:match("^%[(=*)%[", i)
      if src:sub(i, i + 1) == "--" then
        local cl = src:match("^%-%-%[(=*)%[", i)
        if cl then
          local _, e = src:find("]" .. cl .. "]", i, true); i = (e or n) + 1
        else
          local e = src:find("\n", i, true); i = (e or n) + 1; out[#out + 1] = "\n"
        end
      elseif lvl then
        local _, e = src:find("]" .. lvl .. "]", i, true); i = (e or n) + 1; out[#out + 1] = " S "
      elseif c == '"' or c == "'" then
        local j = i + 1
        while j <= n do
          local d = src:sub(j, j)
          if d == "\\" then j = j + 2 elseif d == c then break else j = j + 1 end
        end
        i = j + 1; out[#out + 1] = " S "
      else
        out[#out + 1] = c; i = i + 1
      end
    end
    return table.concat(out)
  end
  local function ops53(src)
    local code, hits = codeOnly(src), {}
    local ln = 1
    for line in (code .. "\n"):gmatch("([^\n]*)\n") do
      if line:find("<<", 1, true) or line:find(">>", 1, true) or line:find("//", 1, true)
         or line:find("[&|]") or line:find("~[^=]") or line:find("~$") then
        hits[#hits + 1] = ln .. ": " .. line:gsub("^%s+", "")
      end
      ln = ln + 1
    end
    return hits
  end
  test("the scanner sees an operator in code", #ops53("local x = a >> 3") == 1)
  test("...but not in a string, a comment or ~=",
    #ops53('local s = "a >> b" -- x | y\nif a ~= b then end\n--[[ a & b ]]\nlocal t = [==[ x // y ]==]') == 0)
  local mustParse52 = { { "bios.lua", biosSrc }, { "init.lua", findUp("init.lua") },
    { "install.lua", installSrc }, { "bootstrap.lua", bootSrc } }
  for _, rel in ipairs({ "bios.lua", "init.lua", "install.lua", "bootstrap.lua" }) do
    local built = readAll("../TOS-Release/" .. rel)
    if built then mustParse52[#mustParse52 + 1] = { "the release's " .. rel, built } end
  end
  for _, f in ipairs(mustParse52) do
    if f[2] then
      local hits = ops53(f[2])
      test(f[1] .. " has no 5.3-only operator a 5.2 parser would stop at", #hits == 0)
      for k = 1, math.min(3, #hits) do print("      " .. hits[k]) end
    end
  end
end

-- ── Shared stubs ───────────────────────────────────────────────────
-- The real blockfs driver (for formatting the fake drive + the blob).
local blockfs
do
  local src = findUp("TOS-Extras/modules/blockfs/usr/lib/blockfs.lua")
  test("blockfs.lua readable (TOS-Extras)", src ~= nil)
  if not src then print(); print("*** TESTS FAILED ***"); os.exit(1) end
  blockfs = assert(load(src, "=blockfs.lua", "t"))()
  blockfs._SRC = src
end

local function fakeDrive(sectorSize, sectors)
  local store = {}
  return {
    address = "drive-1111-2222",
    getSectorSize = function() return sectorSize end,
    getCapacity   = function() return sectorSize * sectors end,
    getPlatterCount = function() return 1 end,
    readSector    = function(n) return store[n] or string.rep("\0", sectorSize) end,
    writeSector   = function(n, d)
      if #d < sectorSize then d = d .. string.rep("\0", sectorSize - #d)
      elseif #d > sectorSize then d = d:sub(1, sectorSize) end
      store[n] = d
    end,
  }
end

-- A minimal managed-FS proxy (enough for the BIOS's managed path).
local function fakeManagedFS(files)
  local handles, nh = {}, 1
  return {
    address = "fsss-3333-4444",
    exists = function(p) return files[p] ~= nil end,
    getLabel = function() return "fakehd" end,
    open = function(p, m)
      if not files[p] then return nil end
      local h = nh; nh = nh + 1
      handles[h] = { data = files[p], pos = 1 }
      return h
    end,
    read = function(h, n)
      local st = handles[h]; if not st then return nil end
      if st.pos > #st.data then return nil end
      local chunk = st.data:sub(st.pos, st.pos + n - 1)
      st.pos = st.pos + n
      return chunk
    end,
    close = function(h) handles[h] = nil end,
  }
end

-- Build the stubbed OC environment and run the BIOS inside it. The stubs
-- are installed as REAL globals (and restored after): the BIOS loads the
-- boot blob with load(..., "t") and no env, so the blob's chunk sees _G —
-- a wrapper env on the BIOS chunk alone would not reach it.
--   opts.eepromData   what getData returns (stored boot address)
--   opts.components   { [addr] = { type = ..., proxy = ... } }
--   opts.signals      queued pullSignal returns, in order:
--                       table  → unpacked as the signal tuple
--                       string → returned as a bare event name
--                       number → clock jump: advance uptime, return nil
--                     Exhausting the queue raises (loud, not a hang).
--   opts.early        what is already queued as the machine starts, read by
--                     POST's pullSignal(0) (a key held through a reboot)
--   opts.tick         seconds each uptime() call takes (0.05: a quick POST
--                     is several calls, all inside half a second)
--   opts.energy       0..1 of the buffer (full)
--   opts.screen       true: a 50x16 one-colour GPU; log.rows is what it shows
--                     and log.row1 every state its first line went through
-- Returns ok, err, log { setData = {...}, shutdowns = n, data = <live field> }
local function fakeGpu(log)
  local W, H, rows, hist = 50, 16, {}, {}
  log.rows, log.row1 = rows, hist
  for y = 1, H do rows[y] = "" end
  return {
    bind = function() return true end,
    maxResolution = function() return W, H end,
    setResolution = function() return true end,
    getDepth = function() return 1 end,
    setBackground = function() end, setForeground = function() end,
    fill = function(_, y, _, h) for i = y, y + h - 1 do rows[i] = "" end end,
    set = function(x, y, s)
      assert(x == 1 and y >= 1 and y <= H, "drawn off the screen")
      assert(#s <= W, "wider than the screen: " .. s)
      rows[y] = s
      if y == 1 then hist[#hist + 1] = s end
    end,
  }
end
local function runBios(opts)
  local log = { setData = {}, shutdowns = 0, beeps = 0, tones = {} }
  local comps = opts.components or {}
  comps["eeee-0000"] = { type = "eeprom", proxy = {} }
  local signals = opts.signals or {}
  local early = opts.early or {}
  if opts.screen then
    comps["gggg-0000"] = { type = "gpu", proxy = fakeGpu(log) }
    comps["ssss-0000"] = { type = "screen", proxy = {} }
  end
  local sigIdx, earlyIdx = 0, 0
  local clock = 0
  -- The data field is STATEFUL: SRM Basic reads it, edits one line and
  -- writes it back, so a stub that always returned the original value would
  -- hide whether the boot address and the manifest anchor actually survive.
  local eepromData = opts.eepromData

  local component = {
    list = function(t)
      local addrs = {}
      for a, c in pairs(comps) do
        if c.type == t then addrs[#addrs + 1] = a end
      end
      table.sort(addrs)
      local i = 0
      return function() i = i + 1; return addrs[i] end
    end,
    type = function(a) return comps[a] and comps[a].type end,
    proxy = function(a)
      if comps[a] then return comps[a].proxy end
      error("no such component")
    end,
    invoke = function(a, m, ...)
      if m == "getData" then return eepromData end
      if m == "setData" then
        eepromData = (...)
        log.setData[#log.setData + 1] = (...)
        log.data = eepromData
        return true
      end
      error("invoke " .. tostring(m))
    end,
  }
  local computer = {
    uptime = function() clock = clock + (opts.tick or 0.05); return clock end,
    totalMemory = function() return 196608 end,
    maxEnergy = function() return 500 end,
    energy = function() return 500 * (opts.energy or 1) end,
    pushSignal = function(...)
      log.pushed = log.pushed or {}
      log.pushed[#log.pushed + 1] = table.pack(...)
      return true
    end,
    -- Record the TONE, not just the count: SRM Basic beeps its fault code
    -- (one long 400 Hz, then <digit> short 900 Hz) so a screenless box is
    -- still diagnosable, and that contract needs pinning.
    beep = function(f) log.beeps = log.beeps + 1; log.tones[#log.tones + 1] = f or 0 end,
    pullSignal = function(t)
      -- A zero wait only takes what is queued already.
      if t == 0 then
        earlyIdx = earlyIdx + 1
        if early[earlyIdx] then return table.unpack(early[earlyIdx]) end
        return nil
      end
      sigIdx = sigIdx + 1
      local s = signals[sigIdx]
      if s == nil then error("TEST: signal queue underflow", 0) end
      if type(s) == "number" then clock = clock + s; return nil end
      if type(s) == "table" then return table.unpack(s) end
      return s
    end,
    shutdown = function()
      log.shutdowns = log.shutdowns + 1
      error("SHUTDOWN-SENTINEL", 0)
    end,
  }

  -- Fresh globals the BIOS (and the boot chain) touches.
  _G._BIOS_CY, _G._BIOS_DEPTH, _G._BIOS_ONETIME = nil, nil, nil
  _G._TBFS_BOOT_DRIVE, _G._TOS_UNMANAGED_ROOT = nil, nil
  _G._TEST_BOOTED = nil

  local savedComponent, savedComputer = _G.component, _G.computer
  _G.component, _G.computer = component, computer
  local fn = assert(load(biosSrc, "=bios.lua", "t"))
  local ok, err = pcall(fn)
  _G.component, _G.computer = savedComponent, savedComputer
  return ok, err, log
end

-- ── 2. TBFS raw-drive boot, end to end ─────────────────────────────
local drive = fakeDrive(512, 2048)          -- 1 MB raw volume
do
  local nowT = 0
  local nowfn = function() nowT = nowT + 1; return nowT end
  local blob = blockfs.bootBlob(blockfs._SRC)
  assert(blockfs.format(drive, { label = "tosboot", now = nowfn,
    bootBytes = #blob + 4096 }))
  local root = assert(blockfs.mount(drive, { now = nowfn }))
  local h = root.open("/init.lua", "w")
  root.write(h, "_G._TEST_BOOTED = 'TBFS-VIA-BIOS'")
  root.close(h)
  root.unmount()
  assert(blockfs.writeBoot(drive, blob))
end

do
  -- Stored boot address points at the raw drive: boots with NO prompt.
  local ok, err, log = runBios({
    eepromData = "drive-1111-2222",
    components = { ["drive-1111-2222"] = { type = "drive", proxy = drive } },
    signals = { "key_down" },   -- for the post-boot K() halt
  })
  test("TBFS boot: BIOS ran to the halt sentinel",
    not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq("TBFS boot: /init.lua actually ran", "TBFS-VIA-BIOS", _G._TEST_BOOTED)
  test("TBFS boot: unmanaged root exposed to init",
    _G._TOS_UNMANAGED_ROOT ~= nil and _G._TOS_UNMANAGED_ROOT.isDirectory
    and _G._TOS_UNMANAGED_ROOT.exists("/init.lua"))
  eq("TBFS boot: root proxy carries the drive address",
    "drive-1111-2222", _G._TOS_UNMANAGED_ROOT and _G._TOS_UNMANAGED_ROOT.address)
  eq("TBFS boot: handoff global cleaned up", nil, _G._TBFS_BOOT_DRIVE)
  eq("TBFS boot: EEPROM data untouched", 0, #log.setData)
  eq("TBFS boot: POST OK beeped once", 1, log.beeps)
  eq("TBFS boot: not flagged one-time", false, _G._BIOS_ONETIME)
end

-- ── 3. Managed-FS boot via stored address ──────────────────────────
do
  local mfs = fakeManagedFS({
    ["/init.lua"] = "_G._TEST_BOOTED = 'MANAGED-' .. tostring((...) ~= nil)",
    ["/tos/kernel/init.lua"] = "-- present",
  })
  local ok, err, log = runBios({
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  test("managed boot: BIOS ran init.lua without error", ok, err)
  eq("managed boot: init ran AND received the boot FS arg",
    "MANAGED-true", _G._TEST_BOOTED)
  eq("managed boot: EEPROM data untouched", 0, #log.setData)
  -- #FIX (round 7) — the POST-OK beep lived ONLY on the TBFS branch, so
  -- the path almost every machine takes shipped silent. A 5150 beeped;
  -- so does this. Pinned on BOTH branches so neither can lose it again.
  eq("managed boot: POST OK beeped once", 1, log.beeps)
end

-- ── 4. Fallback approval (#SEC H1) — raw drive discovered by scan ──
do
  -- Shift+Enter: one-time boot, EEPROM NOT written.
  local ok, err, log = runBios({
    eepromData = "",
    components = { ["drive-1111-2222"] = { type = "drive", proxy = drive } },
    signals = {
      { "key_down", "kb", 0, 42 },    -- Shift down
      { "key_down", "kb", 13, 28 },   -- Enter (Shift held)
      "key_down",                     -- post-boot K() halt
    },
  })
  test("one-time: reached the halt sentinel",
    not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq("one-time: booted the TBFS volume", "TBFS-VIA-BIOS", _G._TEST_BOOTED)
  eq("one-time: _BIOS_ONETIME flagged", true, _G._BIOS_ONETIME)
  eq("one-time: EEPROM NOT rewritten", 0, #log.setData)
end

do
  -- 'Y': commit the EEPROM, then boot.
  local ok, err, log = runBios({
    eepromData = "",
    components = { ["drive-1111-2222"] = { type = "drive", proxy = drive } },
    signals = {
      { "key_down", "kb", 121, 21 },  -- 'y'
      "key_down",                     -- post-boot K() halt
    },
  })
  test("commit: reached the halt sentinel",
    not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq("commit: booted the TBFS volume", "TBFS-VIA-BIOS", _G._TEST_BOOTED)
  eq("commit: EEPROM rewritten once", 1, #log.setData)
  eq("commit: rewritten to the drive address", "drive-1111-2222", log.setData[1])
  eq("commit: not flagged one-time", false, _G._BIOS_ONETIME)
end

do
  -- No approval (30s timeout elapses): halt, no boot, no write.
  local ok, err, log = runBios({
    eepromData = "",
    components = { ["drive-1111-2222"] = { type = "drive", proxy = drive } },
    signals = {
      31,           -- clock jump past the 30s approval deadline
      "key_down",   -- the K() halt keypress
    },
  })
  test("timeout: halted at the sentinel",
    not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq("timeout: nothing booted", nil, _G._TEST_BOOTED)
  eq("timeout: EEPROM NOT rewritten", 0, #log.setData)
end

-- ── 4b. The POST line ──────────────────────────────────────────────
-- One line that fills in: a dot for each thing that is really done, so a
-- stop in the middle shows how far it came, and "POST: OK" when it was over
-- before anyone could have seen the dots.
do
  local function tosDisk()
    return { ["fsss-3333-4444"] = { type = "filesystem", proxy = fakeManagedFS({
      ["/init.lua"] = "-- TOS init.lua\n_G._TEST_BOOTED = 'TOS-OK'",
      ["/tos/kernel/init.lua"] = "-- present",
    }) } }
  end
  local ok, err, log = runBios({ eepromData = "fsss-3333-4444", screen = true,
    components = tosDisk() })
  test("POST line: booted", ok, err)
  local seen = {}
  for _, s in ipairs(log.row1) do seen[#seen + 1] = s:match("^POST%.*") end
  eq("POST line: a dot for each thing done, in order",
    "POST. POST.. POST... POST.... POST..... POST...... POST",
    table.concat(seen, " "))
  eq("POST line: a quick one ends without the dots",
    "POST: OK  " .. _VERSION .. "  192K  Booting fakehd", log.rows[1])
  eq("POST line: the only line on the screen", "", log.rows[2])
  eq("POST line: init.lua starts on the row under it", 2, _G._BIOS_CY)

  ok, err, log = runBios({ eepromData = "fsss-3333-4444", screen = true, tick = 1,
    components = tosDisk() })
  eq("POST line: a slow one keeps its dots",
    "POST......OK  " .. _VERSION .. "  192K  Booting fakehd", log.rows[1])

  -- A label is whatever its owner wrote, of any length.
  local disk = tosDisk()
  disk["fsss-3333-4444"].proxy.getLabel = function() return string.rep("x", 90) end
  ok, err, log = runBios({ eepromData = "fsss-3333-4444", screen = true, components = disk })
  test("POST line: a long label is cut at the edge, not an error", ok and #log.rows[1] == 50, err)

  -- A label that cannot be read is not worth a crash.
  disk = tosDisk()
  disk["fsss-3333-4444"].proxy.getLabel = function() error("no such component") end
  ok, err, log = runBios({ eepromData = "fsss-3333-4444", screen = true, components = disk })
  test("POST line: no label, the start of the address",
    ok and log.rows[1]:find("Booting fsss-333", 1, true) ~= nil, err)

  -- A failure ends the same line, with its name under it.
  ok, err, log = runBios({ eepromData = "fsss-3333-4444", screen = true,
    components = { ["fsss-3333-4444"] = { type = "filesystem",
      proxy = fakeManagedFS({ ["/init.lua"] = "-- TOS init.lua" }) } },
    signals = { "key_down" } })
  eq("fault: the line says where it stopped", "POST.....FAILED", log.rows[1])
  eq("fault: named beneath", "SRM K4: /tos/kernel/init.lua is missing", log.rows[2])
  eq("fault: what to do", "Any key reboots. Then run 'srm'", log.rows[3])
  eq("fault: and the other disk", "d: other disk", log.rows[4])
  ok, err, log = runBios({ eepromData = "", screen = true, components = {}, signals = { "key_down" } })
  eq("no disk: three things were done", "POST...FAILED", log.rows[1])

  -- Low power is said, once, under the line.
  ok, err, log = runBios({ eepromData = "fsss-3333-4444", screen = true, energy = 0.05,
    components = tosDisk() })
  eq("low power: said under the line", "Low power: this machine may stop", log.rows[2])
  eq("low power: init.lua starts under that", 3, _G._BIOS_CY)
  test("low power: it still boots", ok and _G._TEST_BOOTED == "TOS-OK", err)

  -- No screen at all: the same boot, in silence.
  ok, err, log = runBios({ eepromData = "fsss-3333-4444", components = tosDisk() })
  test("no screen: boots", ok and _G._TEST_BOOTED == "TOS-OK", err)
end

-- ── 4c. d picks another disk, without having to fail first ─────────
do
  local function boots(tag)
    return { type = "filesystem", proxy = fakeManagedFS({
      ["/init.lua"] = "_G._TEST_BOOTED = '" .. tag .. "'" }) }
  end
  local function three()
    return { ["aaaa-1111"] = boots("A"), ["bbbb-2222"] = boots("B"), ["cccc-3333"] = boots("C") }
  end
  local d, y = { "key_down", "kb", 100, 32 }, { "key_down", "kb", 121, 21 }
  local u = { "key_up", "kb", 100, 32 }

  local ok, err, log = runBios({ eepromData = "aaaa-1111", components = three(), screen = true,
    early = { { "screen_resized", "s", 50, 16 }, d }, signals = { y } })
  test("d at POST: ran", ok, err)
  eq("d at POST: the next disk is asked about, and boots", "B", _G._TEST_BOOTED)
  eq("d at POST: Y saved it", "bbbb-2222", log.data)

  -- #SEC H1: the key chooses a QUESTION, never a disk.
  ok, err, log = runBios({ eepromData = "aaaa-1111", components = three(), screen = true,
    early = { d }, signals = { { "key_down", "kb", 110, 49 }, "key_down" } })
  test("d at POST: nothing boots without an answer", not ok and _G._TEST_BOOTED == nil)
  eq("d at POST: nothing was saved either", 0, #log.setData)

  ok, err, log = runBios({ eepromData = "aaaa-1111", components = three(), screen = true,
    early = { d }, signals = { u, d, u, y } })
  eq("d at the question: on to the one after it", "C", _G._TEST_BOOTED)
  -- A key held down is pressed again and again, as far as a computer can
  -- tell. Held through the start it must not turn the question down too, and
  -- the next one, and go round and round until it is let go.
  ok, err, log = runBios({ eepromData = "aaaa-1111", components = three(), screen = true,
    early = { d, d, d }, signals = { d, d, d, u, y } })
  eq("d held down: one step, however long", "B", _G._TEST_BOOTED)
  ok, err, log = runBios({ eepromData = "", components = three(), screen = true,
    signals = { d, d, d, u, y } })
  eq("d held down at the question: one step", "B", _G._TEST_BOOTED)
  ok, err, log = runBios({ eepromData = "", components = three(), screen = true,
    signals = { d, u, d, u, d, u, y } })
  eq("d past the last: round to the first again", "A", _G._TEST_BOOTED)
  -- The address is on the question whatever the label claims.
  ok, err, log = runBios({ eepromData = "", components = three(), screen = true,
    signals = { { "key_down", "kb", 110, 49 }, "key_down" } })
  eq("question: address and label", "Boot drive changed: aaaa-111 fakehd", log.rows[2])
  eq("question: the answer takes its second row", "Boot cancelled", log.rows[3])

  ok, err, log = runBios({ eepromData = "aaaa-1111", early = { d }, screen = true,
    components = { ["aaaa-1111"] = boots("ONLY") }, signals = { y } })
  eq("d with one disk: it is offered, not lost to D2", "ONLY", _G._TEST_BOOTED)

  -- Any other key goes back for init.lua's own screen (DEL, S, R).
  local del = { "key_down", "kb", 127, 211 }
  ok, err, log = runBios({ eepromData = "aaaa-1111", components = three(), early = { del } })
  eq("another key at POST: boots the saved disk", "A", _G._TEST_BOOTED)
  test("another key at POST: handed on, whole", log.pushed and #log.pushed == 1
    and log.pushed[1][1] == "key_down" and log.pushed[1][4] == 211)
end

-- ── 4d. What the BIOS leaves behind ────────────────────────────────
-- The BIOS's own frame used to stay under everything for as long as the
-- machine ran, and with it the source of /init.lua as one string: 23 KB of
-- a small machine's memory. A tail call gives the frame up.
do
  _G._TEST_LEVELS = nil
  local ok, err = runBios({ eepromData = "fsss-3333-4444", components = {
    ["fsss-3333-4444"] = { type = "filesystem", proxy = fakeManagedFS({
      ["/init.lua"] = [[
        local n = 0
        for l = 1, 20 do
          local i = debug.getinfo(l, "S")
          if i and i.source == "=bios.lua" then n = n + 1 end
        end
        _G._TEST_LEVELS = n]] }) } } })
  test("handoff: init.lua ran", ok, err)
  eq("handoff: no BIOS frame is left under it", 0, _G._TEST_LEVELS)
  _G._TEST_LEVELS = nil
end

-- ── 5. SRM Basic — POST faults are named, parked and beeped ────────
-- The EEPROM half of System Repair & Maintenance. Its whole reason to exist
-- is that these faults happen BEFORE anything on disk runs, so the code has
-- to survive in the one place that works on a machine whose disk is the
-- problem. What must hold on every fault path:
--   * the right code is parked, on its own line
--   * the boot address (line 1) and the TOS1 manifest anchor (line 2) are
--     untouched — clobbering line 1 would make the machine prompt "Boot
--     drive changed" on every power-on afterwards
--   * the beep pattern matches the code's digit
--   * the machine halts
local ANCHOR_LINE = "TOS1:" .. string.rep("b", 64)

local function faultCase(name, code, opts)
  opts.signals = opts.signals or { "key_down" }
  local ok, err, log = runBios(opts)
  test(name .. ": halted", not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq(name .. ": parked exactly one code", 1, #log.setData)
  local parked = log.data or ""
  eq(name .. ": code is " .. code, code, parked:match("\nSRM:(%S+)") or parked:match("^SRM:(%S+)"))
  -- Beep pattern: one long 400 Hz marker, then <digit> short 900 Hz.
  local digit = tonumber(code:sub(2, 2))
  eq(name .. ": beeped " .. (digit + 1) .. " time(s)", digit + 1, log.beeps)
  eq(name .. ": first tone is the 400 Hz fault marker", 400, log.tones[1])
  local shorts = 0
  for i = 2, #log.tones do if log.tones[i] == 900 then shorts = shorts + 1 end end
  eq(name .. ": " .. digit .. " short beep(s) = the code digit", digit, shorts)
  return log
end

do
  -- D2 — nothing bootable attached at all.
  local log = faultCase("no boot device", "D2", {
    eepromData = "", components = {},
  })
  eq("no boot device: nothing booted", nil, _G._TEST_BOOTED)
end

do
  -- K4 — a TOS disk that boots but has lost its kernel. The init.lua has
  -- to be recognisably TOS's, because that is now what the check keys on
  -- (see the foreign-disk case below).
  local mfs = fakeManagedFS({
    ["/init.lua"] = "-- TOS init.lua\n_G._TEST_BOOTED = 'NOPE'",
  })
  local log = faultCase("kernel missing", "K4", {
    eepromData = "fsss-3333-4444\n" .. ANCHOR_LINE,
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  eq("kernel missing: init did NOT run", nil, _G._TEST_BOOTED)
  eq("kernel missing: boot address preserved", "fsss-3333-4444", log.data:match("^[^\n]*"))
  eq("kernel missing: manifest anchor preserved",
    string.rep("b", 64), log.data:match("\nTOS1:(%x+)"))
end

-- ── A broken saved disk is not a loop: d boots another one ────────
-- K4, I5 and I6 rebooted onto the same saved disk for good; the way out
-- was to pull the disk from the case. d on the fault screen marks that
-- disk to be passed over once; whatever else boots still needs H1's yes.
do
  local broken = fakeManagedFS({ ["/init.lua"] = "-- TOS init.lua\n_G._TEST_BOOTED = 'BROKEN'" })
  local healthy = fakeManagedFS({
    ["/init.lua"] = "-- TOS init.lua\n_G._TEST_BOOTED = 'OTHER-OK'",
    ["/tos/kernel/init.lua"] = "-- present",
  })
  local both = {
    ["aaaa-1111"] = { type = "filesystem", proxy = broken },   -- sorts first
    ["bbbb-2222"] = { type = "filesystem", proxy = healthy },
  }
  local ok, err, log = runBios({
    eepromData = "aaaa-1111\n" .. ANCHOR_LINE, components = both,
    signals = { { "key_down", "kb", 100, 32 } },   -- d
  })
  test("d on K4: halted (rebooting)", not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq("d on K4: the fault was parked first", "K4", (log.setData[1] or ""):match("\nSRM:(%S+)"))
  eq("d on K4: then the data field marks the disk to pass over", "SKP:aaaa-1111", log.data)
  eq("d on K4: the broken disk's init never ran", nil, _G._TEST_BOOTED)

  ok, err, log = runBios({
    eepromData = "SKP:aaaa-1111", components = both,
    signals = { { "key_down", "kb", 121, 21 } },   -- y at H1's question
  })
  test("next boot: it ran", ok, err)
  eq("next boot: the OTHER disk booted, though the broken one sorts first", "OTHER-OK", _G._TEST_BOOTED)
  eq("next boot: H1's yes saved it as the boot disk (the mark is gone)", "bbbb-2222", log.data)

  ok, err, log = runBios({
    eepromData = "SKP:aaaa-1111",
    components = { ["aaaa-1111"] = { type = "filesystem", proxy = broken } },
    signals = { { "key_down", "kb", 110, 49 }, "key_down" },   -- n at H1, then the halt key
  })
  test("only disk: halted at H1's question", not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  test("only disk: it is offered again, not lost to D2",
    not tostring(log.data or ""):find("SRM:D2", 1, true) and #log.setData == 0)

  ok, err, log = runBios({ eepromData = "", components = {}, signals = { { "key_down", "kb", 100, 32 } } })
  test("d on D2 (no disk to pass over) marks nothing",
    not ok and not tostring(log.data or ""):find("SKP:", 1, true))
end

-- ── Someone else's disk boots. ────────────────────────────────────
--! Operator report, real emulator: with this EEPROM flashed, the machine
--! would not boot OpenOS. The device scan picks a disk by /init.lua --
--! which OpenOS has -- and the next line then demanded
--! /tos/kernel/init.lua and HALTED when it was absent. A BIOS that
--! refuses to boot a bootable disk is not a BIOS, and there is no way
--! out of it from the machine: the fault screen says "run 'srm'", which
--! needs the system that just refused to start.
--!
--! The kernel is owed by the /init.lua that cannot run without it. These
--! pin that it is the FILE that decides, not the presence of a /tos
--! directory -- a half-deleted install leaves one behind, and it must not
--! go on condemning a disk that boots perfectly well.
do
  -- An OpenOS-shaped disk: a real /init.lua, no TOS anything.
  local mfs = fakeManagedFS({
    ["/init.lua"] = "_G._TEST_BOOTED = 'OPENOS'",
  })
  local ok, err, log = runBios({
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  test("foreign disk: the BIOS ran it without error", ok, err)
  eq("foreign disk: it actually booted", "OPENOS", _G._TEST_BOOTED)
  eq("foreign disk: no fault was parked", 0, #log.setData)
end

do
  -- The operator's exact machine: TOS was installed and then deleted,
  -- leaving debris behind, and the disk's /init.lua is somebody else's.
  local mfs = fakeManagedFS({
    ["/init.lua"] = "_G._TEST_BOOTED = 'OPENOS-AFTER-CLEANUP'",
    ["/tos/etc/leftover.cfg"] = "-- a file the delete missed",
    ["/tos/usr/man/ls.txt"]   = "-- and another",
  })
  local ok, err, log = runBios({
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  test("leftovers: the BIOS ran it without error", ok, err)
  eq("leftovers: TOS debris does not block a foreign boot",
    "OPENOS-AFTER-CLEANUP", _G._TEST_BOOTED)
  eq("leftovers: no fault was parked", 0, #log.setData)
end

do
  -- ...and the discrimination is not "any file mentioning TOS": a TOS
  -- disk WITH its kernel boots exactly as before.
  local mfs = fakeManagedFS({
    ["/init.lua"] = "-- TOS init.lua\n_G._TEST_BOOTED = 'TOS-OK'",
    ["/tos/kernel/init.lua"] = "-- present",
  })
  local ok, err, log = runBios({
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  test("healthy TOS: booted", ok, err)
  eq("healthy TOS: init ran", "TOS-OK", _G._TEST_BOOTED)
  eq("healthy TOS: no fault parked", 0, #log.setData)
end

do
  -- I6 — /init.lua is present but won't compile (a truncated write).
  local mfs = fakeManagedFS({
    ["/init.lua"] = "this is not valid lua ((((",
    ["/tos/kernel/init.lua"] = "-- present",
  })
  local log = faultCase("init syntax", "I6", {
    eepromData = "fsss-3333-4444\n" .. ANCHOR_LINE,
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  eq("init syntax: boot address preserved", "fsss-3333-4444", log.data:match("^[^\n]*"))
  eq("init syntax: anchor preserved", string.rep("b", 64), log.data:match("\nTOS1:(%x+)"))
end

do
  -- I5 — /init.lua exists (so it was selected) but cannot be opened.
  local base = fakeManagedFS({
    ["/init.lua"] = "-- unreadable",
    ["/tos/kernel/init.lua"] = "-- present",
  })
  base.open = function() return nil end
  faultCase("init unreadable", "I5", {
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = base } },
  })
  -- The disk goes away half way through, and a file that is there and empty:
  -- the first was a raw machine error, the second "booted" nothing at all.
  base = fakeManagedFS({ ["/init.lua"] = "-- pulled", ["/tos/kernel/init.lua"] = "-- present" })
  base.read = function() error("no such component") end
  faultCase("disk pulled while reading", "I5", {
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = base } },
  })
  faultCase("empty init.lua", "I5", {
    eepromData = "fsss-3333-4444",
    components = { ["fsss-3333-4444"] = { type = "filesystem",
      proxy = fakeManagedFS({ ["/init.lua"] = "" }) } },
  })
end

do
  -- B3 — a TBFS raw drive whose boot region holds something uncompilable.
  local bad = fakeDrive(512, 2048)
  local nowT = 0
  local nowfn = function() nowT = nowT + 1; return nowT end
  assert(blockfs.format(bad, { label = "badboot", now = nowfn, bootBytes = 4096 }))
  assert(blockfs.writeBoot(bad, "((( not lua at all"))
  faultCase("bad boot blob", "B3", {
    eepromData = "drive-1111-2222",
    components = { ["drive-1111-2222"] = { type = "drive", proxy = bad } },
  })
end

do
  -- A previously-parked code must be REPLACED, not appended to, or a box
  -- with a history of faults would accumulate lines until the 256-byte
  -- field overflowed and took the boot address with it.
  local log = faultCase("stale code replaced", "D2", {
    eepromData = "\n" .. ANCHOR_LINE .. "\nSRM:K4",
    components = {},
  })
  local n = 0
  for _ in log.data:gmatch("SRM:") do n = n + 1 end
  eq("stale code replaced: exactly one SRM line", 1, n)
  eq("stale code replaced: anchor still intact",
    string.rep("b", 64), log.data:match("\nTOS1:(%x+)"))
  test("stale code replaced: field stayed inside the 256-byte EEPROM",
    #log.data <= 256)
end

do
  -- A SUCCESSFUL boot must never write the data field. (A machine that
  -- re-flashed its EEPROM on every power-on would be a nasty surprise.)
  local mfs = fakeManagedFS({
    ["/init.lua"] = "_G._TEST_BOOTED = 'CLEAN'",
    ["/tos/kernel/init.lua"] = "-- present",
  })
  local ok, err, log = runBios({
    eepromData = "fsss-3333-4444\n" .. ANCHOR_LINE,
    components = { ["fsss-3333-4444"] = { type = "filesystem", proxy = mfs } },
  })
  test("clean boot: no error", ok, err)
  eq("clean boot: init ran", "CLEAN", _G._TEST_BOOTED)
  eq("clean boot: EEPROM never written", 0, #log.setData)
  eq("clean boot: POST-OK beep only", 1, log.beeps)
end

do
  -- Operator declining a fallback boot is a CHOICE, not a fault: parking a
  -- code for it would make `srm status` cry wolf on the next boot.
  local ok, err, log = runBios({
    eepromData = "",
    components = { ["drive-1111-2222"] = { type = "drive", proxy = drive } },
    signals = {
      { "key_down", "kb", 110, 49 },   -- 'n' — anything but Y/Shift+Enter
      "key_down",                      -- the K() halt keypress
    },
  })
  test("boot cancelled: halted",
    not ok and tostring(err):find("SHUTDOWN%-SENTINEL") ~= nil)
  eq("boot cancelled: no fault code parked", 0, #log.setData)
end

-- Every code the BIOS can park must be explained by the kernel half.
do
  local srmSrc = findUp("tos/kernel/srm.lua")
  test("kernel/srm.lua readable", srmSrc ~= nil)
  if srmSrc then
    -- srm reads its code text from kernel.errors (one table for SRM and
    -- the stop screen); load it by path, the same way srm is loaded here.
    local errSrc = findUp("tos/kernel/errors.lua")
    if errSrc then package.loaded["kernel.errors"] = assert(load(errSrc, "=errors.lua", "t"))() end
    local srm = assert(load(srmSrc, "=srm.lua", "t"))()
    for code in biosSrc:gmatch('F%("(%u%d)"') do
      test("srm explains BIOS code " .. code,
        type(srm.BASIC_CODES[code]) == "string")
    end
    -- ...and nothing is explained that the BIOS can no longer emit.
    for code in pairs(srm.BASIC_CODES) do
      test("BIOS still emits documented code " .. code,
        biosSrc:find('F("' .. code .. '"', 1, true) ~= nil)
    end
  end
end

-- Cleanup the globals the boots left behind.
_G._BIOS_CY, _G._BIOS_DEPTH, _G._BIOS_ONETIME = nil, nil, nil
_G._TBFS_BOOT_DRIVE, _G._TOS_UNMANAGED_ROOT, _G._TEST_BOOTED = nil, nil, nil

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed == 0 then print("*** ALL TESTS PASSED ***")
else print("*** TESTS FAILED ***"); os.exit(1) end
return failed == 0
