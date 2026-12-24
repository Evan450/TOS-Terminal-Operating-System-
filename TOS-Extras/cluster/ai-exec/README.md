# ai-exec — the operator agent's gate on the cluster Master

A language model can watch your cluster and act on it, but only through this. `ai-exec` runs on the Master beside `clusterd`. You talk to the agent with `ai`; the agent answers and may propose **one** action per turn from a fixed list; `ai-exec` decides whether that action runs. The model never sends code, never sees a hostname, and never acts when nobody is there to see it. The design is [ai-operator-spec-draft.md](../ai-operator-spec-draft.md).

It is one of three pieces: this package on the Master, [ai-uplink](../ai-uplink/README.md) on a separate box with an internet card, and the [model proxy](../ai-proxy/README.md) on a real computer.

## What the agent may do

| Kind | Verbs | What happens |
|---|---|---|
| Nothing | `none` | The usual answer for a healthy cluster. |
| Look | `status`, `managers`, `jobs`, `storage`, `log`, `config_show` | Runs; the answer goes back to the model on its next turn, as ids, numbers and short codes. Of a long listing it gets the newest 15 rows and how many there are. |
| Change | `drain`, `undrain`, `cancel`, `retry` | Runs at once, at most 6 in a minute, and a job at most twice in 10 minutes. |
| Change, with a person | `forget`, `submit` | Waits. `ai` prints a token; `ai confirm <token>` runs it, `ai deny <token>` drops it. 60 seconds, then it lapses. |

Anything else is refused, and so is a verb given an argument it does not take, a number as a string or a fraction. `submit` names a template in `/usr/share/ai-templates/` and fills its parameters; the job body is the template's, written by you, never the model's. One template ships, `sum-squares`. Every proposal, whatever happened to it, is in `cluster log` as `ai_intent ... actor=ai`, and an approved one says who approved it.

## Setting it up

1. On the Master, as root: `pkg install ai-exec` (it needs `cluster-master`). On a 2 MB Master, reboot after installing; see the TODO entry on install memory.
2. Set up [ai-uplink](../ai-uplink/README.md) on its own box and note its full address (`net status` there).
3. `echo 'return { uplink = "<uplink address>" }' > /etc/ai-exec.cfg` — or edit the file; it documents every setting.
4. `net trust <uplink address> full` here, and the reverse on the uplink box.
5. `service start ai-exec`, then `ai status`. It should say `uplink up, model proxy up`.

## Using it

```
ai                       talk to it; an empty line leaves
ai say drain 2           one turn
ai confirm K7Q2XZ        allow what it proposed
ai log                   the conversation so far
ai off                   switch the agent off (root); ai on again
```

`ai say` waits for the answer, up to two minutes (`turn_timeout`; a slow local model needs more, see the [proxy's README](../ai-proxy/README.md#how-slow-is-a-local-model)). A proposal is decided while you wait; if you leave first, the answer is reported on your next turn and its proposal is not acted on. Talking to the agent and confirming need ADMIN (`say_tier`, `confirm_tier` in the config); switching it on or off needs ROOT.

## What it does not do

- No reactor control: the spec's `reactor-guard` and its `setpoint` and `scram` verbs are not built.
- No confirmation from another machine. You confirm at the Master's own keyboard, where TOS vouches for who you are.
- Nothing on its own. A turn starts only when someone types.

## Tests

From the `TOS-Extras` root: `lua cluster/ai-exec/test_ai_exec.lua` (72 checks: the real module against the real cluster api, state and jobs; the whitelist, typed arguments, rate limits, the confirm gate and its binding, who may answer, late answers, the switch). `lua cluster/ai-uplink/test_ai_uplink.lua` runs it against the real uplink.
