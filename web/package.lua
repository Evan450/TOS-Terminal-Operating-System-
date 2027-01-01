return {
hashes = {
["/usr/modules/web/init.lua"] = "420456c159f4104b61b7e5ae33e4c59b65fa6879cc8e7364ff7c890a2c32854f",
["/usr/modules/web/render.lua"] = "b08fd8149696193d11aec27413a88b5bcd670a845bccf2fcae52724ea7a99ed9",
},
name = "web",
version = "1.2.1",
kind = "command",
category = "network",
description = "Text-mode browser: headings, paragraphs, lists, links and <pre>, read with this machine's internet card or a trusted peer's webproxy.",
author = "Strata Systems",
files = {
"/usr/modules/web/init.lua",
"/usr/modules/web/render.lua",
},
fullscreen = true,
background = "freeze",
commands = { web = "/usr/modules/web/init.lua" },
capabilities = { "internet", "component", "fs.read", "fs.write" },
requires = {},
}
