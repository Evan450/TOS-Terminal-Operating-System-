-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- logwall -- manifest. A service that keeps a feed of log lines, this
-- machine's and those its trusted peers send, and a program that scrolls
-- them over the whole screen. README.md has the kiosk recipe.
return {
  name        = "logwall",
  version     = "1.0.0",
  kind        = "service",
  category    = "network",
  description = "A log wall: one screen that scrolls this machine's log and the log lines its trusted peers send it.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/logwalld.lua",             -- the feed: what is shown, whose lines
    "/etc/rc.d/logwalld.lua",
    "/etc/logwall.cfg",
    "/usr/modules/logwall/init.lua",     -- the program: drawing only
    "/usr/modules/logwall/view.lua",
  },
  commands     = { logwall = "/usr/modules/logwall/init.lua" },
  -- The program needs a screen and the one service it asks. It has no net,
  -- no files and no log of its own.
  capabilities = { "component", "ipc:logwall" },
  fullscreen   = true,
  -- The service keeps the feed, so a wall that was switched away from has
  -- missed nothing: it draws itself afresh when it is back in front.
  background   = "freeze",
  -- It puts log lines where anyone at the screen can read them, and shows
  -- what trusted peers send: the operator's decision, so it starts OFF.
  service      = { defaultState = "disabled" },
  requires     = {},
}
