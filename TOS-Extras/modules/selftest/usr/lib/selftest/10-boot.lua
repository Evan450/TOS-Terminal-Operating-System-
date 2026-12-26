-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- Boot invariants. The class of failure the off-box suite structurally
-- cannot see: hundreds of pure-Lua tests, not one of which catches
-- "the kernel did not actually come up on this machine".
return function(t)
  local TOS = _G._TOS
  t.ok("_TOS global exists", type(TOS) == "table")
  if type(TOS) ~= "table" then return end

  t.ok("filesystem is up", type(TOS.fs) == "table")
  t.ok("log is up",        type(TOS.log) == "function" or type(TOS.log) == "table")

  -- Free memory at the moment the battery runs. Not an assertion about a
  -- specific number -- it is recorded so a regression shows as a trend
  -- across rounds rather than as a boot that mysteriously stops fitting.
  local free = computer.freeMemory()
  t.ok("free memory > 32K after boot (" .. math.floor(free / 1024) .. "K)",
    free > 32 * 1024)

  --! Garbage counts as in use, and OpenComputers gives no collectgarbage. The
  --! gates that decide on free memory ask hal.freeMemory, which has to get a
  --! collection here all the same, from the kernel, without a wait.
  local okH, hal = pcall(require, "kernel.hal")
  if okH and type(hal) == "table" and hal.freeMemory then
    local clean, n = hal.freeMemory(), 0
    --! Long strings only. Lua keeps every short one in a table that doubles
    --! when it is full and is not made smaller again by the collection meant
    --! here: a thousand of them cost 18 KB on a machine near that size, and
    --! this failed there with nothing wrong.
    for i = 1, 1000 do n = n + #("y"):rep(60 + i % 8) end
    local dirty = computer.freeMemory()
    local again = hal.freeMemory()
    t.ok(string.format("free memory is read without the garbage (%dK, %dK littered, %dK)",
      clean // 1024, dirty // 1024, again // 1024), dirty < clean - 32 * 1024 and again > clean - 16 * 1024)
  end

  -- The seat actually bound a display. A headless boot is legal, so this
  -- skips rather than fails when there is no GPU.
  local okC, component = pcall(require, "component")
  if okC and component then
    local hasGpu = false
    for _ in component.list("gpu") do hasGpu = true break end
    if hasGpu then
      local okS, screen = pcall(require, "kernel.screen")
      t.ok("screen module loaded", okS and type(screen) == "table")
    else
      t.skip("seat binding", "no GPU on this machine")
    end
  end

  -- Uptime must be sane. A clock that reads zero here means computer.uptime
  -- is not what every timeout in the tree believes it is.
  t.ok("uptime is positive", computer.uptime() > 0)
end
