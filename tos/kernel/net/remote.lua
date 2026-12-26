-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════╗
-- ║  TOS Network - Remote Shell          ║
-- ║  Execute commands on TRUSTED peers   ║
-- ╚══════════════════════════════════════╝
-- Allows TRUSTED peers to send Lua commands for execution.
-- Commands run in a sandboxed environment with a captured
-- print() function so output can be returned to the caller.

local computer = require("computer")

local remote = {}

-- Protocol type constants (to be registered in protocol.lua)
local REMOTE_EXEC = "remote_exec"
local REMOTE_RES  = "remote_res"

-- Timeout for waiting on a response (seconds)
local TIMEOUT = 30

-- Upper bound on command size we'll accept or send. Parsing a huge string
-- under load() is itself a DoS vector, so cap it conservatively.
local CMD_LIMIT = 8192

-- Minimum free memory (bytes) required to enter sandbox execution. If the
-- host is under pressure we refuse to load and run attacker-supplied code.
local MIN_FREE_MEM = 32 * 1024

-- What a command may take, in seconds and in memory left over, before it is
-- ended (exec below). The whole machine waits for it, and OpenComputers ends
-- a machine's work after 5 seconds.
local MAX_TIME  = 2
local FREE_KEPT = 16 * 1024

-- Module references (set during init)
local net      = nil
local fs       = nil
local trustMgr = nil
local log      = nil
local event    = nil

-- #SEC L — runtime enable switch. The REMOTE_EXEC handler is registered
-- once at boot and stays registered, so the rshd rc service's stop() must
-- have a real way to make incoming exec requests be ignored — otherwise
-- "service stop rshd" gives a false sense of having disabled remote
-- command execution while packets are still handled. handleExec consults
-- this flag; the rshd service toggles it via remote.setEnabled().
--
-- #SEC — default DISABLED (fail-closed). The handler must not honor exec
-- requests until the rshd service explicitly starts and calls
-- setEnabled(true). Previously this defaulted to true, so remote code
-- execution was armed by boot init even on a machine whose operator never
-- ran (or deliberately removed) rshd — the only thing that ever turned it
-- off was `service stop rshd`. Now enablement tracks the service lifecycle:
-- no rshd running ⇒ no remote exec. (Requests still also require a TRUSTED,
-- challenge-verified peer regardless of this flag.)
local enabled = false
function remote.setEnabled(v) enabled = v and true or false end
function remote.isEnabled() return enabled end

local protocol = nil
local parts    = nil

-- ============================================================
-- Initialization
-- ============================================================

function remote.init(modules)
  net      = modules.net
  fs       = modules.fs
  trustMgr = modules.trust
  log      = modules.log
  event    = modules.event

  protocol = require("kernel.net.protocol")
  parts    = require("kernel.net.parts")

  -- Register handler for incoming remote_exec packets
  if net then
    net.on(REMOTE_EXEC, function(packet, fromAddr)
      remote.handleExec(packet, fromAddr)
    end)
  end

  if log then
    log.info("remote", "Remote shell module initialized")
  end

  return true
end

-- ============================================================
-- Execute a command on a remote peer
-- ============================================================

--- Send a Lua command to a TRUSTED peer and wait for the result.
-- @param address string: Remote peer's modem address
-- @param command string: Lua code to execute on the remote machine
-- @return string, number: Output string and exit code, or nil + error
function remote.execute(address, command)
  if not net then return nil, "Network not available" end
  if not protocol then return nil, "Protocol not loaded" end

  -- Verify peer is TRUSTED
  local level = trustMgr.getLevel(address)
  if level < trustMgr.LEVEL.TRUSTED then
    return nil, "Peer is not TRUSTED"
  end

  -- #SEC — Challenge-response binds trust to possession of the
  -- shared secret, not just the modem address. Without this a
  -- physically-relocated trusted modem (or any node that learned
  -- a trusted address through a side channel) could ask us to
  -- run arbitrary code. The first verification per peer pays a
  -- round-trip; subsequent calls hit the 60s positive cache.
  if net.verifyPeer then
    local vOk, vErr = net.verifyPeer(address)
    if not vOk then
      return nil, "Peer verification failed: " .. tostring(vErr)
    end
  end

  if not command or command == "" then
    return nil, "No command specified"
  end

  if type(command) ~= "string" then
    return nil, "Command must be a string"
  end

  if #command > CMD_LIMIT then
    return nil, "Command too large (max " .. CMD_LIMIT .. " bytes)"
  end

  -- Register response listener BEFORE sending. parts.once does the
  -- peer-address filter and one-shot de-dup so late duplicates from
  -- retransmits — or a malicious peer flooding responses — can't
  -- overwrite the captured output after we've already returned.
  local req      = parts.newRequest()
  local received = false
  local output   = nil
  local exitCode = nil

  local listeners = {
    { type = REMOTE_RES,
      id   = parts.once(net, address, REMOTE_RES, "output", req, function(payload)
        output   = type(payload.output) == "string" and payload.output or ""
        exitCode = type(payload.exitCode) == "number" and payload.exitCode or 0
        received = true
      end) },
  }

  -- Build and send remote_exec packet
  local pkt = protocol.makePacket(REMOTE_EXEC, {
    cmd = command,
    req = req,
  }, { to = address })

  local ok, sendErr = net.send(address, pkt)
  if not ok then
    net.offAll(listeners)
    return nil, "Send failed: " .. tostring(sendErr)
  end

  if log then
    log.info("remote", "Sent command to " .. address:sub(1, 8) ..
      "...: " .. command:sub(1, 40))
  end

  net.waitFor(function() return received end, TIMEOUT)
  net.offAll(listeners)

  if not received then
    return nil, "Timeout waiting for response"
  end

  return output, exitCode
