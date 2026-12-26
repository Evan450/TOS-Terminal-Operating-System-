-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- Signed manifests, against real ed25519 and the real trust store.
--
-- Ports the automatable half of the SIGNED MANIFESTS round's emulator
-- checklist (TODO.txt, "Emulator checklist:" under that round): hand-edit
-- one byte of a signed manifest and confirm the refusal names tampering,
-- `pkg trust add` a key and confirm the package now reads trusted, and
-- `pkg trust require on` + an unsigned disk's refusal naming the setting
-- (with --allow-unsigned still working). The other bullets there --
-- timing verify-sig on a T1 vs a T3, confirming no 5-second watchdog
-- stall, and interop with a second machine -- are not a single boot's
-- worth of proof and stay manual.
--
-- kernel.pkgsign is fully covered off-box against a FAKE filesystem
-- (usr/lib/tests/test_pkg_signing.lua). What that cannot exercise is the
-- REAL kernel.ed25519 field arithmetic on this machine's actual Lua VM,
-- and a trust store written to and read back from a real filesystem.
--
--! SAFETY. addKey and setRequireSignature write the trust store, and this
--! used to let them write the OPERATOR'S, and put it back at the end. The key
--! it trusts is made from a secret anyone can read below, and verifying takes
--! seconds: a machine that stopped in between came up again trusting it. So
--! pkgsign gets a filesystem that keeps the store in the scratch folder, for
--! as long as the check takes. (test_selftest_trust.lua)
return function(t)
  local okS, pkgsign = pcall(require, "kernel.pkgsign")
  if not okS or type(pkgsign) ~= "table" then
    return t.skip("pkg signing", "kernel.pkgsign unavailable")
  end
  local okP, pkg = pcall(require, "kernel.pkg")
  local fs = _G._TOS and _G._TOS.fs
  if not fs then return t.skip("pkg signing", "no filesystem") end

  local okE, ed = pcall(require, "kernel.ed25519")
  if not okE or not ed or not ed.sign or not ed.publickey then
    return t.skip("pkg signing", "kernel.ed25519 unavailable")
  end

  local okSer, serialize = pcall(require, "kernel.serialize")
  if not okSer then return t.skip("pkg signing", "kernel.serialize unavailable") end
  -- Re-init with the REAL structured log module, never _G._TOS.log: that
  -- global is a one-arg convenience wrapper (kernel/init.lua: `function(src,
  -- msg) log.info(src, msg) end`), not the {info=,warn=,error=} table every
  -- kernel module (including pkgsign itself) expects to call .warn()/.error()
  -- on. Passing the wrapper here doesn't fail until loadTrust() actually
  -- hits its log.warn() branch, which is exactly what happened the first
  -- time this check ran on real hardware: "attempt to index a function
  -- value (upvalue 'log')".
  local okLog, kernelLog = pcall(require, "kernel.log")
  local realLog = okLog and kernelLog or nil

  local LABEL = "tos-selftest-probe"
  local STORE = "/etc/pkg_trust.cfg"        -- a local of kernel.pkgsign
  local scratch  = "/tmp/pkgsign-selftest-" .. tostring(math.floor(computer.uptime() * 100))
  local manifest = scratch .. "/package.lua"

  local aside = setmetatable({}, { __index = fs })
  for _, name in ipairs({ "exists", "readFile", "writeFile", "writeFileAtomic" }) do
    local f = fs[name]
    if f then aside[name] = function(p, ...) return f(p == STORE and scratch .. "/trust.cfg" or p, ...) end end
  end
  -- kernel.pkg gives pkgsign its own filesystem each time it asks about a
  -- signature, so it is init that is stood in for.
  local init = pkgsign.init
  pkgsign.init = function(d) return init({ fs = aside, serialize = d.serialize, log = d.log }) end
  pkgsign.init({ serialize = serialize, log = realLog })
  pkgsign.reloadTrust()

  local probe
  local ok, err = pcall(function()
    fs.makeDirectory(scratch)
    fs.writeFile(manifest, "return { name = 'selftest-probe', version = '1.0.0' }\n")

    -- A throwaway keypair, fixed so a re-run of this check is deterministic.
    -- It is never added to the trust store before the "unknown" assertion.
    local seed = string.rep("\7", 32)
    local pub = ed.publickey(seed)
    t.ok("ed25519 derives a public key on this machine", type(pub) == "string" and #pub == 32)

    local key, sigPath = pkgsign.signManifest(manifest, seed, { signer = "selftest" })
    probe = key
    t.ok("signManifest succeeds (" .. tostring(sigPath) .. ")", type(key) == "string")
    t.ok("a .sig file lands beside the manifest",
      fs.exists(pkgsign.sigPathFor(manifest)))

    local verdict = pkgsign.verifyManifest(manifest)
    t.eq("a real signature from an untrusted key verifies as unknown",
      "unknown", verdict.state)

    -- `pkg trust add`, on the real trust store, then confirm the SAME
    -- manifest now reads as trusted. This is the exact call the shell
    -- command makes -- pkgsign.addKey is what it's a thin wrapper over.
    local aok, aerr = pkgsign.addKey(LABEL, key)
    t.ok("trust add succeeds (" .. tostring(aerr) .. ")", aok and true or false)
    pkgsign.reloadTrust()
    local verdict2 = pkgsign.verifyManifest(manifest)
    t.eq("once trusted, the same bytes verify as trusted", "trusted", verdict2.state)
    t.eq("...under the label we just added", LABEL, verdict2.label)

    local rok = pkgsign.removeKey(LABEL)
    t.ok("trust remove succeeds", rok and true or false)
    pkgsign.reloadTrust()
    local verdict2b = pkgsign.verifyManifest(manifest)
    t.eq("removing the key drops it back to unknown", "unknown", verdict2b.state)

    -- THE TAMPER CHECK. One byte, hand-edited, on a disk whose signature
    -- covers exactly this file. There is no override for this state --
    -- unlike "unsigned", it must never be reachable via a flag.
    local body = fs.readFile(manifest)
    fs.writeFile(manifest, (body:gsub("selftest%-probe", "tampered!!!!!")))
    local verdict3 = pkgsign.verifyManifest(manifest)
    t.eq("a hand-edited manifest is INVALID, not unsigned and not silently accepted",
      "invalid", verdict3.state)
    t.ok("...and the reason says so",
      type(verdict3.reason) == "string" and #verdict3.reason > 0)

    -- THE REQUIRE-SIGNATURE GATE, via pkg._signGate -- the exact function
    -- pkg.install calls, exercised without installing anything. Restore
    -- the manifest to something that reads as clean unsigned first.
    if okP and pkg and pkg._signGate then
      local unsigned = scratch .. "/unsigned.lua"
      fs.writeFile(unsigned, "return { name = 'unsigned-probe', version = '1.0.0' }\n")

      pkgsign.setRequireSignature(true)
      local v4, refusal4 = pkg._signGate(unsigned, {})
      t.eq("require=on: an unsigned manifest is refused", "unsigned", v4.state)
      t.ok("...and the refusal names the require-signature setting",
        type(refusal4) == "string" and refusal4:find("require signatures", 1, true) ~= nil)

      local v5, refusal5 = pkg._signGate(unsigned, { allowUnsigned = true })
      t.eq("--allow-unsigned still reads as unsigned...", "unsigned", v5.state)
      t.eq("...but is NOT refused", nil, refusal5)

      pkgsign.setRequireSignature(false)
      local _, refusal6 = pkg._signGate(unsigned, {})
      t.eq("require=off: the same unsigned manifest passes through", nil, refusal6)
    else
      t.skip("require-signature gate", "kernel.pkg._signGate unavailable")
    end
  end)

  -- Back to the machine's own store, even if an assertion above threw
  -- partway through.
  pkgsign.init = init
  init({ fs = fs, serialize = serialize, log = realLog })
  pkgsign.reloadTrust()
  pcall(function()
    for _, p in ipairs({ manifest, pkgsign.sigPathFor(manifest), scratch .. "/unsigned.lua", scratch .. "/trust.cfg" }) do
      if p and fs.exists(p) then fs.remove(p) end
    end
    if fs.exists(scratch) then fs.remove(scratch) end
  end)
  t.eq("the probe key is not one this machine trusts", nil, probe and pkgsign.labelForKey(probe))
  if not ok then t.ok("pkg signing check body: " .. tostring(err), false) end
end
