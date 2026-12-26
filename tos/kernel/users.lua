-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Security - User & Auth System   ║
-- ║  Multi-user, access tiers, sessions  ║
-- ╚══════════════════════════════════════╝

local computer = require("computer")
local serialize = require("kernel.serialize")

local users = {}

-- ============================================================
-- Access tiers (higher number = more privilege)
-- ============================================================
local TIER = {
  GUEST  = 0,   -- Can only access /public, no write
  USER   = 1,   -- Own home dir + /public read/write + /tmp
  ADMIN  = 2,   -- All of USER + can manage users + system config
  ROOT   = 3,   -- Full system access (single root account)
}

-- ============================================================
-- User database structure (stored in /etc/users.dat)
-- Format: Lua table serialized to string
-- {
--   ["username"] = {
--     tier = TIER.USER,
--     salt = "random_salt",
--     hash = "hashed_password",
--     created = uptime,
--     lastLogin = uptime,
--     locked = false,
--     failedAttempts = 0,
--     home = "/home/username",
--   }
-- }
-- ============================================================

local userDB = {}
local DB_PATH = "/etc/users.dat"
local SESSION_PATH = "/var/run/session"
-- Privilege elevation (sudo-style): a SEPARATE elevation password lets a
-- non-root user temporarily perform higher-tier ACTIONS without holding
-- the root account or its login password. Stored apart from the user DB
-- as { hash, salt, cap } where cap = TIER.ADMIN or TIER.ROOT (root sets
-- the ceiling when configuring). Absent file = elevation DISABLED (opt-in;
-- no default, so no new default-password hole).
local ELEVATE_PATH = "/etc/elevate.dat"

-- Active sessions: { token -> { user, tier, loginTime, lastActivity } }
local sessions = {}
local currentSession = nil

-- Module references (set during init)
local fs = nil
local crypto = nil
local log = nil
local config = nil

-- Security settings (defaults, overridable from config in init())
local MAX_FAILED_ATTEMPTS = 5
local LOCKOUT_AUTO = true  -- Auto-lock after max failures
local SESSION_TIMEOUT = 3600  -- Idle timeout: 1 hour (seconds)

-- #SEC L — single source of truth for password policy. users.create and
-- users.changePassword both call validatePassword(), so the minimum-length
-- rule can't drift between the create path and the change path (and every
-- shell UI that wraps them — passwd, useradd, firstBootSetup — inherits
-- the same rule via the kernel, which is authoritative).
local MIN_PASSWORD_LEN = 6
--! What every password field in TOS takes (shell/login.lua, the shell's
--! prompts, the low-memory first boot). A password longer than the login
--! screen's field, or with a character it skips, locks its owner out: that
--! field stopped at 30 while passwd took 64. (test_password_length.lua)
local MAX_PASSWORD_LEN = 64
local function validatePassword(pw)
  if type(pw) ~= "string" or #pw < MIN_PASSWORD_LEN then
    return false, "Password must be at least " .. MIN_PASSWORD_LEN .. " characters"
  end
  if #pw > MAX_PASSWORD_LEN then
    return false, "Password must be at most " .. MAX_PASSWORD_LEN .. " characters"
  end
  if pw:find("[^\32-\126]") then
    return false, "Password can only use plain letters, digits, spaces and symbols"
  end
  return true
end

--! #SEC (pentest, Sep 2026) — a tier is one of four numbers. create() and
--! setTier() stored whatever they were handed: a 99 made an account that
--! every `tier >= ROOT` test treats as root, and a string raised on the
--! first comparison, halfway through the mutation.
local VALID_TIER = {
  [TIER.GUEST] = true, [TIER.USER] = true, [TIER.ADMIN] = true, [TIER.ROOT] = true,
}

--! #SEC (pentest, Sep 2026) — nobody changes an account that outranks
--! them. setTier already refused to GRANT root to a non-root caller, yet an
--! admin could reset root's password ("admins can change anyone's"), lock
--! root, or demote or delete any other root-tier account -- each of them
--! root with extra steps. The shell gates useradd/userdel/usermod at root;
--! this is the kernel API holding the same line.
local function outranks(targetRec, actorTier)
  return type(targetRec) == "table" and type(targetRec.tier) == "number"
    and type(actorTier) == "number" and targetRec.tier > actorTier
end

--! #SEC M-20 — true when no other account could stand in for `rec`: unlocked,
--! and of its tier or above. Demoting, locking or deleting the last one is
--! refused. It used to count every ADMIN, so `usermod root lock` went through
--! on any machine that had an admin, and an admin can neither unlock root nor
--! make another: nobody could manage accounts, lift `protect` or use the REPL
--! again. (test_last_root.lua)
local function noOtherLike(name, rec)
  for other, u in pairs(userDB) do
    if other ~= name and type(u.tier) == "number"
       and u.tier >= rec.tier and not u.locked then
      return false
    end
  end
  return true
end
local function lastOf(rec)
  return rec.tier >= TIER.ROOT and "the last usable root account"
    or "the last usable administrator"
end

--! #SEC (sudo) — the tier an account-management call is authorised at.
--! A real session carries it (sudo elevation may have raised it: password-
--! verified, capped); kernel and login pseudo-sessions name their actor, so
--! it falls back to that account's stored tier. create() and setTier() were
--! moved to this rule when sudo landed; delete, setLocked and changePassword
--! kept the stored tier, so `sudo userdel` / `sudo passwd bob` were refused
--! by the kernel after the shell's own tier gate had let them through.
local function effectiveTier(sess, actorRec)
  if sess and not sess.isKernel and not sess.isLogin then
    return tonumber(sess.tier) or 0
  end
  return type(actorRec) == "table" and tonumber(actorRec.tier) or 0
end

--! #SEC (pentest, Sep 2026) — the login screen's principal manages no
--! accounts. The carve-outs below that honour a caller-named `actor` for
--! synthetic sessions exist for kernel code and for the first-boot password
--! change, and they let anything running as the login principal name
--! "root" as its actor: create a root account, reset any password, lock
--! anyone. That principal is guest-tier precisely so a compromised login
--! UI holds nothing (#135); it may change its OWN password, with the old
--! one, and that is all.
local function isLoginPrincipal(sess)
  return type(sess) == "table" and sess.isLogin == true
end

-- #SEC H-5 — login backoff. The literal "root" account is exempt from
-- the permanent auto-lock (it is the rescue account), which previously
-- meant an attacker could brute-force root online with unlimited,
-- undelayed attempts. We now impose an exponentially-growing cooldown
-- between attempts once failures accumulate; this applies to EVERY
-- account, including ones that can never be hard-locked. Cooldown uses
-- the persisted wall clock (cf. H-9) so a reboot cannot reset it.
local THROTTLE_AFTER = 3    -- free attempts before backoff engages
local THROTTLE_BASE  = 5    -- seconds (first throttled attempt)
local THROTTLE_CAP   = 300  -- seconds (ceiling)
local function loginCooldown(fails)
  fails = tonumber(fails) or 0
  if fails < THROTTLE_AFTER then return 0 end
  local c = THROTTLE_BASE * (2 ^ (fails - THROTTLE_AFTER))
  if c > THROTTLE_CAP then c = THROTTLE_CAP end
  return c
end

-- #SEC H9 — wall-clock timestamp for PERSISTED audit fields (account
-- `created`, `lastLogin`). computer.uptime() counts seconds since the
-- last boot and resets to ~0 on every reboot, so storing it makes these
-- records meaningless after a power-cycle (a "created at 167" stamp, an
-- account that always looks freshly created/logged-in). os.time() gives
-- a monotonic-across-reboots world clock. NOTE: live session liveness
-- (loginTime / lastActivity, compared against computer.uptime() for the
-- idle-timeout) must KEEP using uptime — mixing the two clocks there
-- would break timeout math, so those call sites are intentionally left.
local function wallClock()
  return (os.time and os.time()) or computer.uptime()
end

--! #SEC — the guessing brakes (login's H-5 backoff and sudo's) run on
--! REAL seconds, never on wallClock(). On OpenComputers os.time() is the
--! IN-GAME clock: a game day is 86,400 of its seconds and lasts 20 real
--! minutes, so 72 of them pass every real second. Measured with it, the
--! first 5 s wait lasted 0.07 s and the 300 s cap about four seconds, and
--! since one wrong guess costs a password KDF, which takes longer than
--! that, neither brake ever refused anyone on a real machine. Seen on a
--! headless OpenComputers machine: a fourth sudo attempt a second after
--! the third was judged instead of told to wait.
--! computer.uptime() is real seconds (server ticks) but starts again at
--! every boot, so a stamp also records WHICH boot it was taken in. From an
--! earlier boot -- or a bare number an older build wrote -- the time
--! before the reboot is unknown, and only this boot's uptime counts: a
--! reboot, which a lone USER may do, can make a wait longer but never
--! shorter. (test_backoff_clock.lua)
local function bootNumber()
  return (_G._TOS and tonumber(_G._TOS.bootCount)) or 0
