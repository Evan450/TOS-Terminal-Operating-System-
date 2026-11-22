return {
hashes = {
["/etc/ai-uplink.cfg"] = "5b838923d0714e672df031550e8dabac5187f351031fd63d28e90e2ee8566631",
["/etc/rc.d/aid.lua"] = "03375b8c6cc0951c0410e37246f00db4fb002c39417fbf3fd8395718763c4cf5",
["/usr/bin/ai-uplink.lua"] = "a4e391f38d4777aa578c5cbb1b5ec1011da4070826b34d2c84f0a5d0778a368d",
["/usr/lib/aid.lua"] = "01bce584bde1bd8ff1c19ff19e0c97b92c2aa5712302e39305e63ee22a5a7735",
},
name = "ai-uplink",
version = "1.0.0",
kind = "service",
category = "network",
description = "Operator agent uplink: carries the cluster Master's turns to a model proxy over the internet card.",
author = "Strata Systems",
files = {
"/usr/lib/aid.lua",
"/usr/bin/ai-uplink.lua",
"/etc/rc.d/aid.lua",
"/etc/ai-uplink.cfg",
},
capabilities = { "ipc:aid" },
service = { defaultState = "disabled" },
requires = {},
conflicts = { "cluster-manager", "cluster-master", "ai-exec" },
}
