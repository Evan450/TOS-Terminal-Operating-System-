-- Optional Utilities — TBFS block filesystem for UNMANAGED drives.
--
-- OpenComputers drives come managed (a `filesystem` component with a
-- ready-made file API — what TOS mounts by default) or UNMANAGED (a raw
-- `drive` component: readSector/writeSector and nothing else). An
-- unmanaged drive has no files until an OS lays a filesystem onto its
-- bare sectors. This package IS that filesystem: install it and the base
-- `drive` command can format, mount, check, and defragment unmanaged
-- drives, after which they behave like any other TOS disk.
--
-- Ships ONLY the driver library (/usr/lib/blockfs.lua, and the part of it
-- that checks and defragments, read when one is asked for). The privileged
-- glue — detecting drives and the `drive` command that mounts them —
-- lives in the base image, so a stock TOS always SEES unmanaged drives
-- and only needs this package to actually USE them for storage. The
-- library is pure (it touches only the drive proxy handed to it), so it
-- carries no capabilities of its own.
return {
  -- 1.2.3 — one record per open file. Two programs adding to one log lost each
  -- other's lines, deleting a file that was still being written could write over
  -- the next file made, and renaming a file onto a folder deleted the folder.
  -- (test_blockfs_handles.lua) A file's date is told in milliseconds, as other
  -- disks tell it, and a defrag leaves it alone.
  -- A power cut in the middle of a delete, a rename or a save no longer costs
  -- other files, and one in the middle of a defrag no longer costs all of them.
  -- `drive check` looks at names as well as blocks. A locked drive is read-only,
  -- where a save to one used to be "saved". (test_blockfs_power.lua)
  --
  name        = "blockfs",
  version     = "1.2.3",
  kind        = "lib",
  category    = "storage",
  description = "TBFS: a real hierarchical filesystem for unmanaged drives (format/mount/fsck/defrag via the base `drive` command).",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/blockfs.lua",
    "/usr/lib/blockfs/repair.lua",
  },
  -- Pure library — no command entrypoints, no capabilities. The base
  -- `drive` command require()s it and supplies the raw drive proxy.
  commands     = {},
  capabilities = {},
  requires    = {},
}
