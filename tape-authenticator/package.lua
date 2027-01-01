return {
hashes = {
["/usr/modules/tape-authenticator/init.lua"] = "d8030f0a17b9ef45d0b67157988de54ba5f52bfd54586c50b95ccf332f563359",
},
name = "tape-authenticator",
version = "1.0.4",
kind = "command",
category = "security",
description = "Tape keycard + encrypted personal log: HMAC identity for access control, private notes you can edit any time.",
author = "Strata Systems",
files = {
"/usr/modules/tape-authenticator/init.lua",
},
commands = { ["tape-auth"] = "/usr/modules/tape-authenticator/init.lua" },
capabilities = { "component", "peripheral.tape", "crypto", "vault" },
requires = {},
recommends = { "tape" },
}
