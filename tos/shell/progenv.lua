-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - Program environment builder                 ║
-- ║                                                            ║
-- ║  `makeProgramEnv` used to live inside shell/panels/init.lua ║
-- ║  as a closure. It is one of the seventeen deps the command  ║
-- ║  registry takes, and the CLI needs exactly the same builder ║
-- ║  — so leaving it there would have meant either loading the  ║
-- ║  whole panels TUI to reach it, or writing a second one.     ║
-- ║  A second sandbox-env builder is the last thing this        ║
-- ║  codebase should have: it is a security surface, and two    ║
-- ║  copies drift.                                              ║
-- ║                                                            ║
-- ║  Behaviour is byte-for-byte what panels/init.lua did,       ║
-- ║  including the no-sandbox fallback — that path exists for   ║
-- ║  early boot and for a machine whose kernel.sandbox failed   ║
-- ║  to load, and narrowing it here would change what a         ║
-- ║  recovery shell can run.                                   ║
-- ╚══════════════════════════════════════════════════════════╝

local M = {}

--- Load a program into an environment the builder made, with time slices
--- (kernel.instrument) where kernel.sandbox is there to give them.
function M.load(src, name, env)
  local ok, sb = pcall(require, "kernel.sandbox")
  if ok and type(sb) == "table" and sb.load then return sb.load(src, name, env) end
  return load(src, name, "t", env)
end

--- Build a makeProgramEnv(opts) bound to shell state `S`.
-- @param S  shell state; only S.cwd and S.U are read, and both are read
--           at CALL time so a `cd` between program runs is honoured.
function M.builder(S)
  local sandboxMod = nil
  local function getSandbox()
    if sandboxMod == nil then
      local ok, mod = pcall(require, "kernel.sandbox")
      sandboxMod = ok and mod or false
    end
    return sandboxMod or nil
  end

  return function(opts)
    opts = opts or {}
    local sb = getSandbox()
    if not sb then
      -- No kernel.sandbox: hand back a bare, pure-Lua environment. No
      -- component, no computer, no fs — a program gets arithmetic and
      -- its own stdout, which is the correct amount of authority to
      -- grant when the thing that enforces authority did not load.
      --! #SEC (pentest, Sep 2026) — and its OWN copies of math/string/table,
      --! with no getmetatable. This handed over the real libraries and the
      --! real getmetatable, so getmetatable("").__index was the VM-wide
      --! string library: `string.format = f` ran f inside the kernel on its
      --! next log line. It is also the path taken when kernel.sandbox fails
      --! to load -- which on a 192 KB box can simply be memory -- and the
      --! failure is cached for the life of the shell.
      local function copy(t) local c = {}; for k, v in pairs(t) do c[k] = v end; return c end
      local env = {
        assert = assert, error = error, pcall = pcall, xpcall = xpcall,
        type = type, tostring = tostring, tonumber = tonumber,
        pairs = pairs, ipairs = ipairs, next = next, select = select,
        setmetatable = setmetatable,
        math = copy(math), string = copy(string), table = copy(table),
        print = opts.stdout or print,
      }
      env._G = env
      return env
    end
    local caps = {
      ["fs.read"]   = true,
      ["fs.write"]  = true,
      ["compat.io"] = true,
    }
    if opts.caps then
      for k, v in pairs(opts.caps) do caps[k] = v end
    end
    return sb.build{
      name    = opts.name or "shell:program",
      pkgName = opts.pkgName,   -- set only for a file a package installed
      cwd     = S.cwd,
      session = (S.U and S.U.currentSession and S.U.currentSession()) or nil,
      caps    = caps,
      stdout  = opts.stdout,
      beforeRead = opts.beforeRead,
    }
  end
end

return M
