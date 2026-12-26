# ai-exec — the operator agent's gate on the cluster Master

A language model can watch your cluster and act on it, but only through this. `ai-exec` runs on the Master beside `clusterd`. You talk to the agent with `ai`; the agent answers and may propose **one** action per turn from a fixed list; `ai-exec` decides whether that action runs. The model never sends code, never sees a hostname, and never acts when nobody is there to see it. The design is [ai-operator-spec-draft.md](../ai-operator-spec-draft.md).

It is one of three pieces: this package on the Master, [ai-uplink](../ai-uplink/README.md) on a separate box with an internet card, and the [model proxy](../ai-proxy/README.md) on a real computer.

## What the agent may do

| Kind | Verbs | What happens |
|---|---|---|
| Nothing | `none` | The usual answer for a healthy cluster. |
| Look | `status`, `managers`, `jobs`, `storage`, `log`, `config_show`, `guard_status` | Runs; the answer goes back to the model on its next turn, as ids, numbers and short codes. Of a long listing it gets the newest 15 rows and how many there are. |
| Change | `drain`, `undrain`, `cancel`, `retry`, `setpoint` | Runs at once, at most 6 in a minute, and a job at most twice in 10 minutes. A `setpoint` that puts rods in is never made to wait. |
| Change, with a person | `forget`, `submit`, `scram` | Waits. `ai` prints a token; `ai confirm <token>` runs it, `ai deny <token>` drops it. 60 seconds, then it lapses. |

Anything else is refused, and so is a verb given an argument it does not take, a number as a string, or a fraction where a whole number belongs. `submit` names a template in `/usr/share/ai-templates/` and fills its parameters; the job body is the template's, written by you, never the model's. One template ships, `sum-squares`. Every proposal, whatever happened to it, is in `cluster log` as `ai_intent ... actor=ai`, and an approved one says who approved it.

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

## A reactor

The agent can turn one RBMK reactor's power up and down, if you set up [reactor-guard](../../rbmk/README.md#reactor-guard-letting-the-operator-agent-ask-for-power) on the reactor's machine and put that machine's full address in `guard` here (and trust each other, as with the uplink). Without it `guard_status`, `setpoint` and `scram` answer `no_guard`.

A level is how far the control rods are out: 0 is fully in, 1 is fully out. What the agent may ask for is written at the reactor, not here, and the guard there answers with what it really did: "The rods go to 35% out, not 60%: power goes up one step at a time." `ai-exec` renews the level every ten seconds. **Everything that ends the agent ends the level**: `ai off`, `service stop ai-exec`, a Master that is switched off, a cut cable. The guard hears nothing for 30 seconds and pushes the rods in. A level also ends 30 minutes after it was asked for, whatever happens. You are told each time, and why.

`scram` waits for your `ai confirm`, then presses AZ-5. If the answer says no shutdown path took it, or none comes, go to the reactor.

If the guard has not answered for 30 seconds (`guard_silence`), or it answers but the reactor's controller is not running there, a box on every screen and the log say that the reactor may have lost its interlocks. Once, and once more when it is back. `ai status` shows the reactor's last known state without asking it, so it is as quick with the guard switched off.

## Asked by another service

A service on the Master that knows people better than their TOS account does can ask for one of them: the [Foreman](../foreman/README.md) does, for whoever is signed on. It calls `require("ai.exec").endpoint(caller, "say", text)` with three more fields in `caller`: `person` (their name, which goes into the transcript and `approved_by` as "bob on alice"), `may` (a function that gets the verb and its kind, and answers whether this person may have that done) and `via` (the command that confirms, in place of `ai`). `may` can only take away: the tiers and limits here hold as for everybody. It is asked when the agent proposes and again at the confirmation, and a proposal made to a person can be allowed by that person only; anybody who may use the agent can refuse it, and `scram` waits for no particular one. The model is not told who asks. The kernel writes the caller of every ipc call, so no program can claim to be somebody this way.

## What it does not do

- No confirmation from another machine. You confirm at the Master's own keyboard, where TOS vouches for who you are.
- Nothing on its own. A turn starts only when someone types.

## Tests

From the `TOS-Extras` root: `lua cluster/ai-exec/test_ai_exec.lua` (92 checks: the real module against the real cluster api, state and jobs; the whitelist, typed arguments, rate limits, the confirm gate and its binding, who may answer, late answers, an asker stopped with Ctrl+C, a person a service vouches for, the switch). `lua cluster/ai-exec/test_ai_exec_guard.lua` (117 checks) runs it against the real `reactor-guard` and the real reactor controller, over three real `kernel.net`s: levels, renewals and what ends them, SCRAM, answers from the wrong machine, `ai off` and a second order while one is on its way, and a guard that goes quiet. `lua cluster/ai-uplink/test_ai_uplink.lua` runs it against the real uplink.
