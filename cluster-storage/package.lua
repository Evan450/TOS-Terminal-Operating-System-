return {
hashes = {
["/etc/cluster-storage.cfg"] = "934df9d9efe28c8f9a3e7303eb6f661b6d07b83cf8c49b924581bc2a22716d21",
["/etc/rc.d/cluster-storaged.lua"] = "ce70d6e05cee95ba3b80878bc66aba59cb66b09cb27bf8484014e52bfe2569d8",
["/usr/lib/cluster-storaged.lua"] = "93a09cf6af0edd994406b23152234cc3764ee1072c156867f757602320a1b19c",
["/usr/lib/cluster/store.lua"] = "f6ea9d4fdf83b7ad46d6a2cd2aef9b794de3c5e2cc8d4d5b2a404a0ff0e66956",
},
name = "cluster-storage",
version = "1.1.0",
kind = "service",
category = "network",
description = "Cluster Storage Node: scratch store for oversized task lists, writes on 2101, reads on 2100.",
author = "Strata Systems",
files = {
"/usr/lib/cluster/store.lua",
"/usr/lib/cluster-storaged.lua",
"/etc/cluster-storage.cfg",
"/etc/rc.d/cluster-storaged.lua",
},
requires = { "cluster-manager" },
capabilities = {
"fs.read", "fs.write",
"net",
"component",
"peripheral.modem",
},
service = { defaultState = "disabled" },
conflicts = {},
}
