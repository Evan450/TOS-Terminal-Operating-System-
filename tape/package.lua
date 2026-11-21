return {
hashes = {
["/usr/modules/tape/init.lua"] = "e2bc83560983ababe1029e32a5ee43130f5f8b268c04a37d4d15ed6af1b490e6",
},
name = "tape",
version = "2.3.3",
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
