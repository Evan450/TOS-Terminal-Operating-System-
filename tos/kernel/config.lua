-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Kernel - System Configuration   ║
-- ║  Device profiles & system settings   ║
-- ╚══════════════════════════════════════╝

local computer = require("computer")
local serialize = require("kernel.serialize")

local config = {}

-- Default configuration
local CONFIG_PATH = "/etc/tos.cfg"
local defaults = {
  -- Device profile
  device       = "computer",   -- "computer", "tablet", or "server"
  hostname     = "tos",        -- Network hostname

  -- Display
  compactUI    = false,        -- Use compact layout (auto for small screens)
  --! `refreshRate = 10` used to sit here, described as the "TUI refresh
  --! target (ticks/sec)". Nothing read it, in any file, ever: the shell is
  --! event-driven (it blocks in pullSignal and repaints on input), so there
  --! is no frame rate to target. Removed rather than wired, because wiring
  --! it would mean INVENTING a polling loop to make a documented knob true.
  --! The real idle cadence is `optimize power` (kernel.power.PROFILES).
  -- Screen resolution policy (kernel.screen): "auto" picks a readable
  -- resolution from the screen's physical block size (so T3 GPUs on big
  -- screens don't render tiny text), falling back to ~80x25 when block size
  -- is unknown; "max" uses the hardware maximum; or set an explicit "WxH"
  -- (e.g. "80x25"). Tune the auto density with the per-block char counts.
  screenRes         = "auto",
  screenColsPerBlock = 10,     -- auto: target columns per physical screen block
  screenRowsPerBlock = 4,      -- auto: target rows per physical screen block

  -- Power
  --! `powerSave = false` ("Reduce refresh rate when on battery") was the
  --! other dead knob: set on tablets at boot, read by nothing. It is now a
  --! real profile with real consumers — the shell's idle repaint cadence,
  --! the screen-blank timeout, and the display buffer mode. See
  --! kernel.power.PROFILES for what each one changes and why it saves.
  powerProfile = "balanced",   -- off | balanced | save   ('optimize power')
  lowBatWarn   = 15,           -- Warn at this battery % (tablet)
  critBatWarn  = 5,            -- Critical warning at this % (tablet)
  showBattery  = false,        -- Show battery in status bar

  -- Security
  autoLockout  = true,         -- Lock accounts after failed logins
  maxAttempts  = 5,            -- Failed attempts before lockout
  sessionTimeout = 0,          -- Auto-logout after N seconds idle (0=never)
  guestAccess  = false,        -- Allow guest login without password
  -- Who manages accounts: root only, or admins too, for ordinary accounts.
  -- The operator's choice, at install or with `users manage`.
  accountAdmins = false,

  -- Network
  encryptComms = true,         -- Encrypt network messages when possible
  listenPort   = 42,           -- Single port for everything (unicast + broadcast)
  -- broadcastPort is intentionally absent. Setting a number here
  -- opens a SECOND port for discovery — only useful on multi-port
  -- modems (T2 wireless, wired, tunnel) where you want to separate
  -- discovery traffic from operational traffic. T1 wireless can hold
  -- ONE port open, so the default omits it.
  -- broadcastPort = 43,

  -- Internet card (kernel.internet). A card is installed by a deliberate
  -- physical act, so the default when one is present is ON; this is the
  -- kill switch for a shared box where the card is wanted for one service
  -- and not for every logged-in account. Reaching the transport at all
  -- still requires the `internet` capability.
  internet        = true,      -- false/"off" disables all outbound HTTP+TCP
  internetMaxKB   = 64,        -- cap on a string fetch (internet.get)
  internetTimeout = 15,        -- seconds without progress before giving up

  -- Server profile (server blades in OC racks)
  headless     = false,        -- Boot without display; auto-set for GPU-less servers
  rackSlot     = 0,            -- Which slot (1-4) in the rack; 0 = auto-detect / N/A
  autoServices = true,         -- Auto-start /etc/rc.d/ services on headless boot

  -- Programs give the others a turn every 50 ms while they compute
  -- (kernel.instrument). false: they yield when they choose to, only.
  timeSlices   = true,

  -- Misc
  verbose      = false,        -- Verbose boot logging
  timezone     = 0,            -- Offset from server time (cosmetic)
}