end
local function failStamp()
  return { boot = bootNumber(), at = computer.uptime() }
end
local function sinceFail(stamp)
  local now = computer.uptime()
  if type(stamp) == "table" and stamp.boot == bootNumber() then
    local at = tonumber(stamp.at)
    if at and at <= now then return now - at end
  end
  return now
end

-- ============================================================
-- Database I/O
-- ============================================================

local function saveDB()
  if not fs then
    if log then log.error("users", "saveDB: fs not initialized") end
    return false, "FS not initialized"
  end
  -- Protect the serializer itself — a broken user DB (e.g. corrupted
  -- in-memory table) would otherwise crash the caller mid-mutation and
  -- leave the system in an inconsistent state.
  local ok, data = pcall(serialize.encode, userDB)
  if not ok then
    if log then log.error("users", "saveDB: serialize failed: " .. tostring(data)) end
    return false, "serialize failed: " .. tostring(data)
  end
  -- Atomic write when available: a power cut mid-save must not truncate
  -- /etc/users.dat (a corrupt user DB locks everyone out).
  local okW, err = (fs.writeFileAtomic or fs.writeFile)(DB_PATH, data)
  if not okW then
    -- Loud error: the DB mutation happened in-memory but won't survive
    -- a reboot. Operators MUST see this so they can intervene (free
    -- disk space, fix mount, etc.) before the next power-cycle wipes
    -- their changes. Swallowing this was the risk flagged in review.
    if log then log.error("users", "saveDB: write failed: " .. tostring(err)) end
    return false, tostring(err or "write failed")
  end
  return true
end

local function loadDB()
  if not fs then return false, "FS not initialized" end
  if not fs.exists(DB_PATH) then
    userDB = {}
    return true
  end
  local data, err = fs.readFile(DB_PATH)
  if not data then return false, err end
  local db, derr = serialize.decode(data)
  if not db then return false, derr end
  userDB = db
  return true
end

-- ============================================================
-- Privilege elevation (sudo / doas equivalent)
-- ============================================================
-- Threat model: the elevation password is effectively "temporary keys to
-- higher-tier actions". It is stored hashed+salted like any password,
-- verified in constant time, and every attempt (pass or fail) is logged.
-- It NEVER grants access to the root account itself — only an elevated
-- session bound to the CALLING user's identity, capped at the configured
-- ceiling. Guests can never elevate.

local function loadElevation()
  if not fs or not fs.exists(ELEVATE_PATH) then return nil end
  local data = fs.readFile(ELEVATE_PATH)
  if type(data) ~= "string" or data == "" then return nil end
  local rec = serialize.decode(data)
  if type(rec) ~= "table" or type(rec.hash) ~= "string"
     or type(rec.salt) ~= "string" then return nil end
  -- Clamp the stored ceiling to a known tier; default to ADMIN (the safer
  -- of the two) if it was tampered to something out of range.
  if rec.cap ~= TIER.ADMIN and rec.cap ~= TIER.ROOT then rec.cap = TIER.ADMIN end
  return rec
end

--- Configure (or replace) the elevation password. ROOT only. `cap` is the
--- ceiling elevation grants: TIER.ADMIN or TIER.ROOT.
function users.setElevation(session, password, cap)
  local s = session or (currentSession and sessions[currentSession])
  if not s or (s.tier or 0) < TIER.ROOT then
    return false, "Only root can configure elevation"
  end
  local okPw, pwErr = validatePassword(password)
  if not okPw then return false, pwErr end
  if cap ~= TIER.ADMIN and cap ~= TIER.ROOT then
    return false, "cap must be admin or root"
  end
  local wasConfigured = loadElevation() ~= nil
  local salt = crypto.salt(16)
  local rec = { hash = crypto.hashPassword(password, salt), salt = salt, cap = cap }
  local data = serialize.encode(rec)
  local okW, err = (fs.writeFileAtomic or fs.writeFile)(ELEVATE_PATH, data)
  if not okW then return false, tostring(err or "write failed") end
  if log then log.warn("auth", "Elevation password " ..
    (wasConfigured and "updated" or "configured") .. " (cap tier " .. cap .. ") by "
    .. tostring(s.user)) end
  return true
end

--- Disable elevation entirely (remove the password). ROOT only.
function users.clearElevation(session)
  local s = session or (currentSession and sessions[currentSession])
  if not s or (s.tier or 0) < TIER.ROOT then
    return false, "Only root can disable elevation"
  end
  if fs and fs.exists(ELEVATE_PATH) then pcall(fs.remove, ELEVATE_PATH) end
  if log then log.warn("auth", "Elevation disabled by " .. tostring(s.user)) end
  return true
end

--- Public status (no secret): is elevation configured, and its ceiling.
function users.elevationInfo()
  local rec = loadElevation()
  if not rec then return { configured = false } end
  return { configured = true, cap = rec.cap }
end