end

-- ============================================================
-- Handle incoming remote_exec from a remote peer
-- ============================================================

local exec

--- Process an incoming remote execution request.
-- @param packet table: The deserialized remote_exec packet
-- @param fromAddr string: The sender's modem address
function remote.handleExec(packet, fromAddr)
  if not net or not protocol then return end
  if not enabled then return end  -- #SEC L — rshd stopped: ignore exec requests

  -- Trust check: must be TRUSTED
  local level = trustMgr.getLevel(fromAddr)
  if level < trustMgr.LEVEL.TRUSTED then
    if log then
      log.warn("remote", "Remote exec denied from non-trusted peer: " ..
        fromAddr:sub(1, 8) .. "...")
    end
    -- Don't respond to untrusted peers (avoid information leak)
    return
  end

  -- #SEC — Verify the sender via challenge-response BEFORE running
  -- their code. Without this an attacker with a relocated trusted
  -- modem could send REMOTE_EXEC and we'd execute it (the trust
  -- check above only proves the modem address is in our trust
  -- table, not that the modem is in genuine hands). The 60s
  -- positive cache means a back-to-back stream of commands from
  -- the same peer pays one round-trip.
  net.whenVerified(fromAddr, function(vOk, vErr)
    if vOk and enabled then return exec(packet, fromAddr) end
    if not vOk and log then
      log.warn("remote", "Refusing remote exec from " ..
        fromAddr:sub(1, 8) .. ": " .. tostring(vErr))
    end
  end)
end

