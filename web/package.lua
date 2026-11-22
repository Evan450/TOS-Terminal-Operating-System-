return {
hashes = {
["/usr/modules/web/init.lua"] = "02fe6ea77652fb7c27ffbd6b136dc1b062e39c5319d5fadf7e6966706acb0e60",
["/usr/modules/web/render.lua"] = "d7698033a0187d2a0611c3d6f304ac7d496d3789afae8b7fc6d487bc07d3c779",
},
name = "web",
version = "1.1.0",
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
