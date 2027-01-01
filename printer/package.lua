return {
hashes = {
["/usr/lib/printer.lua"] = "0ae06b27f0b56d7615312a61db944e7538e0033fa6ca7cfdf9926212c4883f2b",
["/usr/lib/printerfmt.lua"] = "eaf8784b335597e46488e15565a97c2805362d4e4520c1d3132e39bacbd767b9",
["/usr/modules/printer/init.lua"] = "aff8ece162ba1d249329c2b7680fedcadf4ff4dbcb7dd73501b02f2991b600f7",
},
name = "printer",
version = "1.0.2",
kind = "command",
category = "drivers",
description = "Printer driver for OpenPrinter: require(\"printer\") + a `printer` command (status, print, preview, scan, tags).",
author = "Strata Systems",
files = {
"/usr/lib/printerfmt.lua",
"/usr/lib/printer.lua",
"/usr/modules/printer/init.lua",
},
commands = { printer = "/usr/modules/printer/init.lua" },
capabilities = { "fs.read", "fs.write", "component", "peripheral.printer" },
requires = {},
recommends = { "mouse" },
}
