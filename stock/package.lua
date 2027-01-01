return {
hashes = {
["/usr/modules/stock/init.lua"] = "480bca164d9cf36e40cecec10957afdc9dddd9c7c1d4d705857b903a91f5a281",
["/usr/modules/stock/stock.lua"] = "8fc32749ee99afe103a0fb2522b04c2ac8673e08e193896a763128f11fefaf24",
},
name = "stock",
version = "1.0.4",
kind = "command",
category = "automation",
description = "Inventory monitor: totals every adjacent chest, warns on low stock.",
author = "Strata Systems",
files = {
"/usr/modules/stock/init.lua",
"/usr/modules/stock/stock.lua",
},
fullscreen = true,
background = "drowsy",
commands = { stock = "/usr/modules/stock/init.lua" },
capabilities = { "fs.read", "fs.write", "component", "peripheral.inventory" },
requires = {},
}
