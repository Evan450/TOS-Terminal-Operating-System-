return {
hashes = {
["/etc/cluster-storage.cfg"] = "934df9d9efe28c8f9a3e7303eb6f661b6d07b83cf8c49b924581bc2a22716d21",
["/etc/rc.d/cluster-storaged.lua"] = "c121a222b122bfce5284f111f73196c375eafa8988b7edbd4faae00a08430fd6",
["/usr/lib/cluster-storaged.lua"] = "a04435508d08c11be5ce3e673fce22ddcda119bec209c237f349b71b708ea72c",
["/usr/lib/cluster/store.lua"] = "e97e4d4136c05204108b7c75c8067b219c247c16c589a2e278bcad2f2868e953",
},
name = "cluster-storage",
version = "1.2.0",
kind = "service",
category = "network",
description = "Cluster Storage Node: scratch store for big tasks, inputs and results, writes on 2101, reads on 2100.",
author = "Strata Systems",
files = {
"/usr/lib/cluster/store.lua",
"/usr/lib/cluster-storaged.lua",
"/etc/cluster-storage.cfg",
"/etc/rc.d/cluster-storaged.lua",
},
requires = { "cluster-manager >=1.5.0" },
capabilities = {
"fs.read", "fs.write",
"net",
"component",
"peripheral.modem",
},
service = { defaultState = "disabled" },
conflicts = {},
}
