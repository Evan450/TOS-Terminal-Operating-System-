return {
hashes = {
["/usr/modules/snake/init.lua"] = "43090ca2ca34ea7efec4826ac978f96480fe2bac24f44ad8aafc1324112f13d5",
["/usr/modules/snake/logic.lua"] = "995998ca1f7737fd88d1c55adead30a8f99b9eca082cde40a9e64172bbe111cd",
},
name = "snake",
version = "1.0.2",
kind = "command",
category = "games",
description = "Classic snake with per-user high scores. Requires a T2+ screen.",
author = "Strata Systems",
files = {
"/usr/modules/snake/init.lua",
"/usr/modules/snake/logic.lua",
},
fullscreen = true,
background = "freeze",
commands = { snake = "/usr/modules/snake/init.lua" },
capabilities = { "fs.read", "fs.write", "component" },
requires = {},
}
