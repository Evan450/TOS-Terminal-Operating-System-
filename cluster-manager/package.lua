return {
hashes = {
["/etc/cluster-manager.cfg"] = "d5245b12e4c69f438dffe72611fcf95dc907b0965815859d107af83e97ef5e57",
["/etc/rc.d/cluster-manager.lua"] = "ab7d4b6a6d53b7b87f432dd1b47c3354ddcd3f6d0874598bb87cb99d96c9328c",
["/usr/bin/cluster-manager.lua"] = "ab06f0eea0d1d7a7ab8f0e4ca6ec23af9531f591b585b8c20d1ac00020c1a06b",
["/usr/lib/cluster-manager.lua"] = "9ff67080a8a7ce16f41422292cbfc29f56382e0132eb6283266c74430ba28554",
["/usr/lib/cluster/protocol.lua"] = "ee52fa0a9806b6258e804a94bea55150a6f9e31d22f34b342617e9a8c32588fc",
["/usr/lib/cluster/worker.lua"] = "daa2de4f66b99deeb92ff5e9afeee65fe5f772efcb69c85615ad15c8415cd3a6",
},
name = "cluster-manager",
version = "1.5.0",
kind = "service",
category = "network",
description = "Cluster Manager: registers with Master, accepts assignments, dispatches to workers.",
author = "Strata Systems",
files = {
"/usr/lib/cluster-manager.lua",
"/usr/bin/cluster-manager.lua",
"/etc/rc.d/cluster-manager.lua",
"/etc/cluster-manager.cfg",
"/usr/lib/cluster/protocol.lua",
"/usr/lib/cluster/worker.lua",
},
--! This package ships /usr/lib/cluster/protocol.lua, the wire format a
--! Storage Node needs too, and cluster-storage requires it by name. A
--! Storage Node should not have to install a whole Manager daemon to get
--! that; the real fix is a small `cluster-protocol` package (TODO.txt).
provides = { "cluster-protocol" },
capabilities = {
"ipc:cluster-manager",
},
service = { defaultState = "disabled" },
requires = {},
}
