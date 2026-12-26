-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `profile` command                       ║
-- ║                                                          ║
-- ║  Shows and changes a person's own settings file          ║
-- ║  (kernel/profile.lua): prompt, folder, startup and more. ║
-- ╚══════════════════════════════════════════════════════════╝

return function(S, helpers, args, o, rp)
  local T, F = S.T, S.F
  local pmod = _G._TOS and _G._TOS.profile
  if not pmod then o("profile module unavailable", T.error); return end
  local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
  local sub = args[1] or "show"
  -- `env` and `startup` said "set" and "Added." without looking.
  local function keep(p, done)
    local okS, err = pmod.save(p, sess)
    if okS then o(done, T.highlight)
    else o("Not saved: " .. tostring(err or "the write failed"), T.error) end
  end

  if sub == "show" then
    local p, exists = pmod.load(sess)
    o(string.format(" name:    %s", p.name), T.title)
    o(string.format(" theme:   %s", p.theme or "(unset — uses `theme set` choice or default)"), T.fg)
    o(string.format(" cwd:     %s", p.cwd or "(unset)"), T.fg)
    o(string.format(" prompt:  %s", p.prompt or "(default)"), T.fg)
    local envN = 0; for _ in pairs(p.env) do envN = envN + 1 end
    o(string.format(" env:     %d entries", envN), T.fg)
    o(string.format(" startup: %d commands", #p.startup), T.fg)
    if not exists then o(" (no profile file — showing defaults)", T.dim) end

  elseif sub == "set" then
    if not args[2] or not args[3] then
      o("Usage: profile set <field> <value>", T.dim)
      o("  fields: name, theme, cwd, prompt", T.dim)
      return
    end
    local field, value = args[2], args[3]
    if field == "prompt" then
      value = table.concat(args, " ", 3)
      if value:find("[^\32-\126]") or #value > 200 then
        o("A prompt is plain keyboard characters, 200 at most.", T.error); return
      end
    elseif field == "name" and (#value > 32 or not value:match("^[%w_%-]+$")) then
      o("A name is letters, digits, - and _, 32 at most.", T.error); return
    elseif field == "cwd" then
      value = rp(value)
      if not F.isDirectory(value) then o("No such directory: " .. value, T.error); return end
      if #value > 256 then o("That path is too long to keep, 256 characters at most.", T.error); return end
    end
    local p = pmod.load(sess)
    if field == "name" or field == "theme" or field == "cwd" or field == "prompt" then
      -- Catch a bad preset name at set time instead of silently
      -- doing nothing at next login.
      if field == "theme" then
        local tm = _G._TOS and _G._TOS.theme
        if tm and tm.preset and not tm.preset(value) then
          o("Unknown theme preset: " .. value, T.error)
          if tm.list then
            o("Available: " .. table.concat(tm.list(), ", "), T.dim)
          end
          return
        end
      end
      p[field] = value
      keep(p, "Profile updated. Re-login to apply.")
    else
      o("Unknown field: " .. field, T.error)
    end

  elseif sub == "env" then
    if not args[2] then o("Usage: profile env <KEY> [VALUE]", T.dim); return end
    local p = pmod.load(sess)
    if args[3] then
      -- What a profile will not hold is dropped on save (kernel/profile.lua).
      local n, value = 0, table.concat(args, " ", 3)
      for _ in pairs(p.env) do n = n + 1 end
      if not args[2]:match("^[%a_][%w_]*$") or #args[2] > 32 then
        o("A variable's name is letters, digits and _, 32 at most.", T.error); return
      elseif #value > 1024 or (n >= 32 and not p.env[args[2]]) then
        o("A profile holds 32 variables of up to 1024 characters.", T.error); return
      end
      p.env[args[2]] = value
      keep(p, "env[" .. args[2] .. "] set. Re-login to apply.")
    else
      p.env[args[2]] = nil
      keep(p, "env[" .. args[2] .. "] cleared")
    end

  elseif sub == "startup" then
    local action = args[2] or "list"
    local p = pmod.load(sess)
    if action == "add" then
      local cmd = helpers.lineArg(S, args, 3)
      if #cmd == 0 then o("Usage: profile startup add <cmd>", T.dim); return end
      local word = cmd:match("^%S+"):lower()
      if #p.startup >= 16 or #cmd > 200 then
        o("A profile holds 16 startup commands of up to 200 characters.", T.error); return
      elseif word == "logout" or word == "exit" or word == "reboot" or word == "shutdown" then
        o("'" .. word .. "' would run every time you log in, and you could not stay.", T.error)
        return
      end
      p.startup[#p.startup + 1] = cmd
      keep(p, "Added. It runs at your next login.")
    elseif action == "clear" then
      p.startup = {}
      keep(p, "Startup commands cleared.")
    else
      for i, cmd in ipairs(p.startup) do
        o(string.format(" %d. %s", i, cmd), T.fg)
      end
      if #p.startup == 0 then o("(no startup commands)", T.dim) end
    end

  elseif sub == "reset" then
    local pmodSecfs = _G._TOS and _G._TOS.securefs
    local file = sess and sess.home and sess.home ~= "/" and sess.home .. "/.profile.cfg"
    if pmodSecfs and file then
      pmodSecfs.remove(file, sess)
      if pmodSecfs.exists(file, sess) then o("Cannot remove " .. file .. ".", T.error); return end
    end
    o("Profile reset to defaults.", T.highlight)

  else
    o("Usage: profile [show|set|env|startup|reset]", T.dim)
  end
end
