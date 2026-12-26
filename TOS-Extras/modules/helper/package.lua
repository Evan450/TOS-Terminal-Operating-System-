-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- helper -- manifest. HELPER, the Heuristic Empathetic Learning Program for
-- Efficient Routines: what a person usually does at this hour, in this
-- folder, after what they just did, at one key.
--
-- FULL-PRIV package (the mail and blockfs precedent): the shell loads
-- /usr/lib/helper.lua for people who switched it on, and tells it each line
-- they run. The base image has the small `helper` command that loads the
-- rest for one command and gives it back.
return {
  name        = "helper",
  version     = "1.0.0",
  kind        = "lib",
  category    = "productivity",
  description = "Learns what you do when, and offers it at one key: a list that changes with the hour, the folder and what you just did.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/helper.lua",           -- what stays loaded: remembers the lines run
    "/usr/lib/helper/model.lua",     -- the ranking and the learning
    "/usr/lib/helper/book.lua",      -- the list for this moment
    "/usr/lib/helper/command.lua",   -- `helper ...`
    "/usr/lib/helperapp.lua",        -- panels tab (the app registry picks it up)
  },
  commands     = {},
  capabilities = {},
  requires     = {},
}
