-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════════╗
-- ║  ai-uplink — the uplink box's view of the operator agent     ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Read-only. Talking to the agent happens on the Master (`ai`); this box
-- only carries turns to the model proxy and back.

local function die(msg)
  io.stderr:write("ai-uplink: " .. tostring(msg) .. "\n")
  os.exit(1)
end

local sub = (...) or "status"
if sub == "help" or sub == "--help" or sub == "-h" then
  print("Usage: ai-uplink [status]")
  print("  status   the uplink service, its Master, its proxy, the last turn")
  return
end
if sub ~= "status" then die("unknown subcommand: " .. tostring(sub)) end

if type(ipc) ~= "table" then die("aid is not running. Start it with: service start aid") end
local ok, s = ipc.call("aid", "status")
if ok == nil then die(s == "not running" and "aid is not running. Start it with: service start aid" or s) end
if ok == false then die(s) end

print(string.format(" aid %s   %s", tostring(s.version), s.running and "running" or "stopped"))
print(" master:   " .. (s.master or "(none: set master in /etc/ai-uplink.cfg)"))
print(" proxy:    " .. (s.endpoint or "(none: set endpoint in /etc/ai-uplink.cfg)"))
print(" internet: " .. (s.internet and "card present" or "NO internet card"))
print(string.format(" turns:    %d answered%s", s.turns or 0, s.busy and ", one in progress" or ""))
if s.last then
  print(string.format(" last:     %ds ago, %s", s.last.ago, s.last.ok and "answered" or ("failed: " .. tostring(s.last.err))))
end