-- What handleExec let through.
exec = function(packet, fromAddr)
  local payload = type(packet.payload) == "table" and packet.payload or {}
  local cmd = payload.cmd
  local function reply(output, exitCode)
    return parts.send(net, fromAddr, REMOTE_RES,
      { output = output, exitCode = exitCode }, "output", payload.req)
  end

  if type(cmd) ~= "string" or cmd == "" then
    reply("Error: no command provided", 1)
    return
  end

  -- Refuse oversized commands outright: a big attacker-controlled string
  -- fed straight into load() is a parser-side DoS vector.
  if #cmd > CMD_LIMIT then
    if log then
      log.warn("remote", "Oversized remote cmd from " ..
        fromAddr:sub(1, 8) .. "... (" .. #cmd .. " bytes)")
    end
    reply("Error: command too large (max " .. CMD_LIMIT .. " bytes)", 1)
    return
  end

  -- Memory-pressure gate: refuse to execute attacker code when the host is
  -- already low on memory. Better to bail early than OOM the kernel.
  local freeMemory = require("kernel.hal").freeMemory     -- garbage is not in use
  if freeMemory(MIN_FREE_MEM) < MIN_FREE_MEM then
    if log then
      log.warn("remote", "Refusing remote exec: low memory")
    end
    reply("Error: host low on memory, retry later", 1)
    return
  end

  if log then
    log.info("remote", "Executing remote command from " ..
      fromAddr:sub(1, 8) .. "...: " .. cmd:sub(1, 60))
  end

  -- Build a sandboxed environment with captured output
  local outputLines = {}
  local outputSize = 0
  local OUTPUT_LIMIT = 5120
  local CUT = "... (output truncated)"
  local cut = false

  -- Shallow-copy shared libraries so the sandbox cannot poison the host.
  -- `deny` lets us drop entries we don't want inside the sandbox (string.dump
  -- can exfiltrate bytecode).
  --! ("").dump still reaches the real one, and on OpenComputers that cannot
  --! be helped: machine.lua answers getmetatable(<string>) with nil and has
  --! no debug.setmetatable, so nothing in TOS can touch the string metatable,
  --! and it is one table for the whole machine anyway. What makes that safe
  --! is that this env has no `load` to feed bytecode to and that dumping can
  --! only reach TOS's own published functions. Keep `load` out.
  --! (test_remote_env.lua)
  local function copyLib(lib, deny)
    local c = {}
    for k, v in pairs(lib) do
      if not (deny and deny[k]) then c[k] = v end
    end
    return c
  end

  local sandbox = {
    print = function(...)
      if cut then return end
      local parts = {}
      for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring((select(i, ...)))
      end
      local line = table.concat(parts, "\t")
      -- Truncate lines that alone would blow the budget so a single call
      -- like print(string.rep("x", 1e6)) can't bypass OUTPUT_LIMIT.
      local remaining = OUTPUT_LIMIT - outputSize
      if #line > remaining then line, cut = line:sub(1, math.max(0, remaining)), true end
      outputSize = outputSize + #line + 1
      outputLines[#outputLines + 1] = line
    end,
    tostring = tostring,
    tonumber = tonumber,
    type     = type,
    pairs    = pairs,
    ipairs   = ipairs,
    select   = select,
    pcall    = pcall,
    xpcall   = xpcall,
    error    = error,
    assert   = assert,
    unpack   = table.unpack or unpack,
    table    = copyLib(table),
    string   = copyLib(string, { dump = true }),
    math     = copyLib(math),
    os       = { clock = os.clock, time = os.time, date = os.date },
    computer = {
      uptime      = computer.uptime,
      freeMemory  = computer.freeMemory,
      totalMemory = computer.totalMemory,
    },
  }

  -- Provide restricted fs access: only /public/ is readable
  if fs then
    sandbox.fs = {
      exists = function(path)
        path = fs.normalize(path)
        if path == "/public" or path:sub(1, 8) == "/public/" then return fs.exists(path) end
        return false
      end,
      list = function(path)
        path = fs.normalize(path)
        if path == "/public" or path:sub(1, 8) == "/public/" then return fs.list(path) end
        return {}
      end,
      isDirectory = function(path)
        path = fs.normalize(path)
        if path == "/public" or path:sub(1, 8) == "/public/" then return fs.isDirectory(path) end
        return false
      end,
      readFile = function(path)
        path = fs.normalize(path)
        if path == "/public" or path:sub(1, 8) == "/public/" then return fs.readFile(path) end
        return nil, "Access denied: only /public/ is accessible remotely"
      end,
    }
  end

  -- Load and execute the command in the sandbox
  --! The limit is not debug.sethook, which OpenComputers keeps for itself:
  --! until 2026-12-25 it was built on that, so no real machine had one. A
  --! countdown in every loop and function of the command asks `turn` now and
  --! then (kernel.instrument). Once it has raised, the countdown stays run
  --! out, so the next loop raises too and a pcall gains the command nothing.
  --! What cannot be given countdowns is not run at all.
  local since = computer.uptime()
  local function turn()
    if computer.uptime() - since > MAX_TIME then
      error("ended: a remote command has " .. MAX_TIME .. " seconds", 0)
    elseif freeMemory(FREE_KEPT) < FREE_KEPT then
      error("ended: this machine is almost out of memory", 0)
    end
  end
  local fn, loadErr = require("kernel.instrument").load(cmd, "=remote", sandbox, turn, true)
  if fn and loadErr ~= true then        -- true: it has its countdowns
    fn, loadErr = nil, "it cannot be given a time limit here; make it smaller"
  end
  local exitCode = 0
  local function failed(what, err)
    err = tostring(err)
    if #err > 1000 then err = err:sub(1, 1000) .. CUT end
    return what .. err
  end

  if not fn then
    outputLines[#outputLines + 1] = failed("Load error: ", loadErr)
    exitCode = 1
  else
    local execOk, execErr = pcall(fn)

    --! The print above stops at OUTPUT_LIMIT, so a check of the finished
    --! text's length never saw a cut, and 900 lines came back as 581 with
    --! nothing to say so.
    if cut then outputLines[#outputLines + 1] = CUT end
    if not execOk then
      outputLines[#outputLines + 1] = failed("Runtime error: ", execErr)
      exitCode = 1
    end
  end

  local output = table.concat(outputLines, "\n")

  if log then
    log.info("remote", "Command finished (exit=" .. exitCode ..
      ", output=" .. #output .. " bytes)")
  end

  -- Send the result back. An older peer takes one packet: the start of it.
  local ok, err = reply(output, exitCode)
  if not ok and err == "Packet too large" then
    ok, err = reply(output:sub(1, 2000) .. "\n" .. CUT, exitCode)
  end
  if not ok and log then
    log.warn("remote", "Failed to send result: " .. tostring(err))
  end
end

-- Export type constants for external use
remote.TYPE_EXEC = REMOTE_EXEC
remote.TYPE_RES  = REMOTE_RES

-- #MEM — lazy self-initialization. Mirrors kernel.net.transfer: the kernel
-- no longer initializes this module at boot; it loads on demand (first
-- inbound REMOTE_EXEC via net's dispatch, or an outbound rsh) and wires
-- itself from the live _TOS handles. The rshd service records its arm
-- state in net; apply it here so a daemon started before this module
-- loaded still governs it. Fail-closed: no recorded arm ⇒ disabled, the
-- same default the module ships with. Off-box tests keep explicit init().
do
  local T = rawget(_G, "_TOS")
  if T and T.net and not net then
    local okI = pcall(remote.init, {
      net   = T.net,
      fs    = T.fs,
      trust = T.net.getTrust and T.net.getTrust() or nil,
      log   = T.logObj,
      event = T.event,
    })
    if okI and T.net.getServiceArm and T.net.getServiceArm("rshd") then
      remote.setEnabled(true)
    end
  end
end

return remote
