return {
hashes = {
["/usr/modules/write/doc.lua"] = "44ed80a82c9451ea32943f736b275e0c02ade2e5685b547522de73ecb53e5b11",
["/usr/modules/write/init.lua"] = "9c899bdfe14a1b97fce92062a1f8b9cbc53120ed15a676127d7cdc18753e468d",
},
name = "write",
version = "1.1.3",
kind = "command",
category = "productivity",
description = "Word processor: live page breaks, ink/paper cost, dot-command formatting, prints via the printer driver.",
author = "Strata Systems",
files = {
"/usr/modules/write/init.lua",
"/usr/modules/write/doc.lua",
},
fullscreen = true,
background = "freeze",
commands = { write = "/usr/modules/write/init.lua" },
handles = {
{ ext = { "wri" }, as = "native" },
{ ext = { "txt", "doc", "text" },
markers = { ".title ", ".page", ".center", ".left", ".color ", ".nf" } },
},
capabilities = { "fs.read", "fs.write", "component", "peripheral.printer" },
requires = { "printer" },
recommends = { "mouse" },
}
