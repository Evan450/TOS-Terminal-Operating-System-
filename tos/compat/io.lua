-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS OpenOS Compatibility - io Library
-- Provides standard Lua io interface backed by TOS kernel.fs and term

-- Deferred filesystem accessor. Resolves to securefs (permission-checked)
-- when available, so io.open() honors ACLs for non-root users.
local function fs()
  return (_G._TOS and _G._TOS.securefs) or require("kernel.securefs")
end
local buffer = require("compat.buffer")
local term = require("compat.term")

local io = {}

---------------------------------------------------------------------------
-- Internal: wrap an fs file handle into a stream for buffer.new
---------------------------------------------------------------------------
local function wrapFsHandle(handle, mode)
  local stream = {}
  local isRead = mode:find("r") ~= nil
  local isWrite = mode:find("[wa]") ~= nil

  if isRead then
    function stream:read(n)
      return handle:read(n)
    end
  end

  if isWrite then
    function stream:write(data)
      return handle:write(data)
    end
  end

  function stream:close()
    return handle:close()
  end

  function stream:seek(whence, offset)
    if handle.seek then
      return handle:seek(whence, offset)
    end
    return nil, "not seekable"
  end

  return buffer.new(mode, stream)
end

---------------------------------------------------------------------------
-- io.open(path, mode) -> file handle or nil, error
---------------------------------------------------------------------------
function io.open(path, mode)
  mode = mode or "r"
  local handle, err = fs().open(path, mode)
  if not handle then
    return nil, err or ("cannot open " .. path)
  end
  return wrapFsHandle(handle, mode)
end

---------------------------------------------------------------------------
-- Stdout / stderr streams backed by term.write
---------------------------------------------------------------------------
local function makeTermOutput()
  local stream = {}
  function stream:write(data) term.write(data, true) end
  function stream:close() end
  return buffer.new("w", stream)
end

local function makeTermInput()
  local stream = {}
  function stream:read() return term.read() end   -- its newline comes with it
  function stream:close() end
  return buffer.new("r", stream)
end

io.stdout = makeTermOutput()
io.stderr = makeTermOutput()
io.stdin  = makeTermInput()

--! #SEC (AUDIT 5, H-05) — THE DEFAULT STREAMS ARE PER PROCESS, not one
--! pair for the machine. They used to be two module upvalues, and
--! sandbox.lua's isolatedModule() isolates a module's TABLE while handing
--! out the ORIGINAL closures -- so every sandbox on the box shared these.
--! One program calling io.output(f) redirected EVERY other program's
--! io.write into its own file, and io.input(f) fed them its own bytes;
--! safeClose made it worse by closing whatever the previous holder had
--! open. Reproduced with two sandbox.build() envs: B's io.write landed in
--! A's sink.
--!
--! Keyed on the PROCESS TABLE rather than the pid, for two reasons: pids
--! are reused once a process is reaped (see the #SEC M-11 generation
--! counter in kernel/process.lua), so a pid key would hand a dead
--! program's redirections to whoever claims that number next; and a weak
--! key lets the record die with the process instead of leaking one entry
--! per program ever run.
--!
--! No process context -- kernel code, early boot, the off-box suite --
--! falls back to a shared pair, which is exactly the old behaviour and is
--! the same convention screen.callerSeat() uses for an unresolvable seat.
--! (test_compat_io_per_process.lua)
local sharedDefaults = { input = io.stdin, output = io.stdout }
local perProcess = setmetatable({}, { __mode = "k" })

local function defaults()
  local okP, proc = pcall(require, "kernel.process")
  if not okP or type(proc) ~= "table" or type(proc.current) ~= "function" then
    return sharedDefaults
  end
  local okC, p = pcall(proc.current)
  if not okC or type(p) ~= "table" then return sharedDefaults end
  local rec = perProcess[p]
  if not rec then
    -- A new process starts on the terminal, as it always did. It does NOT
    -- inherit the parent's redirection: proc.spawn already carries
    -- stdin/stdout/stderr for callers that want that, and silently handing
    -- a child someone else's open file is the bug above in miniature.
    rec = { input = sharedDefaults.input, output = sharedDefaults.output }
    perProcess[p] = rec
  end
  return rec
end

