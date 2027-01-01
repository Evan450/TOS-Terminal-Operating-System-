return {
hashes = {
["/usr/lib/mouse.lua"] = "23970ca74410712ce91b483053562fc953f07638f832c44ee0176880bb558190",
["/usr/modules/mouse/init.lua"] = "5c95f7fb40104b30489d4e93a09db0bdfeb1b7d5457641443afae607378530bd",
},
name = "mouse",
version = "1.1.1",
kind = "command",
category = "drivers",
description = "Mouse driver: require(\"mouse\") for events + clickable TOS shell UI + `mousetest` demo.",
author = "Strata Systems",
files = {
"/usr/lib/mouse.lua",
"/usr/modules/mouse/init.lua",
},
commands = { mousetest = "/usr/modules/mouse/init.lua" },
fullscreen = true,
capabilities = { "component", "fs.read" },
requires = {},
}