--- Elevate `session` using the elevation password. Returns a NEW elevated
--- session table (same user + home, tier raised to min(cap, ROOT)),
--- flagged `elevated`, or (nil, reason). The caller decides whether to use
--- it transiently (one command) or register it as a token (`sudo -s`).
--- Guests are refused outright; a dummy verify still runs so a wrong
--- password and a disabled/guest case are timing-indistinguishable.
function users.elevate(session, password)
  local s = session or (currentSession and sessions[currentSession])
  local rec = loadElevation()
  --! #SEC — the elevation password gets login's backoff (#SEC H-5). It had
  --! none: every wrong guess was answered at once, and a guess costs 256
  --! pure-Lua KDF rounds, not a delay. With cap = root this password IS a
  --! root password, and any USER may try it -- the exact "brute-force root
  --! online with unlimited, undelayed attempts" H-5 closed at the login
  --! screen. Same curve (loginCooldown), counted per ACCOUNT in the user DB
  --! rather than per session, so a second seat or a reboot -- which a lone
  --! USER may do -- does not reset it. The caller is already signed in, so
  --! it is told plainly that it is waiting: there is no one to hide it from.
  --! (test_elevation.lua)
  local acct = s and type(s.user) == "string" and userDB[s.user] or nil
  local cd = acct and loginCooldown(acct.elevFailed) or 0
  if cd > 0 then
    local elapsed = sinceFail(acct.elevFailedAt)
    if elapsed < cd then
      if log then
        log.warn("auth", string.format("Elevation throttled for '%s' (cooldown %ds)",
          tostring(s.user), cd))
      end
      return nil, string.format("Too many failed attempts; try again in %ds",
        math.ceil(cd - math.max(elapsed, 0)))
    end
  end
  -- Constant-time-ish: always run a verify (against a self-contained dummy
  -- when elevation isn't configured) so "wrong password", "not configured",
  -- and "guest" are timing-indistinguishable. Self-contained because the
  -- login module's dummy-hash cache is declared later in this file.
  local DUMMY_SALT = "elevate-timing-dummy"
  local probeSalt = (rec and rec.salt) or DUMMY_SALT
  local probeHash = (rec and rec.hash)
    or (crypto and crypto.hashPassword and crypto.hashPassword("x", DUMMY_SALT))
  local ok = false
  if crypto and crypto.verifyPassword and probeHash then
    ok = crypto.verifyPassword(password or "", probeSalt, probeHash)
  end
  if not s then return nil, "Not logged in" end
  if (s.tier or 0) < TIER.USER then return nil, "Guests cannot elevate" end
  if not rec then return nil, "Elevation is not configured" end
  if not ok then
    if acct then
      acct.elevFailed = (tonumber(acct.elevFailed) or 0) + 1
      acct.elevFailedAt = failStamp()
      saveDB()
    end
    if log then log.warn("auth", "Failed elevation attempt by " .. tostring(s.user)) end
    return nil, "Incorrect elevation password"
  end
  if acct and (acct.elevFailed or acct.elevFailedAt) then
    acct.elevFailed, acct.elevFailedAt = nil, nil
    saveDB()
  end
  -- Never exceed the configured ceiling; never below the user's own tier.
  local newTier = math.max(s.tier or 0, rec.cap)
  local elevated = {
    user         = s.user,
    tier         = newTier,
    realTier     = s.realTier or s.tier,
    home         = s.home,
    displayName  = s.displayName or s.user,
    loginTime    = s.loginTime,
    lastActivity = computer.uptime(),
    elevated     = true,          -- audit: this is an elevated session
    elevatedFrom = s.tier or 0,   -- the tier it was raised from
    elevatedCap  = rec.cap,
  }
  if log then log.warn("auth", "User '" .. tostring(s.user)
    .. "' elevated to tier " .. newTier) end
  return elevated
end

--- Register an elevated session as a real token (for `sudo -s`). Returns
--- the token, or nil. Kept separate so per-command elevation stays
--- token-free (nothing to leak / forget to revoke).
function users.registerSession(sess)
  if type(sess) ~= "table" or not sess.user then return nil end
  local token = crypto.token()
  sessions[token] = sess
  return token
end

-- ============================================================
-- Live sessions follow the account
-- ============================================================
--! #SEC — a session is a SNAPSHOT of the account taken at login: its tier
--! was copied in, and nothing wrote it again. The shell's tier gate
--! (helpers.liveTier) reads the session, and so does securefs, because a
--! seat's shell process holds that same table as its principal. So an
--! admin demoted by root kept every admin power until they chose to log
--! out (for good, with sessionTimeout = 0), and a LOCKED account's open
--! session carried on as if nothing had happened -- while M-7's comment
--! in helpers.lua described the demotion as taking effect at once.
--! (test_session_follows_account.lua)

--- Apply a tier change to every live session of `username`.
local function syncSessionTier(username, newTier)
  for _, s in pairs(sessions) do
    if type(s) == "table" and s.user == username and not s.isGuest then
      s.realTier = newTier
      if s.passwordChangeOnly then
        -- Stays GUEST until the first-boot password change;
        -- promoteAfterFirstBoot reads realTier.
      elseif s.elevated then
        -- sudo raised it to its cap. A guest may not hold elevation at all.
        if newTier < TIER.USER then s.tier = TIER.GUEST
        else s.tier = math.max(newTier, tonumber(s.elevatedCap) or newTier) end
      else
        s.tier = newTier
      end
    end
  end
end

--- End every live session of `username`: tokens stop resolving (the shell
--- drops to GUEST), and the table itself is stripped to GUEST so a process
--- still holding it as its principal keeps nothing.
local function revokeSessionsOf(username)
  local doomed = {}
  for token, s in pairs(sessions) do
    if type(s) == "table" and s.user == username then doomed[#doomed + 1] = token end
  end
  for _, token in ipairs(doomed) do
    local s = sessions[token]
    sessions[token] = nil
    if token == currentSession then currentSession = nil end
    s.tier, s.revoked = TIER.GUEST, true
  end
  return #doomed
end

-- ============================================================
-- Initialization
-- ============================================================

function users.init(modules)
  fs     = modules.fs
  crypto = modules.crypto
  log    = modules.log
  config = modules.config

  -- Read security settings from config (fall back to sensible defaults)
  if config then
    local ma = config.get and config.get("maxAttempts")
    if type(ma) == "number" and ma > 0 then MAX_FAILED_ATTEMPTS = ma end
    local al = config.get and config.get("autoLockout")
    if al ~= nil then LOCKOUT_AUTO = al ~= false end
    local st = config.get and config.get("sessionTimeout")
    if type(st) == "number" and st > 0 then SESSION_TIMEOUT = st
    elseif st == 0 then SESSION_TIMEOUT = math.huge end  -- 0 = never expire
  end

  if crypto then crypto.init() end

  -- Load existing user database
  local ok, err = loadDB()
  if not ok then
    if log then log.error("users", "Could not load user DB: " .. tostring(err)) end
    --! Out of the way of the new one, which is written a few lines down: it
    --! used to be written over the accounts. (test_damaged_state.lua)
    local kept, why = nil, "no way to on this disk"
    if fs and fs.setAside then kept, why = fs.setAside(DB_PATH) end
    if log then
      log.error("users", kept and ("The accounts file is kept as " .. kept
        .. ". If it is good, put it back as " .. DB_PATH .. " and restart")
        or ("The accounts file could not be kept: " .. tostring(why)))
    end
    userDB = {}
  end

  -- Create root account if it doesn't exist (first boot)
  if not userDB["root"] then
    users.createFirstBoot()
  end

  -- Create guest account if guestAccess is enabled and no guest user exists
  if config and config.get and config.get("guestAccess") and not userDB["guest"] then
    users.createGuestAccount()
  end

  -- Ensure /public exists
  if not fs.exists("/public") then
    fs.makeDirectory("/public")
  end
  if not fs.exists("/home") then
    fs.makeDirectory("/home")
  end

  if log then
    local count = 0
    for _ in pairs(userDB) do count = count + 1 end
    log.info("users", "User system initialized (" .. count .. " accounts)")
    log.info("users", "Crypto: " .. (crypto.hasHardware() and "Hardware (data card)" or "Software"))
  end

  return true
end

--- First-boot setup: create root with default password
function users.createFirstBoot()
  local salt = crypto.salt(16)
  local hash = crypto.hashPassword("root", salt)  -- Default password

  userDB["root"] = {
    tier           = TIER.ROOT,
    salt           = salt,
    hash           = hash,
    created        = wallClock(),
    lastLogin      = 0,
    locked         = false,
    failedAttempts = 0,
    home           = "/root",
    displayName    = "System Administrator",
    firstBoot      = true,  -- Flag to force password change
  }

  -- Create root home
  if fs and not fs.exists("/root") then
    fs.makeDirectory("/root")
  end

  saveDB()

  if log then
    log.warn("users", "First boot: root account created with default password")
    log.warn("users", "CHANGE THE ROOT PASSWORD IMMEDIATELY!")
  end
end

-- ============================================================
-- Guest account support
-- ============================================================

--- Create the built-in guest account (no password, GUEST tier)
function users.createGuestAccount()
  userDB["guest"] = {
    tier           = TIER.GUEST,
    salt           = "",
    hash           = "",
    created        = wallClock(),
    lastLogin      = 0,
    locked         = false,
    failedAttempts = 0,
    home           = "/public",
    displayName    = "Guest",
    isGuest        = true,
  }
  saveDB()
  if log then log.info("users", "Guest account created") end
end

--- Check if guest access is currently enabled
function users.guestEnabled()
  return config and config.get and config.get("guestAccess") == true
end

--- Log in as guest (no password required, must be enabled in config)
-- @return session_token or nil, error_message
function users.guestLogin()
  if not users.guestEnabled() then
    return nil, "Guest access is disabled"
  end

  -- Create guest account on demand if it doesn't exist yet
  if not userDB["guest"] then
    users.createGuestAccount()
  end

  local user = userDB["guest"]
  if user.locked then
    return nil, "Guest account is locked"
  end

  user.lastLogin = wallClock()
  saveDB()

  local token = crypto.token()
  sessions[token] = {
    user         = "guest",
    tier         = TIER.GUEST,
    home         = user.home,
    displayName  = "Guest",
    loginTime    = computer.uptime(),
    lastActivity = computer.uptime(),
    firstBoot    = false,
    isGuest      = true,
  }

  currentSession = token

  if log then log.info("auth", "Guest login") end
  return token
end

-- ============================================================
-- User management
-- ============================================================

--- Whether `username` may be given to a new account; false and why not.
function users.nameFree(username)
  if type(username) ~= "string" or #username < 2 or #username > 20 then
    return false, "Username must be 2-20 characters"
  end
  if username:match("[^%w_%-]") then
    return false, "Username can only contain letters, numbers, _ and -"
  end
  --! #SEC (pentest, Sep 2026) — nor another case of an existing name.
  --! On a Windows or macOS host the disk folds case, so "Alice" and
  --! "alice" would share /home/alice and /var/mail/alice, each the
  --! other's owner by every rule in checkAccess.
  local folded = username:lower()
  for existing in pairs(userDB) do
    if type(existing) == "string" and existing:lower() == folded then
      return false, "Username already exists"
    end
  end
  return true
end

--- Create a new user account
-- @param creator string: Username of who's creating (must be admin/root)
-- @param username string: New username
-- @param password string: Initial password
-- @param tier number: Access tier (TIER.USER by default)
-- @return boolean, string: Success, error message
function users.create(creator, username, password, tier)
  -- #SEC C8: prefer the live session over a caller-supplied actor name.
  -- A caller could previously pass any admin's name and impersonate them.
  -- We still accept `creator` for compatibility with kernel boot code, but
  -- it MUST match (or be subordinate to) the session's user. Boot code
  -- runs under the synthetic _kernel_ root session and so always passes.
  local sess = users.currentSession()
  if isLoginPrincipal(sess) then return false, "Insufficient privileges" end
  if sess and not sess.isKernel and not sess.isLogin then
    -- A real session: ignore `creator` and use the session's principal.
    creator = sess.user
    if sess.tier < TIER.ADMIN then
      return false, "Insufficient privileges"
    end
  end
  if not creator then
    return false, "Creator username is required"
  end
  local creatorUser = userDB[creator]
  if not creatorUser then return false, "Creator not found" end
  -- #SEC (sudo) — authorize on the caller's EFFECTIVE tier: a real
  -- session's tier (which sudo elevation may have legitimately raised —
  -- password-verified + capped), falling back to the stored account tier
  -- only for kernel/boot callers with no bound session. The old stored-tier
  -- re-check refused a valid elevated admin; the session already binds the
  -- actor (line above), so re-deriving privilege from the account is both
  -- redundant for identity and wrong for elevation.
  local effTier = (sess and not sess.isKernel and not sess.isLogin)
    and (sess.tier or 0) or creatorUser.tier
  if effTier < TIER.ADMIN then return false, "Insufficient privileges" end

  local okName, nameErr = users.nameFree(username)
  if not okName then return false, nameErr end

  -- Validate password (#SEC L — centralized policy)
  local okPw, pwErr = validatePassword(password)
  if not okPw then return false, pwErr end

  tier = tier or TIER.USER
  if not VALID_TIER[tier] then return false, "Invalid tier" end

  -- Can't create root-level users
  if tier >= TIER.ROOT and (not creator or creator ~= "root") then
    return false, "Only root can create root-level accounts"
  end

  local salt = crypto.salt(16)
  local hash = crypto.hashPassword(password, salt)

  local homePath = "/home/" .. username
  userDB[username] = {
    tier           = tier,
    salt           = salt,
    hash           = hash,
    created        = wallClock(),
    lastLogin      = 0,
    locked         = false,
    failedAttempts = 0,
    home           = homePath,
    displayName    = username,
  }

  -- Create home directory
  if not fs.exists(homePath) then
    fs.makeDirectory(homePath)
  end

  local okS, sErr = saveDB()
  if not okS then
    -- Roll back the in-memory change so our view matches disk.
    userDB[username] = nil
    return false, "Persist failed: " .. tostring(sErr)
  end

  if log then
    log.info("users", string.format("User '%s' created (tier %d) by %s",
      username, tier, creator or "system"))
  end

  return true
end

--- Delete a user account
function users.delete(actor, username)
  -- #SEC C8: session takes precedence over caller-supplied `actor`.
  local sess = users.currentSession()
  if isLoginPrincipal(sess) then return false, "Insufficient privileges" end
  if sess and not sess.isKernel and not sess.isLogin then
    actor = sess.user
    if sess.tier < TIER.ADMIN then
      return false, "Insufficient privileges"
    end
  end
  local actorUser = userDB[actor]
  local effTier = effectiveTier(sess, actorUser)
  if not actorUser or effTier < TIER.ADMIN then
    return false, "Insufficient privileges"
  end
  if username == "root" then
    return false, "Cannot delete root account"
  end
  if not userDB[username] then
    return false, "User not found"
  end
  if outranks(userDB[username], effTier) then
    return false, "Cannot delete an account that outranks you"
  end
  -- The same rule as setLocked: with `root` locked, this one is all there is.
  if type(userDB[username].tier) == "number" and userDB[username].tier >= TIER.ADMIN
     and not userDB[username].locked and noOtherLike(username, userDB[username]) then
    return false, "Refusing to delete " .. lastOf(userDB[username])
  end

  -- Invalidate sessions BEFORE saving the DB: even if saveDB fails,
  -- the deleted user can no longer use their active session tokens.
  revokeSessionsOf(username)

  -- Don't delete home directory (safety) - admin can do that manually
  local deletedRecord = userDB[username]
  userDB[username] = nil
  local okS, sErr = saveDB()
  if not okS then
    -- Restore the user record so memory and disk stay consistent.
    -- Sessions were already invalidated above; they stay revoked — that's
    -- fine, the user just has to log in again.
    userDB[username] = deletedRecord
    return false, "Persist failed: " .. tostring(sErr)
  end

  if log then
    log.info("users", string.format("User '%s' deleted by %s", username, actor))
  end
  return true
end

--! #SEC (AUDIT 5) — the keychain's master IS the login password, and
--! keychain.lua said changePassword re-keyed it while nothing called
--! keychain.rekey at all: the vault stayed locked to the old password, the
--! next `keychain unlock` failed its MAC, and every stored passphrase was
--! gone with no warning at passwd time.
--!   * Only when ~/.keychain.vault exists -- checked on the raw fs first,
--!     so a user who never touched the keychain loads nothing and gets no
--!     empty vault (and a card-less box cannot fail their passwd over it).
--!   * A SELF change re-keys, as that user (their own home, their ACL).
--!   * A RESET by an admin cannot: the old password is not known.
--!   * Neither case fails the password change, which has already been
--!     saved. The vault is untouched on failure, so it still opens with the
--!     OLD password, and the returned note says exactly that.
--! Returns nil when there is nothing to say, else a note for the operator.
--! (test_keychain_rekey.lua)
local function rekeyKeychain(username, home, isSelf, oldPassword, newPassword)
  if type(home) ~= "string" or home == "" or home == "/" then return nil end
  if not (fs and fs.exists and fs.exists(home .. "/.keychain.vault")) then return nil end
  if not isSelf then
    return "'" .. tostring(username) .. "' has a keychain; a reset cannot re-key it, "
      .. "so it still opens with their OLD password."
  end
  local km = _G._TOS and _G._TOS.keychain
  local ok, err = false, "keychain module unavailable"
  if km and km.rekey then
    local okP, r1, r2 = pcall(km.rekey, oldPassword, newPassword, users.sessionFor(username))
    if okP then ok, err = r1, r2 else err = r1 end
  end
  if ok then return nil end
  if log then log.warn("users", "Keychain re-key failed for '" .. tostring(username) .. "': " .. tostring(err)) end
  return "Your keychain could not be re-keyed (" .. tostring(err)
    .. "); it still opens with your OLD password."
end

--- Change a user's password
--- @return true[, note] on success; `note` explains a keychain that could
---         not follow the new password. (false, err) on failure.
function users.changePassword(actor, username, oldPassword, newPassword)
  local user = userDB[username]
  if not user then return false, "User not found" end

  -- #SEC C8: bind to the live session. The previous implementation
  -- accepted any `actor` string and skipped the old-password check
  -- when actor ~= username — a sandboxed caller could pass actor =
  -- "admin1" and change root's password with no credentials.
  --
  -- Carve-out for synthetic principals (isKernel / isLogin): these
  -- are pseudo-sessions used by kernel boot code and the login UI's
  -- first-boot password flow. In those contexts the caller-supplied
  -- `actor` is the right thing to use — and for self-change the old
  -- password still has to verify below, so this isn't a privilege
  -- escalation path. (First-boot calls changePassword("root",
  -- "root", "root", new) — actor == username, old password verified
  -- against the stored hash.)
  local sess = users.currentSession()
  if sess and not sess.isKernel and not sess.isLogin then
    actor = sess.user
  end
  -- The login principal changes only its own password, with the old one.
  if isLoginPrincipal(sess) and actor ~= username then
    return false, "Insufficient privileges"
  end

  -- Users can change their own password; admins can change the password
  -- of any account that does not outrank them.
  local actorUser = userDB[actor]
  if actor ~= username then
    local effTier = effectiveTier(sess, actorUser)
    if not actorUser or effTier < TIER.ADMIN then
      return false, "Insufficient privileges"
    end
    if outranks(user, effTier) then
      return false, "Cannot change the password of an account that outranks you"
    end
  else
    -- Verify old password for self-change
    local ok = crypto.verifyPassword(oldPassword, user.salt, user.hash)
    if not ok then
      return false, "Current password is incorrect"
    end
  end

  local okPw, pwErr = validatePassword(newPassword)  -- #SEC L — centralized policy
  if not okPw then return false, pwErr end

  local oldSalt, oldHash, oldFB = user.salt, user.hash, user.firstBoot
  local newSalt = crypto.salt(16)
  user.salt = newSalt
  user.hash = crypto.hashPassword(newPassword, newSalt)
  user.firstBoot = nil  -- Clear first-boot flag

  local okS, sErr = saveDB()
  if not okS then
    -- Revert. A password change that didn't persist would silently
    -- revert on reboot; worse, the user would think their new password
    -- works while the old one still does. Better to fail loudly.
    user.salt, user.hash, user.firstBoot = oldSalt, oldHash, oldFB
    return false, "Persist failed: " .. tostring(sErr)
  end

  if log then
    log.info("users", string.format("Password changed for '%s' by %s", username, actor))
  end
  return true, rekeyKeychain(username, user.home, actor == username, oldPassword, newPassword)
end



--- Set a user's access tier
function users.setTier(actor, username, newTier)
  -- #SEC C8: see users.create. Session is canonical.
  local sess = users.currentSession()
  if isLoginPrincipal(sess) then return false, "Insufficient privileges" end
  if sess and not sess.isKernel and not sess.isLogin then
    actor = sess.user
    if sess.tier < TIER.ADMIN then return false, "Insufficient privileges" end
  end
  local actorUser = userDB[actor]
  if not actorUser then return false, "Insufficient privileges" end
  -- #SEC (sudo) — effective tier: elevated session tier when a real session
  -- is bound, else the stored account tier (kernel/boot). See users.create.
  local effTier = (sess and not sess.isKernel and not sess.isLogin)
    and (sess.tier or 0) or actorUser.tier
  if effTier < TIER.ADMIN then return false, "Insufficient privileges" end
  if username == "root" then
    return false, "Cannot change root tier"
  end
  if not VALID_TIER[newTier] then return false, "Invalid tier" end
  local user = userDB[username]
  if not user then return false, "User not found" end
  if outranks(user, effTier) then
    return false, "Cannot change the tier of an account that outranks you"
  end

  -- Only ROOT-effective callers may grant ROOT (an ADMIN — stored or
  -- elevated-capped-at-admin — cannot).
  if newTier >= TIER.ROOT and effTier < TIER.ROOT then
    return false, "Only root can grant root access"
  end

  -- #SEC M-20 — refuse to demote the last usable administrator, or root.
  if user.tier >= TIER.ADMIN and newTier < user.tier and noOtherLike(username, user) then
    return false, "Refusing to demote " .. lastOf(user)
  end

  local oldTier = user.tier
  user.tier = newTier
  local okS, sErr = saveDB()
  if not okS then
    user.tier = oldTier
    return false, "Persist failed: " .. tostring(sErr)
  end
  -- Only once it is on disk: a refused save changes nothing, live or stored.
  syncSessionTier(username, newTier)

  if log then
    log.info("users", string.format("User '%s' tier set to %d by %s",
      username, newTier, actor))
  end
  return true
end

--- Lock/unlock a user account
function users.setLocked(actor, username, locked)
  -- #SEC C8: session is canonical.
  local sess = users.currentSession()
  if isLoginPrincipal(sess) then return false, "Insufficient privileges" end
  if sess and not sess.isKernel and not sess.isLogin then
    actor = sess.user
    if sess.tier < TIER.ADMIN then return false, "Insufficient privileges" end
  end
  local actorUser = userDB[actor]
  local effTier = effectiveTier(sess, actorUser)
  if not actorUser or effTier < TIER.ADMIN then
    return false, "Insufficient privileges"
  end
  local user = userDB[username]
  if not user then return false, "User not found" end
  if outranks(user, effTier) then
    return false, "Cannot lock or unlock an account that outranks you"
  end
  -- #SEC M-20 — refuse to lock the last usable administrator, or root.
  if locked and type(user.tier) == "number" and user.tier >= TIER.ADMIN
     and not user.locked and noOtherLike(username, user) then
    return false, "Refusing to lock " .. lastOf(user)
  end
  local oldLocked, oldFA, oldLF = user.locked, user.failedAttempts, user.lastFailedAt
  user.locked = locked
  -- Reset the auto-lockout counter on any manual lock state change so the
  -- next cycle starts fresh regardless of which direction the admin took.
  user.failedAttempts = 0
  user.lastFailedAt = nil  -- #SEC H-5 — also clear the backoff timer
  local okS, sErr = saveDB()
  if not okS then
    user.locked, user.failedAttempts, user.lastFailedAt = oldLocked, oldFA, oldLF
    return false, "Persist failed: " .. tostring(sErr)
  end
  -- A lock that only stops the NEXT login leaves whoever is already in --
  -- the case a lock is usually for -- exactly where they were.
  if locked then
    local n = revokeSessionsOf(username)
    if n > 0 and log then
      log.warn("auth", string.format("Locked '%s': ended %d live session(s)", username, n))
    end
  end
  return true
end

-- ============================================================
-- Authentication & Sessions
-- ============================================================

--- Authenticate a user and create a session
-- @return session_token or nil, error_message
-- #SEC M8 — timing-oracle defense: when an unknown username comes in,
-- run a dummy verifyPassword against a stable fixed hash so the call
-- takes ~the same wall-clock time as a known-user mismatch. Otherwise
-- an attacker sees "user not found" return in microseconds vs.
-- "wrong password" returning in (rounds × hash) milliseconds and can
-- enumerate the user DB by timing alone.
local _DUMMY_SALT = "0123456789abcdef"
local _dummyHashCache = nil
local function ensureDummyHash()
  if _dummyHashCache then return _dummyHashCache end
  if crypto and crypto.hashPassword then
    _dummyHashCache = crypto.hashPassword("dummy-password-for-timing-only", _DUMMY_SALT)
  end
  return _dummyHashCache
end

function users.login(username, password, opts)
  -- #SEC M32 — opts.setCurrent (default true) — when false, do NOT
  -- mutate the module-global `currentSession`. Multi-seat callers
  -- (kernel/init's per-seat spawnLoginProcess) pass false so a
  -- second seat's login doesn't trample the first seat's fallback.
  opts = opts or {}
  local opts_setCurrent = opts.setCurrent
  if opts_setCurrent == nil then opts_setCurrent = true end
  local user = userDB[username]
  if not user then
    -- Don't reveal whether the username exists. #SEC M8 — burn the
    -- same CPU we would have burned on a real verify so the timing
    -- channel doesn't leak the answer.
    local dummy = ensureDummyHash()
    if dummy and crypto and crypto.verifyPassword then
      crypto.verifyPassword(password or "", _DUMMY_SALT, dummy)
    end
    if log then log.warn("auth", "Login attempt for unknown user: " .. tostring(username)) end
    return nil, "Invalid username or password"
  end

  -- #SEC H10 — do NOT short-circuit on user.locked here. The previous
  -- code returned the distinctive "Account is locked" message before any
  -- password check, so an unauthenticated attacker could enumerate valid
  -- usernames (and their lock state) purely from the error text. We now
  -- always run the password verify first; the locked-account message is
  -- only disclosed below to a caller who supplied the CORRECT password.
  -- A wrong password against a locked account falls through to the same
  -- generic "Invalid username or password" everyone else gets.

  -- #SEC H-5 — exponential backoff BEFORE we verify. Once failures
  -- accumulate, an attempt that arrives inside the cooldown window is
  -- refused without even checking the password, so brute force is capped
  -- at roughly one guess per (growing) cooldown — even for root, which
  -- never hard-locks. We burn an equivalent dummy verify first so this
  -- path's timing matches the unknown-user path (#SEC M8) and doesn't
  -- become an "account exists and is under cooldown" oracle. The
  -- cooldown rejection does NOT increment failedAttempts, so spamming
  -- during the window can't inflate a legitimate user's penalty.
  local cd = loginCooldown(user.failedAttempts)
  if cd > 0 then
    -- Real seconds since the last failure; see sinceFail.
    local elapsed = sinceFail(user.lastFailedAt)
    if elapsed < cd then
      local dummy = ensureDummyHash()
      if dummy and crypto and crypto.verifyPassword then
        crypto.verifyPassword(password or "", _DUMMY_SALT, dummy)
      end
      if log then
        log.warn("auth", string.format("Login throttled for '%s' (cooldown %ds)", username, cd))
      end
      return nil, "Invalid username or password"
    end
  end

  local verified, needsRehash = crypto.verifyPassword(password, user.salt, user.hash)
  if not verified then
    user.failedAttempts = (user.failedAttempts or 0) + 1
    -- #SEC H-5 — stamp this failure in real seconds, with its boot, so
    -- the cooldown above can measure it (see sinceFail).
    user.lastFailedAt = failStamp()
    if log then
      log.warn("auth", string.format("Failed login for '%s' (attempt %d)",
        username, user.failedAttempts))
    end

    -- Auto-lock after too many failures. The literal "root" account is
    -- exempt: locking it out would require emergency-shell recovery to
    -- restore access, defeating the rescue-account purpose. The
    -- rate-limiting (attempt counter logged above) still applies.
    -- #SEC M7 — exempt by USERNAME, not by TIER. If a future admin
    -- account is ever promoted to ROOT tier (or root is recreated under
    -- a different username), the exemption should still attach to the
    -- single canonical recovery account, not to whoever happens to hold
    -- ROOT tier at the moment.
    if LOCKOUT_AUTO and user.failedAttempts >= MAX_FAILED_ATTEMPTS
       and username ~= "root" then
      user.locked = true
      saveDB()
      if log then log.error("auth", "Account '" .. username .. "' auto-locked!") end
      -- #SEC H10 — lock the account, but return the SAME generic message
      -- as every other failure. A distinct "account locked" reply here is
      -- only reachable for a real, existing username (unknown users return
      -- early), so it would leak which usernames are valid. The legitimate
      -- owner learns of the lock when they later supply the correct
      -- password (handled above), or via an administrator.
      return nil, "Invalid username or password"
    end

    saveDB()
    return nil, "Invalid username or password"
  end

  -- #SEC H10 — password is correct. Only now is it safe to disclose
  -- that the account is locked: the caller has proven they hold the
  -- credentials, so this leaks nothing to an enumeration attacker.
  if user.locked then
    if log then log.warn("auth", "Login on locked account (correct password): " .. username) end
    return nil, "Account is locked. Contact an administrator."
  end

  -- Success!
  user.failedAttempts = 0
  user.lastFailedAt = nil  -- #SEC H-5 — clear the backoff timer
  user.lastLogin = wallClock()

  -- Opportunistic rehash: if the stored hash was in a legacy format,
  -- upgrade to the current stretched algorithm now that we have the
  -- plaintext password (#31). The new salt ensures the upgraded hash
  -- can't collide with any other account.
  if needsRehash then
    local newSalt = crypto.salt(16)
    user.salt = newSalt
    user.hash = crypto.hashPassword(password, newSalt)
    if log then log.info("auth", "Rehashed legacy credentials for '" .. username .. "'") end
  end

  saveDB()

  -- #SEC C11 — first-boot enforcement at the kernel layer, not the UI.
  -- The login UI checked `firstBoot` and ran the password-change dialog,
  -- but `users.login()` itself returned a full-tier token. Every other
  -- caller (autoLogin, emergency shell, minimalAuth, kernel REPL, any
  -- compat shim) could authenticate as root with the default "root"
  -- password and bypass the dialog entirely. Mint a restricted token
  -- here: it can be used to call users.changePassword for the same
  -- account, but the session's tier is forced to GUEST and `firstBoot`
  -- is set so other consumers (shell, securefs) can refuse privileged
  -- ops until the password is changed.
  local effectiveTier = user.tier
  if user.firstBoot then
    effectiveTier = TIER.GUEST
  end

  -- Create session
  local token = crypto.token()
  sessions[token] = {
    user            = username,
    tier            = effectiveTier,
    realTier        = user.tier,  -- so the password-change dialog can re-elevate after
    home            = user.home,
    displayName     = user.displayName or username,
    loginTime       = computer.uptime(),
    lastActivity    = computer.uptime(),
    firstBoot       = user.firstBoot or false,
    passwordChangeOnly = user.firstBoot or false,
  }

  -- #SEC M32 — DO NOT set the module-global currentSession on login
  -- when a per-seat shell is going to be spawned with its own principal.
  -- The previous behaviour mutated `currentSession` on every login, so
  -- two seats logging in close together each saw the OTHER seat's token
  -- as "the current session" via the legacy fallback path. The login
  -- caller now passes the token directly to spawnShellForSeat, which
  -- attaches it to that process. The legacy currentSession is kept as
  -- a back-compat fallback for un-sessioned callers (kernel boot
  -- pre-login), but we only set it from minimalAuth / emergency shell
  -- where there's exactly one current seat by definition.
  if opts_setCurrent ~= false then
    currentSession = token
  end

  if log then
    if user.firstBoot then
      log.info("auth", "User '" .. username .. "' authenticated (firstBoot — restricted token)")
    else
      log.info("auth", "User '" .. username .. "' logged in (tier " .. user.tier .. ")")
    end
  end

  return token
end

--- Promote a firstBoot-restricted session to its real tier.
-- Called by the login flow after a successful password change. Refuses
-- if the user record still has firstBoot set (i.e. changePassword
-- didn't clear it) so a malicious caller can't bypass the dialog.
function users.promoteAfterFirstBoot(token)
  local s = sessions[token]
  if not s then return false, "Unknown token" end
  if not s.passwordChangeOnly then return false, "Session is not first-boot" end
  local rec = userDB[s.user]
  if not rec then return false, "User not found" end
  if rec.firstBoot then
    -- changePassword didn't clear the firstBoot flag — the password
    -- change either didn't happen or didn't persist. Stay restricted.
    return false, "First-boot password still required"
  end
  s.tier = s.realTier or rec.tier
  s.passwordChangeOnly = nil
  s.firstBoot = nil
  return true
end

--- Logout / destroy session
function users.logout(token)
  token = token or currentSession
  if token and sessions[token] then
    local username = sessions[token].user
    -- An unlocked keychain holds the master password for its session. Only
    -- when the module is loaded: nothing unlocked one otherwise.
    local keychain = package.loaded["kernel.keychain"]
    if keychain and keychain.lock then pcall(keychain.lock, sessions[token]) end
    sessions[token] = nil
    if token == currentSession then
      currentSession = nil
    end
    if log then log.info("auth", "User '" .. username .. "' logged out") end
    return true
  end
  return false
end

--- Get current session info (expires if idle too long)
-- Resolution order (phase 4):
--   1. The currently-running process's principal — if process.current()
--      has one, that IS the canonical answer. Each process carries its
--      own session so multiple concurrent principals on one machine
--      don't clobber each other.
--   2. _G._TOS.bootSession — set by kernel boot before any user exists.
--   3. The legacy module-global currentSession — kept for back-compat
--      paths that haven't been migrated yet.
function users.currentSession()
  -- 1. Process-bound principal (phase 4)
  local okProc, procMod = pcall(require, "kernel.process")
  if okProc and procMod and procMod.currentSession then
    local s = procMod.currentSession()
    if s then
      -- Touch lastActivity so real sessions don't expire while owned
      -- by a running process. Kernel sessions have math.huge and are
      -- unaffected.
      if s.lastActivity and s.lastActivity ~= math.huge then
        s.lastActivity = computer.uptime()
      end
      -- Retrieve the token from the process binding, not from the session
      -- object itself (sessions don't carry their own token internally).
      local tok = procMod.currentToken and procMod.currentToken() or nil
      return s, tok
    end
  end

  -- 2. Boot session fallback
  if _G._TOS and _G._TOS.bootSession then
    return _G._TOS.bootSession, nil
  end

  -- 3. Legacy global (pre-phase-4 code paths)
  if currentSession and sessions[currentSession] then
    local s = sessions[currentSession]
    local now = computer.uptime()
    if (now - (s.lastActivity or 0)) > SESSION_TIMEOUT then
      if log then log.info("auth", "Session expired for '" .. s.user .. "' (idle timeout)") end
      sessions[currentSession] = nil
      currentSession = nil
      return nil
    end
    s.lastActivity = now
    return s, currentSession
  end
  return nil
end

--- Get session by token (checks expiry)
function users.getSession(token)
  local s = sessions[token]
  if s then
    local now = computer.uptime()
    if (now - (s.lastActivity or 0)) > SESSION_TIMEOUT then
      if log then log.info("auth", "Session expired for '" .. s.user .. "' (idle timeout)") end
      sessions[token] = nil
      if token == currentSession then currentSession = nil end
      return nil
    end
  end
  return s
end

--- Sweep all expired sessions (call periodically from cron or kernel tick)
function users.sweepSessions()
  local now = computer.uptime()
  -- Collect expired tokens first to avoid modifying table during pairs()
  local expired = {}
  for token, s in pairs(sessions) do
    if (now - (s.lastActivity or 0)) > SESSION_TIMEOUT then
      expired[#expired + 1] = { token = token, user = s.user }
    end
  end
  for _, e in ipairs(expired) do
    if log then log.info("auth", "Sweeping expired session for '" .. e.user .. "'") end
    sessions[e.token] = nil
    if e.token == currentSession then currentSession = nil end
  end
end

-- ============================================================
-- Kernel / system sessions
-- ============================================================

-- Synthetic session for kernel boot code. Used by securefs before any
-- user has logged in (e.g. the kernel needs to write /etc/users.dat,
-- create /home, etc.). Never stored in the `sessions` table — callers
-- pass it explicitly via securefs.*(path, opts, session).
local KERNEL_SESSION = {
  user         = "_kernel_",
  tier         = TIER.ROOT,
  home         = "/",
  displayName  = "Kernel",
  isKernel     = true,
  loginTime    = 0,
  lastActivity = math.huge,  -- never expires
}

--- Return a synthetic root-tier session for kernel boot / privileged code.
-- Safe to call at any time; the returned object is a singleton.
function users.kernelSession()
  return KERNEL_SESSION
end

--- Return a synthetic guest-tier session representing a not-yet-authenticated
-- seat at the login screen (#135). Each call returns a fresh table so that
-- independent seats can't mutate each other's principal. The login process
-- runs under this session instead of inheriting the ambient/boot/root session
-- — this way, if the login UI is ever compromised, the attacker sees only a
-- guest-tier token rather than root.
-- @param dIdx number: display index this login principal belongs to
function users.loginSession(dIdx)
  return {
    user         = "_login_",
    tier         = TIER.GUEST,
    home         = "/",
    displayName  = "Login (seat " .. tostring(dIdx or "?") .. ")",
    isLogin      = true,
    display      = dIdx,
    loginTime    = 0,
    lastActivity = math.huge,
  }
end

--- Return a synthetic (non-token) session for the named user.
-- Used by rc.d services and cron jobs that declare `user = "..."` to
-- run under that user's principal without needing the password. The
-- returned session is NOT stored in the sessions table (no token
-- issued) and carries math.huge as lastActivity so it doesn't expire
-- — kernel-bound services would otherwise get kicked by the idle
-- reaper. Returns nil if the user doesn't exist.
function users.sessionFor(username)
  if type(username) ~= "string" then return nil end
  local u = userDB[username]
  if not u then return nil end
  return {
    user         = username,
    tier         = u.tier,
    home         = u.home,
    displayName  = u.displayName or username,
    loginTime    = computer.uptime(),
    lastActivity = math.huge,
    isService    = true,
  }
end

--- Create a synthetic session for a user by username or from a user
-- record produced by users.getUser(). Separate from users.login() in
-- that it doesn't require a password — caller is assumed to already be
-- authorised (kernel boot, rc.d dispatcher, cron scheduler). Returns
-- nil on a bad/unknown input so miscalls fail closed rather than
-- minting a root token by default.
function users.createSession(userOrName)
  local username
  if type(userOrName) == "string" then
    username = userOrName
  elseif type(userOrName) == "table" then
    -- #SEC H7 — identify the record by its canonical username only.
    -- We deliberately do NOT match on salt+hash: that treated mere
    -- possession of the stored password hash (e.g. read out of
    -- /etc/users.dat) as proof of identity, letting a caller mint a
    -- session without ever knowing the password. getUser() now stamps
    -- the DB key onto the record as `.name`, so callers that pass a
    -- getUser() result still work; everything else falls closed.
    username = type(userOrName.name) == "string" and userOrName.name or nil
  end
  if not username then return nil end
  -- Always resolve via the canonical DB entry so a tampered input
  -- record can't elevate its tier beyond what the real user holds.
  local canonical = userDB[username]
  if not canonical then return nil end
  return {
    user         = username,
    tier         = canonical.tier,
    home         = canonical.home,
    displayName  = canonical.displayName or username,
    loginTime    = computer.uptime(),
    lastActivity = math.huge,
    isService    = true,
  }
end

-- ============================================================
-- Permission checks
-- ============================================================

-- Files that are always world-readable regardless of the accessor's tier.
-- Needed so tier-0 (guest) programs can still read basic system identity
-- after securefs denies most of /etc by default.
local WORLD_READABLE = {
  ["/etc/motd"]     = true,
  ["/etc/hostname"] = true,
  ["/etc/profile"]  = true,
  ["/etc/tos.cfg"]  = true,
}

-- #SEC H7 — shadow paths. A read here yields salt + password hash for
-- every user; USER tier must NOT be able to dump it for offline cracking.
-- canAccessAs's generic "/etc is system path" branch returned `true` for
-- any read by any logged-in user; this set forces ADMIN+ specifically.
local SHADOW_PATHS = {
  ["/etc/users.dat"] = true,
  ["/etc/shadow"]    = true,
  ["/var/shadow"]    = true,
}

--! #SEC — ROOT writes these, as it writes the shadow file: each hands kernel
--! authority to whatever it points at, so an ADMIN who could write one could
--! walk around every ROOT-only line (the same reasoning that made installing
--! a service package a ROOT act; see pkg.lua's serviceInstallGate).
--!   /etc/selftest.on  arms the boot battery, which runs every check on a
--!                     mounted test disk INSIDE the kernel (kernel/selftest.lua)
--!   /etc/foreman.cfg  what a person must show to sign on at the cluster's
--!                     Foreman, which root enrolls people for
local ROOT_WRITE_PATHS = {
  ["/etc/selftest.on"] = true,
  ["/etc/foreman.cfg"] = true,
}
--! And these are root's to read as well: the Foreman's roster (salted code
--! hashes), its log of who did what, and the key that log is signed with. An
--! ADMIN reads the log through the Foreman, which decides how much of it, and
--! a program some admin runs reads none of it.
local ROOT_TREES = { "/var/foreman", "/var/pkg/secrets/foreman" }

--! #SEC (pentest, Sep 2026) — secrets at rest that the generic rule below
--! ("/etc and /var: read OK for any session") handed to every logged-in
--! account, guest included. READ needs ADMIN; writes keep their normal
--! rules (and the kernel writes all of these through the raw fs anyway).
--!   /etc/elevate.dat  the sudo password's salt+hash; cracking it offline
--!                     is elevation to whatever cap root configured
--!   /etc/trust.dat    every paired peer's shared secret, in the clear
--!   /etc/entropy      the software RNG pool, re-exported ~1/s: reading it
--!                     predicts the salts/tokens/nonces a card-less box mints
--!   /etc/cluster-manager.cfg  worker_bridge_secret
local ADMIN_READ_PATHS = {
  ["/etc/elevate.dat"]         = true,
  ["/etc/trust.dat"]           = true,
  ["/etc/entropy"]             = true,
  ["/etc/cluster-manager.cfg"] = true,
}
--! Whole trees, same rule:
--!   /var/log          the log ring hides auth/users/trust/securefs entries
--!                     from USER tier; the file it flushes to did not
--!   /var/crash        post-mortems (the `crash` command is admin-only)
--!   /var/swap         whatever any program paged out
--!   /var/pkg/secrets  per-package machine secrets: crypto.secret() is
--!                     admin-gated, the file behind it was not
--!   /var/lib/mesh     mesh messages awaiting delivery; one sent with
--!                     allowPlaintext is stored as it was written
local ADMIN_READ_TREES = { "/var/log", "/var/crash", "/var/swap", "/var/pkg/secrets", "/var/lib/mesh" }
--! fs.writeFileAtomic stages every save as <path>.tos-tmp, or .tos-part when
--! it is the first one. The staged copy holds the same bytes, so it takes the
--! same rule: it sits there for the whole write, and after a crash until the
--! next boot repairs it. So does the <path>.bad that fs.setAside leaves.
local ATOMIC_TMP_SUFFIX = "%.tos%-%a+$"
local SET_ASIDE_SUFFIX  = "%.bad%d*$"

--! #SEC (pentest, Sep 2026) — the rules below match exact strings, and the
--! disk under them does not always. OpenComputers' default (buffered)
--! filesystem goes case-INSENSITIVE on a Windows or macOS host: it probes
--! the save directory with oc_rox / OC_ROX, then resolves every path
--! segment with Java's toLowerCase. So "/ETC/USERS.DAT" opened the shadow
--! file while these rules saw an unknown path and applied the default --
--! any USER may read -- and "/Home/bob", "/VAR/MAIL/bob" and "/Var/Log"
--! fell through the same way; an ADMIN could write "/ETC/USERS.DAT",
--! which is ROOT's alone. toLowerCase also folds the Kelvin sign (U+212A)
--! to "k", and under a Turkish locale U+0130 to "i". A Windows host drops
--! a trailing dot or space from a name, too ("/etc./users.dat").
--!
--! pathKey folds every spelling the disk may treat as one file to a single
--! form. checkAccess decides on the path as written AND on its key, and
--! grants only when both do: the key can take access away, never add it,
--! so a case-sensitive host loses nothing. (test_path_acl_properties.lua)
local function pathKey(p)
  if not p:find("[%u\128-\255]") and not p:find("[%. ]/") and not p:find("[%. ]$") then
    return p
  end
  local k = p:gsub("\226\132\170", "k"):gsub("\196\176", "i"):lower()
  k = (k .. "/"):gsub("[%. ]+/", "/"):gsub("//+", "/")
  if #k > 1 then k = k:sub(1, -2) end
  return k
end
users.pathKey = pathKey   -- securefs folds its protected set the same way

-- Helper: check if path is exactly prefix or starts with prefix/
local function pathUnder(p, prefix)
  return p == prefix or p:sub(1, #prefix + 1) == prefix .. "/"
end

-- System paths (read-only for non-admin; admin+ may write).
-- Kept in rough sync with securefs REMOVE_PROTECTED so users can't
-- shadow or rewrite OS binaries via paths the ACL doesn't cover.
local SYSTEM_PATHS = { "/tos", "/etc", "/var", "/usr" }

--! pkg moves edited settings to <name>.cfg.old when their package goes, and
--! puts a new default beside them as <name>.cfg.new (.old2, .new2 ... when
--! those are taken). What was secret in the settings is in the copy too.
local PKG_COPY_SUFFIXES = { "%.old%d*$", "%.new%d*$" }

-- The rules, on a normalised path. `user` is the name a home directory or
-- mailbox must carry to be the caller's own.
local function decide(session, path, mode, user)
  -- World-readable carve-outs (read only)
  if mode == "r" and WORLD_READABLE[path] then
    return true
  end

  -- The rules below also cover an atomic save's staged copy.
  local basePath = (path:gsub(ATOMIC_TMP_SUFFIX, ""):gsub(SET_ASIDE_SUFFIX, ""))

  -- #SEC H7: shadow files require ADMIN tier for read, ROOT for write.
  -- Checked BEFORE the generic /etc system-path branch (which would
  -- otherwise return true for any read by any logged-in user).
  if SHADOW_PATHS[basePath] then
    if mode == "r" then
      return session.tier >= TIER.ADMIN, "Shadow file (admin required)"
    end
    return session.tier >= TIER.ROOT, "Shadow file (root required)"
  end
  if mode == "w" and ROOT_WRITE_PATHS[basePath] then
    return session.tier >= TIER.ROOT, "Root's to decide (root required)"
  end
  for _, tree in ipairs(ROOT_TREES) do
    if pathUnder(path, tree) then return session.tier >= TIER.ROOT, "Root access required" end
  end

  -- #SEC (pentest, Sep 2026) — secrets at rest; see ADMIN_READ_PATHS.
  -- Checked before the /var/mail and generic system-path branches, both
  -- of which would say "read OK".
  if mode == "r" then
    local secret = ADMIN_READ_PATHS[basePath]
    if not secret and pathUnder(basePath, "/etc") then
      for _, suffix in ipairs(PKG_COPY_SUFFIXES) do
        secret = secret or ADMIN_READ_PATHS[(basePath:gsub(suffix, ""))]
      end
    end
    if secret then
      return session.tier >= TIER.ADMIN, "Secret-bearing file (admin required)"
    end
    for _, tree in ipairs(ADMIN_READ_TREES) do
      if pathUnder(path, tree) then
        return session.tier >= TIER.ADMIN, "Admin-only area (admin required)"
      end
    end
  end

  -- #SEC — /var/mail/<username> is PRIVATE to its owner (+ADMIN).
  -- Checked BEFORE the generic /var system-path branch, which returns
  -- "read OK" to ANY logged-in session (even guest) — that exposed
  -- delivered mail at rest: E2E sealing only protects mail IN FLIGHT;
  -- once opened into the inbox it's plaintext. Delivery is unaffected
  -- (the kernel mail controller writes through the raw kernel fs, not
  -- securefs); writes keep the system-path posture (ADMIN+).
  local mailUser = path:match("^/var/mail/([^/]+)")
  if mailUser then
    if user ~= mailUser and session.tier < TIER.ADMIN then
      return false, "Access denied: not your mailbox"
    end
    if mode == "w" then
      return session.tier >= TIER.ADMIN, "System path (admin required)"
    end
    return true
  end

  -- System paths: SYSTEM_PATHS, above.
  for _, sp in ipairs(SYSTEM_PATHS) do
    if pathUnder(path, sp) then
      if mode == "w" then
        return session.tier >= TIER.ADMIN, "System path (admin required)"
      end
      return true  -- Read is OK
    end
  end

  -- /public - everyone can read, USER+ can write
  if pathUnder(path, "/public") then
    if mode == "w" then
      return session.tier >= TIER.USER, "Write requires user account"
    end
    return true
  end

  -- /tmp - everyone can read/write
  if pathUnder(path, "/tmp") then
    return true
  end

  -- /home/<username> - only the owner (or admin+)
  local homeMatch = path:match("^/home/([^/]+)")
  if homeMatch then
    if homeMatch == user then
      return true  -- Own home directory
    end
    if session.tier >= TIER.ADMIN then
      return true  -- Admin can access all homes
    end
    return false, "Access denied: not your home directory"
  end

  -- /root - only root
  if pathUnder(path, "/root") then
    return session.tier >= TIER.ROOT, "Root access required"
  end

  -- Default: admin+ for write, user+ for read
  if mode == "w" then
    return session.tier >= TIER.ADMIN, "Admin privileges required"
  end
  return session.tier >= TIER.USER, "User account required"
end

-- Internal: access check that takes an explicit session. This is the
-- canonical implementation; users.canAccess() is a thin back-compat
-- wrapper that resolves the current session itself.
local function checkAccess(session, path, mode)
  -- No session = no access (except during boot)
  if not session then
    return false, "Not logged in"
  end

  -- #SEC H11 — canonicalize the path BEFORE any prefix/ACL matching.
  -- The old code only guaranteed a leading slash and left ".."/"." in
  -- place. securefs normalizes before it calls us, but the public
  -- users.canAccess / users.canAccessAs entry points do NOT — so a
  -- direct caller could pass "/home/<me>/../../etc/users.dat": the
  -- home-prefix branch would match "<me>" and grant access while the
  -- real target was the shadow file. Resolve the path to its true
  -- target here.
  --! #SEC (pentest, Sep 2026) — and fail closed on anything that is not
  --! a usable path, which this comment promised and the code did not do:
  --! a non-string became "/", which any USER may read, so canAccessAs(s,
  --! 42, "r") said yes, and a NUL byte made fs.normalize return nil and
  --! the rules raise. nil and "" still mean "/", as in fs.normalize.
  --! Checked before the root shortcut, so root gets the same answer.
  if path == nil or path == "" then
    path = "/"
  elseif type(path) ~= "string" then
    return false, "Invalid path"
  elseif fs and fs.normalize then
    path = fs.normalize(path)
  elseif path:find("\0", 1, true) then
    path = nil
  else
    -- Self-contained fallback for early boot before fs is wired in.
    path = path:gsub("\\", "/")
    if path:sub(1, 1) ~= "/" then path = "/" .. path end
    local parts = {}
    for seg in path:gmatch("[^/]+") do
      if seg == ".." then parts[#parts] = nil
      elseif seg ~= "." then parts[#parts + 1] = seg end
    end
    path = "/" .. table.concat(parts, "/")
  end
  if not path then return false, "Invalid path" end

  -- Root can do anything
  if session.tier >= TIER.ROOT then
    return true
  end

  -- The path as written, then as the disk may fold it (pathKey, above).
  local ok, why = decide(session, path, mode, session.user)
  if not ok then return false, why end
  local key = pathKey(path)
  if key ~= path then
    local u = session.user
    ok, why = decide(session, key, mode, type(u) == "string" and u:lower() or nil)
    if not ok then return false, why end
  end
  return true
end

--- Check if an explicit session can access a path.
-- This is the canonical session-aware API; securefs threads a session
-- through every call via this function.
function users.canAccessAs(session, path, mode)
  return checkAccess(session, path, mode)
end

--- Check if current user can access a path (back-compat wrapper)
function users.canAccess(path, mode)
  return checkAccess(users.currentSession(), path, mode)
end

-- ============================================================
-- User listing / info (for admin panels)
-- ============================================================

--- List all users (admin only returns full info).
-- #SEC H19: the disclosure tier is read from the caller's session, NOT
-- from forTier. A USER previously passed `forTier = TIER.ADMIN` and got
-- back created/lastLogin/failedAttempts/home for every account. forTier
-- is retained only as a ceiling so admin code that wants the public view
-- can still ask for it (e.g. shell `users` command from the user shell).
function users.list(forTier)
  local sess = users.currentSession()
  local sessTier = (sess and sess.tier) or TIER.GUEST
  local cap = forTier or sessTier
  -- Never let `forTier` exceed the caller's actual tier — disclosure is
  -- bounded above by what the session is entitled to see.
  if cap > sessTier then cap = sessTier end
  forTier = cap
  local result = {}
  for username, user in pairs(userDB) do
    local entry = {
      username    = username,
      tier        = user.tier,
      displayName = user.displayName or username,
      locked      = user.locked or false,
    }
    -- Only show sensitive info to admins
    if forTier >= TIER.ADMIN then
      entry.created        = user.created
      entry.lastLogin      = user.lastLogin
      entry.failedAttempts = user.failedAttempts
      entry.home           = user.home
    end
    result[#result + 1] = entry
  end
  table.sort(result, function(a, b)
    if a.tier ~= b.tier then return a.tier > b.tier end
    return a.username < b.username
  end)
  return result
end

--- Get user info (returns a shallow copy to protect internal state)
function users.getUser(username)
  local u = userDB[username]
  if not u then return nil end
  local copy = {}
  for k, v in pairs(u) do copy[k] = v end
  -- #SEC H7 — stamp the canonical username onto the returned record so
  -- createSession() can identify it by name rather than by matching on
  -- salt+hash (which made mere possession of the stored hash act as a
  -- credential). The name is the DB key, not attacker-supplied.
  copy.name = username
  -- #SEC — don't hand back the credential material. No caller of getUser
  -- needs the password salt/hash (createSession resolves the canonical
  -- record itself; the shell/diag callers only read tier/firstBoot/name),
  -- and returning them widens the surface for an accidental log/echo of a
  -- record to leak crackable hashes. Strip them from the projection.
  copy.salt = nil
  copy.hash = nil
  return copy
end

--- Check if user exists
function users.exists(username)
  return userDB[username] ~= nil
end

-- Export constants
users.TIER = TIER

return users
