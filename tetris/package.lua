return {
hashes = {
["/usr/modules/tetris/init.lua"] = "149aaf09dc6ba5e934eca22b0854ab4ccf1411107b1f78710722b6b7bbf572c5",
},
name = "tetris",
version = "1.1.3",
kind = "command",
category = "games",
description = "Classic Tetris with per-user high scores. Requires a T2+ screen.",
author = "Strata Systems",
files = {
"/usr/modules/tetris/init.lua",
},
fullscreen = true,
background = "freeze",
commands = { tetris = "/usr/modules/tetris/init.lua" },
capabilities = { "fs.read", "fs.write", "component" },
requires = {},
recommends = { "mouse" },
}
