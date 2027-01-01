return {
hashes = {
["/usr/modules/pic/convert.lua"] = "a255c4e7acb0a2983302b8e7f16895517ffd4e5799235302d3c16b1ccf436187",
["/usr/modules/pic/init.lua"] = "db5d2f0256cfa362edbbbec5308b66bad4e8e04a62a608f4a080786c6103756e",
["/usr/modules/pic/ocif.lua"] = "a6be14db7d0ccf4a50690c408f13d0b03cb901c622cbdc7b3060a3e2a63af67c",
["/usr/modules/pic/png.lua"] = "072e4e61acf7679b25acf33e308f6fa04b8ae234a127aa757d332036426f299f",
},
name = "pic",
version = "1.0.2",
kind = "command",
category = "productivity",
description = "Picture viewer: MineOS .pic and PNG on any GPU, from disk or a URL, and PNG to .pic.",
author = "Strata Systems",
files = {
"/usr/modules/pic/init.lua",
"/usr/modules/pic/ocif.lua",
"/usr/modules/pic/png.lua",
"/usr/modules/pic/convert.lua",
},
fullscreen = true,
background = "freeze",
commands = { pic = "/usr/modules/pic/init.lua" },
handles = {
{ ext = { "pic" }, as = "native" },
{ ext = { "png" }, as = "native" },
},
capabilities = { "fs.read", "fs.write", "component", "internet" },
requires = {},
}
