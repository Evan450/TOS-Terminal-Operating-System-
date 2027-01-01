return {
hashes = {
["/usr/modules/tape/init.lua"] = "88c25ed233c4c7b12077380b87bf4b3d00cbfe89d1c4cd1f8712f0d165a620be",
},
name = "tape",
version = "2.3.4",
kind = "command",
category = "storage",
description = "General Computronics tape control: data archive/restore + audio playback + raw I/O + device state.",
author = "Strata Systems",
files = {
"/usr/modules/tape/init.lua",
},
commands = { tape = "/usr/modules/tape/init.lua" },
capabilities = { "fs.read", "fs.write", "component", "peripheral.tape", "vault" },
provides = { "tape-storage" },
requires = {},
}