-- Active config (merged defaults + saved)
local active = {}

-- ============================================================
-- Init / Load / Save
-- ============================================================

function config.init(fsModule)
  config._fs = fsModule

  -- Start with defaults
  for k, v in pairs(defaults) do
    active[k] = v
  end

  -- Load saved config if exists
  local saved, why = serialize.loadFile(fsModule, CONFIG_PATH)
  if saved ~= nil and type(saved) ~= "table" then saved, why = nil, "it is not a table" end
  --- Why /etc/tos.cfg could not be read, and these are defaults; else nil.
  config.damaged = not saved and why and tostring(why) or nil
  if saved then
    for k, v in pairs(saved) do
      active[k] = v
    end
  end

  -- ── Hardware-based profile detection ──────────────────
  -- Always check hardware — don't trust saved config for device type,
  -- since the same disk could be moved between a tablet, computer, and
  -- a server rack.
  local component2 = require("component")

  local function detectProfile()
    -- Tablet: OC tablets expose a "tablet" component.
    local tabAddr = component2.list("tablet")()
    if tabAddr then return "tablet" end

    -- Server blade detection. OC server blades typically:
    --   • Have NO gpu and NO screen (headless by default)
    --   • May have a modem (network card in the rack backplane)
    --   • May list zero keyboards
    -- A computer case could also have no GPU if the user removed it,
    -- but the combination of no-GPU + no-screen + no-keyboard is the
    -- best heuristic for "this is a rack blade, not a desktop".
    local hasGPU      = component2.list("gpu")() ~= nil
    local hasScreen   = component2.list("screen")() ~= nil
    local hasKeyboard = component2.list("keyboard")() ~= nil

    if not hasGPU and not hasScreen and not hasKeyboard then
      return "server"
    end

    -- Fallback: ordinary desktop computer.
    return "computer"
  end

  local profile = detectProfile()
  active.device = profile

  if profile == "tablet" then
    active.showBattery = true
    -- A tablet runs off a battery it carries, so conservation is the
    -- sensible default — unless the operator has already saved a choice,
    -- which is theirs to keep.
    if saved == nil or saved.powerProfile == nil then
      active.powerProfile = "save"
    end
  elseif profile == "server" then
    active.headless = true
  end
  -- "computer" keeps defaults as-is.

  return true
end

--! One mistake typed into /etc/tos.cfg and the machine runs on defaults: the
--! next command that saved a setting then wrote those over all the others,
--! and over the mistake that could have been put right. What would not read
--! is kept beside the new file. (test_damaged_state.lua)
function config.save()
  local fs = config._fs
  if config.damaged and fs and fs.setAside and fs.exists(CONFIG_PATH) then
    local kept, why = fs.setAside(CONFIG_PATH)
    if not kept then
      return false, CONFIG_PATH .. " cannot be read and could not be kept: " .. tostring(why)
    end
  end
  local ok, err = serialize.saveFile(fs, CONFIG_PATH, active)
  if ok then config.damaged = nil end
  return ok, err
end

-- ============================================================
-- Accessors
-- ============================================================

function config.get(key)
  if active[key] ~= nil then return active[key] end
  return defaults[key]
end

function config.set(key, value)
  active[key] = value
end

function config.getAll()
  local result = {}
  for k, v in pairs(active) do
    result[k] = v
  end
  return result
end

--- Check if running in tablet mode
function config.isTablet()
  return active.device == "tablet"
end

--- Check if the system is headless (no GPU/screen). True for server
--- blades by default, but can also be forced via config for computers
--- that act as dedicated service hosts.
function config.isHeadless()
  return active.headless == true
end

--- Get the device profile name
function config.deviceType()
  return active.device or "computer"
end

--- Reset a key to default
function config.reset(key)
  active[key] = defaults[key]
end

-- Export defaults for reference
config.DEFAULTS = defaults

return config
