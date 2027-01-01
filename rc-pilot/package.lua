return {
hashes = {
["/usr/modules/rc-pilot/init.lua"] = "e10172025e10bef4db3bbfd2533f6c976309bfdeb01ca8f0e2be3782c3ff39ab",
["/usr/share/rc-pilot/eeprom-rc-pilot.lua"] = "6086026ad0122c88d0b223f2644f32e3e661b38d50ef78c70066834073f4a7eb",
},
name = "rc-pilot",
version = "1.3.1",
kind = "command",
category = "control",
description = "WASD remote-control host for OC robots/drones running the rc-pilot EEPROM.",
author = "Strata Systems",
files = {
"/usr/modules/rc-pilot/init.lua",
"/usr/share/rc-pilot/eeprom-rc-pilot.lua",
},
commands = { rc = "/usr/modules/rc-pilot/init.lua" },
capabilities = { "fs.read", "fs.write", "component", "peripheral.modem", "crypto" },
requires = {},
}
