-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS OpenOS Compatibility - shell API
-- Provides the OpenOS shell interface for program resolution and execution.
-- OpenOS programs use require("shell") for path resolution and program execution.

-- Deferred filesystem accessor. Resolves to securefs (permission-checked)
-- so shell.resolve / shell.execute honor the caller's ACLs.
local function fs()
  return (_G._TOS and _G._TOS.securefs) or require("kernel.securefs")
end
local env = require("kernel.env")

-- User-writable roots a PATH-resolved program may not come from.
local UNSAFE_PREFIXES = { "/mnt/", "/tmp/", "/public/", "/home/" }

-- PATH directories (colon-separated, from env)
local function getPathDirs(process)
  local path = env.read(process, "PATH") or "/usr/bin:/bin"
  local dirs = {}
  for dir in path:gmatch("[^:]+") do
    dirs[#dirs + 1] = dir
  end
  return dirs
end

--- The words of a command line: blanks part them, quotes and a backslash
--- keep them together. nil and why for a line this layer cannot run.
--! OpenOS hands the line to its shell. There is no such shell here to hand it
--! to, so what only a shell can do (a pipe, a redirect, a second command) is
--! refused: passed on as arguments it would run the first program wrongly.
local function split(line)
  local words, word, quote, i = {}, nil, nil, 1
  while i <= #line do
    local ch = line:sub(i, i)
    if quote then
      if ch == quote then quote = nil
      elseif ch == "\\" and quote == '"' and i < #line then
        i = i + 1
        word = word .. line:sub(i, i)
      else word = word .. ch end
    elseif ch == "'" or ch == '"' then
      quote, word = ch, word or ""
    elseif ch == "\\" and i < #line then
      i = i + 1
      word = (word or "") .. line:sub(i, i)
    elseif ch:match("%s") then
      if word then words[#words + 1] = word; word = nil end
    elseif ch:match("[|<>;&]") then
      return nil, "shell.execute runs one program at a time: no '" .. ch .. "' here"
    else
      word = (word or "") .. ch
    end
    i = i + 1
  end
  if quote then return nil, "Unclosed quote in: " .. line end
  if word then words[#words + 1] = word end
  return words
end

--- Parse a command line into arguments and options, as OpenOS does.
local function parse(...)
  local params = table.pack(...)
  local args = {}
  local options = {}
  local done = false      -- after a bare "--" everything is an argument
  for i = 1, params.n do
    local p = params[i]
    if done or type(p) ~= "string" then
      args[#args + 1] = p
    elseif p == "--" then
      done = true
    elseif p:sub(1, 2) == "--" then
      local key, val = p:match("^%-%-(.-)=(.*)")
      if key then options[key] = val else options[p:sub(3)] = true end
    elseif p:sub(1, 1) == "-" and p ~= "-" then
      for ch in p:sub(2):gmatch(".[\128-\191]*") do options[ch] = true end
    else
      args[#args + 1] = p
    end
  end
  return args, options
end

--! The working directory and the aliases belong to ONE program. They were
--! module upvalues, so one user's program set them for every other program on
--! the machine, and nothing ever told them where a program had been run:
--! getWorkingDirectory() was "/" for all. sandbox.lua binds this to each
--! program, with ctx = { cwd =, caps =, session =, child = } (`child` gives
--! the output and the input hook a program run from it should have).
local function bind(ctx)
  local shell = {}
  ctx.cwd = ctx.cwd or "/"
  local aliases = {}

  --- Get current working directory.
  function shell.getWorkingDirectory()
    return ctx.cwd
  end

  local function absolute(path)
    if path:sub(1, 1) ~= "/" then path = ctx.cwd .. "/" .. path end
    return fs().normalize(path)
  end

  --- Set current working directory. True, or nil and why.
  function shell.setWorkingDirectory(dir)
    local path = type(dir) == "string" and absolute(dir)
    if not path or not fs().isDirectory(path) then return nil, "not a directory" end
    ctx.cwd = path
    return true
  end

  --- Resolve a name to a full path. With no `ext` that is all it does, and
  --- the file need not exist. With one it is a search for a file, with or
  --- without the extension: a bare name in the PATH and then the working
  --- directory, any other name where it says.
  function shell.resolve(name, ext)
    if type(name) ~= "string" then
      error("bad argument #1 (string expected, got " .. type(name) .. ")", 2)
    end
    local f = fs()
    local full = absolute(name)
    if not ext or not full then return full end
    ext = "." .. tostring(ext):gsub("^%.", "")
    local tries = { full }
    if not name:find("/", 1, true) and name ~= "" then
      tries = {}
      for _, dir in ipairs(getPathDirs()) do tries[#tries + 1] = f.join(dir, name) end
      tries[#tries + 1] = full
    end
    for _, path in ipairs(tries) do
      if not f.exists(path) then path = path .. ext end
      if f.exists(path) and not f.isDirectory(path) then return path end
    end
    return nil, "file not found"
  end

  --- Run a command line: shell.execute("prog a 'b c'", env, more, arguments).
  --- True and what the program returned, or false and why.
  --! OpenOS's second argument is an environment for the program. A program
  --! here gets a sandbox of its own, so a table is accepted and not used;
  --! anything else in that place is an argument.
  -- #SEC C6 — Caps for the child are INHERITED from the program that calls
  -- (bound by sandbox.lua), or from the caller's process, NOT a fixed
  -- unconditional grant. Previously a sandboxed program with only `compat.io`
  -- could `shell.execute` and the child ran with fs.read + fs.write +
  -- component, regardless of what the parent held; and a program run from a
  -- shell runs in the SHELL's process, so asking the process alone gave the
  -- child what the shell holds. We also reject any PATH-resolved path that
  -- lives under a user-writable directory (/mnt, /tmp, /home/*, /public) —
  -- those can be planted by another user or a hot-plugged disk and aren't
  -- safe as implicit execution targets.
  function shell.execute(command, childEnv, ...)
    local words, why = split(tostring(command))
    if not words then return false, why end
    for _ = 1, 8 do                       -- an alias may name another
      local alias = words[1] and aliases[words[1]]
      local first = alias and split(alias)
      if not first then break end
      table.move(words, 2, #words, #first + 1, first)
      words = first
    end
    local name = table.remove(words, 1)
    if not name then return true end      -- an empty line, as OpenOS has it
    local args = table.pack(table.unpack(words))
    local function add(v) args.n = args.n + 1; args[args.n] = v end
    if childEnv ~= nil and type(childEnv) ~= "table" then add(childEnv) end
    for i = 1, select("#", ...) do add((select(i, ...))) end

    local path = shell.resolve(name, "lua")
    if not path then
      return false, "Program not found: " .. name
    end

    -- Disallow execution from user-writable paths when the name was
    -- unqualified (i.e. resolved via PATH/working-dir). Absolute paths
    -- the caller typed in explicitly are accepted — that's a deliberate
    -- act, not an automatic resolution.
    local resolvedViaPath = (name:sub(1, 1) ~= "/")
    if resolvedViaPath then
      --! #SEC (pentest, Sep 2026) — compared as the disk resolves it. On a
      --! Windows or macOS host "/TMP/x" is /tmp/x, so a PATH entry spelled
      --! that way ran a planted file. users.pathKey folds case and a
      --! trailing dot, the same key the ACL checks.
      local users = _G._TOS and _G._TOS.users
      local key = (users and users.pathKey) and users.pathKey(path) or path:lower()
      for _, p in ipairs(UNSAFE_PREFIXES) do
        if key:sub(1, #p) == p then
          return false, "Refusing to run " .. path .. " by name, because other "
            .. "users may write there: give its full path"
        end
      end
    end

    local source = fs().readFile(path)
    if not source then
      return false, "Cannot read: " .. path
    end

    -- Resolve session + caller's caps from the current process.
    local session  = ctx.session
    local parentCaps = ctx.caps
    local okU, usersmod = pcall(require, "kernel.users")
    if not session and okU and usersmod and usersmod.currentSession then
      session = usersmod.currentSession()
    end
    local okP, procMod = pcall(require, "kernel.process")
    if not parentCaps and okP and procMod and procMod.current then
      local cur = procMod.current()
      if cur and cur.caps then parentCaps = cur.caps end
    end

    local okS, sandbox = pcall(require, "kernel.sandbox")
    if not okS or not sandbox then
      return false, "Sandbox unavailable"
    end

    -- If we couldn't see a parent (kernel-context call, shell startup),
    -- grant the minimum set needed to run a typical OpenOS program. This
    -- is intentionally narrower than the previous unconditional grant.
    local caps = {}
    for k, v in pairs(parentCaps or { ["fs.read"] = true, ["compat.io"] = true }) do
      caps[k] = v
    end

    -- What it prints is seen where the caller's is, and it starts out where
    -- the caller stands.
    local opts = ctx.child and ctx.child() or {}
    opts.name, opts.session, opts.caps, opts.cwd = path, session, caps, ctx.cwd
    local progEnv = sandbox.build(opts)

    local fn, err = sandbox.load(source, "=" .. path, progEnv)
    if not fn then
      return false, "Compile error: " .. tostring(err)
    end
    local res = table.pack(pcall(fn, table.unpack(args, 1, args.n)))
    if sandbox.finish then sandbox.finish(progEnv) end
    -- A child that called os.exit ended, it did not fail: OpenOS's
    -- shell.execute answers true for exit(0)/exit(true).
    if not res[1] and sandbox.exitStatus then
      local code = sandbox.exitStatus(res[2])
      if code == true or code == 0 then return true end
      if code ~= nil then return false, "exited with status " .. tostring(code) end
    end
    return table.unpack(res, 1, res.n)
  end

  shell.parse = parse

  --- Get/set aliases.
  function shell.getAlias(name)
    return aliases[name]
  end

  function shell.setAlias(name, value)
    aliases[name] = value
  end

  --- For a loop: for name, command in shell.aliases() do.
  function shell.aliases()
    local result = {}
    for k, v in pairs(aliases) do result[k] = v end
    return pairs(result)
  end

  --- Get PATH directories.
  function shell.getPath()
    return env.read(nil, "PATH") or "/usr/bin:/bin"
  end

  function shell.setPath(path)
    env.setDefault("PATH", path)
  end

  return shell
end

-- What a caller outside any sandbox gets; sandbox.lua binds its own.
local shell = bind({})
shell._forProgram = bind
return shell