---------------------------------------------------------------------------
-- io.input / io.output - get or set default streams
---------------------------------------------------------------------------
-- #SEC H32 — close the previous default stream before swapping it out.
-- The old implementation just reassigned the local, leaking the underlying
-- filesystem handle each time. OC has a tight fd ceiling per FS proxy, so
-- a loop of io.input("x"); io.input("y") would exhaust handles fast.
-- We skip closing the built-in stdin/stdout/stderr handles since those
-- are terminal-backed and the close is a no-op (or worse, marks them
-- dead for the rest of the session).
local function safeClose(stream)
  if not stream then return end
  if stream == io.stdin or stream == io.stdout or stream == io.stderr then
    return  -- never close the well-known terminals
  end
  if type(stream) == "table" and type(stream.close) == "function" then
    pcall(stream.close, stream)
  end
end

function io.input(file)
  local D = defaults()
  if file then
    if type(file) == "string" then
      local f, err = io.open(file, "r")
      if not f then error(err, 2) end
      safeClose(D.input)
      D.input = f
    else
      if file ~= D.input then safeClose(D.input) end
      D.input = file
    end
  end
  return D.input
end

function io.output(file)
  local D = defaults()
  if file then
    if type(file) == "string" then
      local f, err = io.open(file, "w")
      if not f then error(err, 2) end
      safeClose(D.output)
      D.output = f
    else
      if file ~= D.output then safeClose(D.output) end
      D.output = file
    end
  end
  return D.output
end

---------------------------------------------------------------------------
-- io.read(...) - read from default input
---------------------------------------------------------------------------
function io.read(...)
  local D = defaults()
  return D.input:read(...)
end

---------------------------------------------------------------------------
-- io.write(...) - write to default output
---------------------------------------------------------------------------
function io.write(...)
  local D = defaults()
  return D.output:write(...)
end

---------------------------------------------------------------------------
-- io.lines(path, ...) - iterate a file by the formats given (lines without
-- any), or the default input by lines
---------------------------------------------------------------------------
function io.lines(path, ...)
  local D = defaults()
  if path then
    local want = table.pack(...)
    local f, err = io.open(path, "r")
    if not f then error(err, 2) end
    local closed = false
    -- #SEC H32 — attach a finalizer so an abandoned iterator (program
    -- breaks out of `for line in io.lines(p)` early) still releases the
    -- underlying fd. Lua 5.3 honours __gc on tables; the iterator's own
    -- closure is unreachable so __close (5.4) isn't useful here, but a
    -- container table with __gc works for both.
    local guard = setmetatable({}, { __gc = function()
      if not closed then pcall(function() f:close() end) closed = true end
    end })
    local iter = function()
      if closed then return nil end
      -- #SEC L — close the fd eagerly on EOF *or* a read error, instead of
      -- leaving an errored handle to the non-deterministic __gc finalizer
      -- (the fragile path). The guard's __gc remains a backstop for the
      -- early-break case (program leaves the for-loop before EOF).
      local r = table.pack(pcall(f.read, f, table.unpack(want, 1, want.n)))
      if not r[1] or r[2] == nil then
        pcall(function() f:close() end)
        closed = true
        -- A file that could not be read is not one that ended.
        if not r[1] then error(r[2], 3) end
        if r[3] ~= nil then error(r[3], 3) end
        return nil
      end
      return table.unpack(r, 2, r.n)
    end
    -- Keep `guard` alive as long as `iter` is reachable.
    local refKeeper = { iter = iter, guard = guard }
    return function() local _ = refKeeper; return iter() end
  else
    return D.input:lines()
  end
end

---------------------------------------------------------------------------
-- io.close(file) - close a file, or default output
---------------------------------------------------------------------------
function io.close(file)
  local D = defaults()
  if file then
    return file:close()
  else
    return D.output:close()
  end
end

---------------------------------------------------------------------------
-- io.flush() - flush default output
---------------------------------------------------------------------------
function io.flush()
  local D = defaults()
  if D.output.flush then
    D.output:flush()
  end
end

---------------------------------------------------------------------------
-- io.tmpfile() - not supported on OC, return nil
---------------------------------------------------------------------------
function io.tmpfile()
  return nil, "tmpfile not supported"
end

---------------------------------------------------------------------------
-- io.type(obj) - check if obj is a file handle
---------------------------------------------------------------------------
function io.type(obj)
  if type(obj) ~= "table" then return nil end
  if obj.closed then return "closed file" end
  if obj.read or obj.write then return "file" end
  return nil
end

---------------------------------------------------------------------------
-- io.popen - not supported
---------------------------------------------------------------------------
function io.popen()
  return nil, "popen not supported"
end

return io
