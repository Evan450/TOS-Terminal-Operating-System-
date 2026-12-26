-- FEAT-7 native package manifest for tape.
return {
  -- 2.3.4 — nothing on a tape or a disk is written over unasked. `tape store`
  -- took every tape without an archive at its start for an empty one, so it
  -- replaced an encrypted archive, or a song. Two stored folders that each
  -- had a notes.txt restored as one file, counted as two. `tape restore` put
  -- the tape's copy over a file you had worked on since: yours is kept beside
  -- it now. `tape info` on a playing tape started it from the beginning; it
  -- leaves the tape alone. `tape vault` and `tape raw read` replaced the file they were told
  -- to write; they leave one that is there alone. A name without a folder is
  -- one in the folder you are in. (test_tape_keep.lua)
  -- Files go through in pieces: a 300 KB one did not fit in the memory of a
  -- 2 MB machine, so it could be neither stored nor loaded. A tape taken out
  -- half way is said (it was "Done"), and an archive always has its end, so
  -- a store that is cut off costs the file it was at. `tape raw read` stops
  -- at the end of the tape instead of filling the disk with zeros. Words
  -- that are too many are refused: `tape encrypt correct horse` locked the
  -- tape with "correct". (test_tape_drive.lua)
  --
  -- 2.3.3 — `tape store` no longer puts a file it cannot read on the tape as
  -- an empty file. It did, under "Done", and `tape restore` then wrote the
  -- zero-byte stand-in over the real one. Such a file is left off and named
  -- now, and "Tape full after N files" counts only what fitted.
  -- (test_tape_archive.lua; kernel.backup had the same flaw)
  --
  -- 2.3.2 — `tape restore` says when it failed. It counted every file whatever
  -- the write returned, so a user with no write access was told "Restored: 1
  -- files" and got nothing. Its default was /home, which only root can write,
  -- so that was the normal case for everyone else: the default is your own
  -- home now. A file that fails its checksum no longer replaces a good one: it
  -- lands as <name>.damaged. (Seen on a booted machine; test_tape_archive.lua)
  --
  -- 2.2.1 — `tape decrypt` can read what `tape encrypt` writes again.
  -- kernel.vault has written TVAULT2 since the CR-7 split while still
  -- reading TVAULT1; the tape format sniffer only matched TVAULT1, so
  -- decrypt refused every tape encrypt had just produced. (Nothing was
  -- lost — the blob on the tape was always valid — but the command that
  -- recovers it declined to run.) Same release drops the whole-cartridge
  -- read: encrypt now reads exactly the archive scanArchive() measures,
  -- decrypt exactly the header's ctLen, so a 4 MB tape no longer has to
  -- fit in RAM. No manifest or command surface change.
  --
  -- 2.2.0 — the module finally LIVES at its real name: the source dir
  -- moved from modules/tape-storage/ to modules/tape/ and the install
  -- path from /usr/modules/tape-storage/ to /usr/modules/tape/. The
  -- "tape-storage" name dates from when the module only did data
  -- archival; it has been the general tape tool (data + audio + raw
  -- I/O + encryption) since 2.0. The legacy name is still published
  -- via `provides` so older `requires` entries keep resolving.
  -- (Upgrading from <=2.1: `pkg uninstall tape` first — pkg refuses
  -- in-place reinstalls, and the old build's files live at the old
  -- install path.)
  name        = "tape",
  version     = "2.3.4",
  kind        = "command",
  category    = "storage",
  description = "General Computronics tape control: data archive/restore + audio playback + raw I/O + device state.",
  author      = "Strata Systems",
  files       = {
    "/usr/modules/tape/init.lua",
  },
  commands     = { tape = "/usr/modules/tape/init.lua" },
  -- `vault` grants ONLY encrypt/decrypt/isEncrypted on caller-supplied
  -- strings — see kernel.sandbox. Needed by `tape encrypt|decrypt|vault`.
  capabilities = { "fs.read", "fs.write", "component", "peripheral.tape", "vault" },
  -- EXP-1 — `provides` lets us be drop-in compatible with consumers
  -- that depended on the older "tape-storage" name. pkg.checkRequires
  -- treats `provides` entries as alternate names this package satisfies.
  provides    = { "tape-storage" },
  requires    = {},
}
