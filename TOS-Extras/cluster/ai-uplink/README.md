# ai-uplink — the operator agent's link to its model

The one box with an internet card. When you say something to the agent on the Master, [ai-exec](../ai-exec/README.md) sends the turn here; the `aid` service posts it to the [model proxy](../ai-proxy/README.md), polls until the model has answered, and sends back the reply and at most one proposed action. It decides nothing and runs nothing.

## Why a separate box

The Master holds the cluster; an internet card next to it is the riskiest card in the building. And a Manager runs job code from the Master, which must not happen next to network egress, so this package refuses to install beside either cluster package (spec §1.4). Turning the card off — `internet off` here — switches the whole agent off.

## Setting it up

1. On a TOS machine with an internet card and a modem that reaches the Master: `pkg install ai-uplink`.
2. Edit `/etc/ai-uplink.cfg`: `master` is the Master's full address, `endpoint` is where the proxy listens, and `token` matches the proxy's `--token` if you gave one. The endpoint comes from this file and nowhere else. With a slow local model, raise `turn_timeout` here (110 s) above the proxy's `--timeout`, and the Master's in `/etc/ai-exec.cfg` above this one.
3. `net trust <Master address> full` here, and the reverse on the Master.
4. `service start aid`, then `ai-uplink status`.

OpenComputers refuses private and loopback addresses by default. If the proxy runs on the server's own machine or your network, the server's `OpenComputers.conf` has to allow it, for example `"allow ip:127.0.0.1/32"` before `"deny private"` in `internet.filteringRules`.

## The wire

To the Master: one TOS packet pair, `AI_REQ` and `AI_RES`, TRUSTED only, and each side answers only the address its operator configured. To the proxy: `POST /turn` with the turn as JSON, then `GET /turn/<id>` every two seconds; the proxy answers in TOS's own data format, which the kernel decodes without running anything, so no JSON decoder lives on the box. What comes back is cut to a verb name and scalars before it is sent on; a number that is not one (NaN, infinity) is dropped. The uplink never talks to a [reactor-guard](../../rbmk/README.md): the same packet pair goes between that machine and the Master, and each of the two hears only the Master.

## Tests

From the `TOS-Extras` root: `lua cluster/ai-uplink/test_ai_uplink.lua` (34 checks) runs the real `ai-exec` and the real `aid` against each other on a modelled radio, every packet through the real serializer, over the real cluster modules, with an in-Lua stand-in for the proxy. `TOS-Extras/cluster/ai-proxy/test_ai_proxy.py` runs the same file against the real proxy over HTTP.
