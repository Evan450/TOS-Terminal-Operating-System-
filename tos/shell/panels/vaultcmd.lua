-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════════╗
-- ║  TOS Shell - the `vault` command                         ║
-- ║                                                          ║
-- ║  Locks files, and a tape, with a passphrase              ║
-- ║  (kernel/vault.lua). In commands/core.lua until          ║
-- ║  2026-12-25; the minimal system has no kernel/vault.lua, ║
-- ║  so it carried the command for nothing.                  ║
-- ╚══════════════════════════════════════════════════════════╝

--   vault encrypt [-f] <src> <dst> [passphrase | -]     encrypt a file
--   vault decrypt [-f] <src> <dst> [passphrase | -]     decrypt a file
--   vault encrypt-in-place <file> [passphrase | -]      the file itself
--   vault decrypt-in-place <file> [passphrase | -]
--   vault info <file>                                   look, without decrypting
--   vault tape encrypt|decrypt [passphrase | -]         the tape in the drive

return function(S, helpers, args, o, rp, deps, shared)
  local T, promptInput = S.T, deps.promptInput
  local cannotRead, mayWriteResult = shared.cannotRead, shared.mayWriteResult

  local okV, vmod = helpers.requireRoomy(S, "kernel.vault", "core")
  if not okV or not vmod then o(helpers.loadFailure("vault", vmod), T.error); return end
  local sub = args[1]

  -- Resolve the calling session for ACL-aware reads/writes.
  local sess = helpers.sessionOf(S)  -- #SEC CR-9 — seat-bound principal
  local secfs = _G._TOS and _G._TOS.securefs

  -- #SEC M-8 — fail CLOSED. The old fallbacks dropped to the raw fs
  -- (F.readFile/F.writeFile), which performs NO ACL check, whenever
  -- securefs was absent — so on a degraded boot `vault` could read/write
  -- any path regardless of the caller's tier. Without securefs there is
  -- no enforcement authority, so we refuse rather than bypass it.
  local function readBytes(path)
    if secfs and secfs.readFile then return secfs.readFile(path, sess) end
    return nil, "securefs unavailable (refusing unchecked read)"
  end
  local function writeBytes(path, data)
    if secfs and secfs.writeFile then return secfs.writeFile(path, data, sess) end
    return false, "securefs unavailable (refusing unchecked write)"
  end

  --! A passphrase typed as an argument stays in this seat's command
  --! history (`history`, the up arrow) -- the finding closed for tape-auth
  --! and `pkg trust key`. Leave it off, or give "-", and it is asked for
  --! without echo: twice when it is being SET (encrypting), because a
  --! typo nobody saw would lock the data for good. A typed one still works
  --! for scripts, and says what it costs. (test_vault_prompt.lua)
  local function passphraseFor(given, setting)
    if given ~= nil and given ~= "-" then
      o("Note: a typed passphrase stays in this seat's command history;", T.dim)
      o("leave it off, or use -, to be asked for it instead.", T.dim)
      return given
    end
    if not promptInput then
      o("Cannot ask for a passphrase here: give it as the last argument.", T.error)
      return nil
    end
    local a = promptInput("Passphrase: ", 256, true)
    if not a or a == "" then o("Cancelled.", T.dim); return nil end
    if setting then
      local b = promptInput("Again, to confirm: ", 256, true)
      if b ~= a then
        o(b and "The two did not match; nothing was changed." or "Cancelled.", T.error)
        return nil
      end
    end
    return a
  end

  -- Without a Tier 2 data card this is XOR. Asking for encryption and
  -- getting that has to be said, not left to three letters.
  local function warnWeak(info)
    if tostring(info and info.algo) ~= "xor" then return end
    o("No Tier 2 data card here, so this is only scrambled: it hides the", T.warning)
    o("contents from a glance, not from anyone who tries.", T.warning)
  end

  if sub == "encrypt" or sub == "decrypt" then
    -- Anywhere on the line: taken for the passphrase, it would lock the
    -- file with "-f".
    local force
    for i = #args, 2, -1 do
      if args[i] == "-f" or args[i] == "--force" then force = true; table.remove(args, i) end
    end
    local src, dst = args[2], args[3]
    if not src or not dst then
      o("Usage: vault " .. sub .. " [-f] <src> <dst> [passphrase | -]", T.dim); return
    end
    local data = readBytes(rp(src))
    if not data then cannotRead(src, rp(src), nil, o); return end
    if sub == "decrypt" and not vmod.isEncrypted(data) then
      o("Source is not a TOS vault blob.", T.warning); return
    end
    if not mayWriteResult(rp(src), rp(dst), force, o) then return end
    local passphrase = passphraseFor(args[4], sub == "encrypt")
    if not passphrase then return end
    local out, info
    if sub == "encrypt" then
      out, info = vmod.encrypt(data, passphrase)
    else
      out, info = vmod.decrypt(data, passphrase)
    end
    if not out then o("Failed: " .. tostring(info), T.error); return end
    local write = force and secfs and secfs.writeFileAtomic
    local wOk, wErr
    if write then wOk, wErr = write(rp(dst), out, sess) else wOk, wErr = writeBytes(rp(dst), out) end
    if not wOk then o("Write failed: " .. tostring(wErr), T.error); return end
    o(string.format("%s %d -> %d bytes (algo=%s)",
      sub == "encrypt" and "Encrypted" or "Decrypted",
      #data, #out, tostring(info.algo)), T.highlight)
    if sub == "encrypt" then warnWeak(info) end

  elseif sub == "encrypt-in-place" or sub == "decrypt-in-place" then
    local file = args[2]
    if not file then
      o("Usage: vault " .. sub .. " <file> [passphrase | -]", T.dim); return
    end
    local path = rp(file)
    local data = readBytes(path)
    if not data then cannotRead(file, path, nil, o); return end
    local encrypting = sub:sub(1, 7) == "encrypt"
    if encrypting and vmod.isEncrypted(data) then
      o("Already encrypted — refusing to double-encrypt.", T.warning); return
    elseif not encrypting and not vmod.isEncrypted(data) then
      o("Not a vault blob — nothing to decrypt.", T.warning); return
    end
    local passphrase = passphraseFor(args[3], encrypting)
    if not passphrase then return end
    local out, info
    if encrypting then
      out, info = vmod.encrypt(data, passphrase)
    else
      out, info = vmod.decrypt(data, passphrase)
    end
    if not out then o("Failed: " .. tostring(info), T.error); return end
    --! IN PLACE WITHOUT A WINDOW TO LOSE THE FILE. writeFile opens with
    --! truncation, so a write that ran out of room left neither the old
    --! file nor a whole new one, and the plaintext lived only in this
    --! command's memory. Encrypting grows a file by ~130 bytes: on a disk
    --! with less free than that, the file was destroyed. Now, with room
    --! for a whole second copy, the write is atomic (temp, then rename);
    --! with room only once the old file is gone, it is in place as before
    --! (truncation frees the old bytes first, so that cannot run short);
    --! with neither, nothing is touched. (test_vault_in_place.lua)
    local free = secfs and secfs.spaceFree and tonumber((secfs.spaceFree(path)))
    local wOk, wErr
    if free and free >= #out + 1024 and secfs.writeFileAtomic then
      wOk, wErr = secfs.writeFileAtomic(path, out, sess)
    elseif free and free + #data < #out then
      o(string.format("Not enough room to write it back: %d bytes short. Nothing was changed.",
        #out - free - #data), T.error)
      return
    else
      wOk, wErr = writeBytes(path, out)
    end
    -- fs.writeFile's reason already starts "Write failed: ".
    if not wOk then
      o("Write failed: " .. tostring(wErr):gsub("^Write failed: ", ""), T.error)
      return
    end
    o(string.format("%s in place: %d -> %d bytes (algo=%s)",
      encrypting and "Encrypted" or "Decrypted",
      #data, #out, tostring(info and info.algo)), T.highlight)
    if encrypting then warnWeak(info) end

  elseif sub == "info" then
    local file = args[2]
    if not file then o("Usage: vault info <file>", T.dim); return end
    local data = readBytes(rp(file))
    if not data then cannotRead(file, rp(file), nil, o); return end
    if not vmod.isEncrypted(data) then
      o("Not a vault blob (no TVAULT1 magic).", T.warning); return
    end
    -- Pull algo + lengths out of the header without decrypting.
    o(string.format(" file:     %s", file), T.title)
    o(string.format(" size:     %d bytes", #data), T.fg)
    local off = #vmod.MAGIC + 1
    local algo = data:sub(off, off + 3):gsub("\0+$", "")
    o(string.format(" algo:     %s", algo), T.fg)
    o(string.format(" ctLen:    encrypted body inside this blob"), T.dim)
    o(" (decrypt with the right passphrase to access contents)", T.dim)

  elseif sub == "tape" then
    -- Delegate to the tape module's encrypt/decrypt subcommands so
    -- users have ONE command surface ("vault ...") for everything.
    local tapeSub = args[2]
    if tapeSub ~= "encrypt" and tapeSub ~= "decrypt" then
      o("Usage: vault tape encrypt|decrypt [passphrase | -]", T.dim); return
    end
    -- We can't call the tape module directly here (it's in usr/modules);
    -- we use the existing `tape` command dispatcher which already
    -- handles the tape side. Re-route args.
    local tapeCmd = deps.command("tape")
    if not tapeCmd then
      o("Tape module not installed (run `pkg install tape`).", T.warning); return
    end
    -- Handed over in-process: an asked-for passphrase never becomes a
    -- command line, so it never reaches the history either.
    local passphrase = passphraseFor(args[3], tapeSub == "encrypt")
    if not passphrase then return end
    tapeCmd({ tapeSub, passphrase }, o)

  else
    o("Usage: vault [encrypt|decrypt|encrypt-in-place|decrypt-in-place|info|tape] ...", T.dim)
    o("  vault encrypt <src> <dst> [passphrase]", T.dim)
    o("  vault decrypt <src> <dst> [passphrase]", T.dim)
    o("  vault encrypt-in-place <file> [passphrase]", T.dim)
    o("  vault decrypt-in-place <file> [passphrase]", T.dim)
    o("  vault info <file>", T.dim)
    o("  vault tape encrypt|decrypt [passphrase]", T.dim)
    o("  Leave the passphrase off (or use -) to be asked for it, unechoed:", T.dim)
    o("  a typed one stays in this seat's command history.", T.dim)
  end
end
