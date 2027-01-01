return {
hashes = {
["/etc/rc.d/intercom.lua"] = "4bc1ba087a9d6b6a9ee529c6b7f252d2b5df324971a407e81726c30130e59c26",
["/usr/lib/intercom.lua"] = "af5f8ba88b7bde6f6b4ce467a77e61ebd277902a25117689b07b1b07db0045e7",
["/usr/lib/intercomapp.lua"] = "767050906a2624a7fff4480b3f91dc41fb107aec9215c2b285ff83638b5483a0",
},
name = "intercom",
version = "1.0.3",
kind = "service",
category = "network",
description = "Announcement system: plays cataloged tape messages and broadcasts the same words to the network.",
author = "Strata Systems",
files = {
"/usr/lib/intercom.lua",
"/usr/lib/intercomapp.lua",
"/etc/rc.d/intercom.lua",
},
commands = {},
capabilities = {},
requires = {},
recommends = { "tape" },
service = { defaultState = "disabled" },
}
