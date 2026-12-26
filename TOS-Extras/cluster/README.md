# cluster — spread work across several TOS machines

One **Master** machine accepts jobs and schedules them. Any number of **Manager** machines take assignments and run them, either themselves or on cheap **OpenOS worker** machines next to them. All of it travels over modems, and every machine is paired with the Master before it is trusted.

**To set one up, read [installer/README.md](installer/README.md).** In short: on each machine, as root, run `cluster-setup`. It is part of the base TOS image, picks the right package for the machine's role, installs it from the Optional Utilities disk, writes the configuration and handles pairing.

The operator commands are `cluster` on the Master and `cluster-manager` on a Manager. Each is a sandboxed program that talks to its running service through that service's ipc endpoint (`tos/kernel/ipc.lua`), which is also where the tier checks live: the program can be started by anyone, so the daemon decides what its user may do.

## A job file

`cluster submit <file>` runs a Lua file that returns the job as a table:

```lua
return {
  tasks = {                                     -- what to run; the only field a job must have
    { code = "return _input * 2", input = 21 }, -- the task's own input...
    { code = "return #_input.words" },          -- ...or, with none, the job's inputs
  },
  inputs       = { words = { "a", "b" } },
  priority     = 5,                             -- 0 to 9, 9 first
  retry_policy = "safe",                        -- "safe" (run again if it is lost), "once" or "none"
  timeout      = 0,                             -- seconds one try may take; 0 is no limit
  result_sink  = "inline",                      -- or "public": keep big results on the Storage Node
}
```

What a task's code can use is §3.6 of the [protocol spec](cluster-protocol-spec-draft.md). A job submitted while every worker is busy waits its turn; 100 may be waiting or running at a time, and what waits may take 1/32 of the Master's memory (64 KB on 2 MB). `cluster jobs <id>` shows how it is going, or what it waits for, and `cluster result <id>` prints the results in full.

**How big things may be.** One task and the job's inputs together: 4 KB. With a Storage Node, 32 KB for each task and 32 KB for the inputs. One task's result: 32 KB, and so are the results of one assignment (up to 40 tasks) unless `result_sink = "public"`. A job over a limit is refused when it is submitted, with the size and the limit.

**How long a task may compute.** OpenComputers ends any code that computes for 5 seconds without a pause (the server can change that). A task that needs longer calls `pause()` in its loops, as often as it likes: it lets the machine go on for a moment about twice a second, and costs next to nothing the other times. A Manager does this by itself, in every loop of a task that has none; an OpenOS worker cannot, and a task does not choose which of the two runs it. One that computes too long without it fails and says so, and the tasks beside it are not affected.

```lua
{ code = "local s = 0 for i = 1, 5e7 do s = s + i % 7 if i % 1000 == 0 then pause() end end return s" }
```

A task that pauses can take minutes. The job's `timeout` ends one that takes too long, and `cluster cancel` ends one at its next pause, or on a Manager wherever it is. Between two pauses the machine it runs on does nothing else, its keyboard included, so heavy work is better sent to OpenOS workers.

**What goes to a Storage Node can be read by anyone on the network.** That is any slice of tasks over 4 KB, inputs from 2 KB, and results with `result_sink = "public"`.

## What's here

| Path | What it is |
|---|---|
| `master-skeleton/` | the `cluster-master` package: the `clusterd` service for the one control machine, and the `cluster` command |
| `manager-skeleton/` | the `cluster-manager` package: the service for each compute machine, and the `cluster-manager` command |
| `storage-skeleton/` | the `cluster-storage` package (1.2.0): one Storage Node over its own disk, the scratch tier for a job's big task lists, inputs and results, alone or as one member of a pool (built 2026-11-07, with cluster-master 1.2.0) the Master spreads keys across. See its [README](storage-skeleton/README.md). |
| `ai-exec/` | the `ai-exec` package (1.2.0): the operator agent's gate on the Master, and the `ai` command. See its [README](ai-exec/README.md). |
| `foreman/` | the `foreman` package (1.0.0): people sign on at the Master with a code or a card, and what is done is written down. See its [README](foreman/README.md). |
| `ai-uplink/` | the `ai-uplink` package (1.0.1): the agent's link to its model, on a separate box with an internet card. See its [README](ai-uplink/README.md). |
| `ai-proxy/` | the model proxy, a Python program for a real computer (not a TOS package). See its [README](ai-proxy/README.md). |
| `openos/` | the OpenOS worker, `cluster-worker.lua`, and its setup wizard, `cluster-worker-setup.lua`. These are copied onto OpenOS machines by hand, since TOS's package manager does not reach OpenOS. A worker needs a CPU on the Lua 5.3 or 5.4 architecture, as TOS does; the setup wizard refuses a 5.2 one. |
| `installer/` | the setup guide. `cluster-install.lua` and `cluster-make-floppy.lua` there are older tools, superseded by `cluster-setup`; the guide says what each still does. |

Both packages are services, so installing either needs root.

## Design documents

| Document | What it covers |
|---|---|
| [cluster-protocol-spec-draft.md](cluster-protocol-spec-draft.md) | the wire protocol, trust between machines, state machines and failure handling between Master, Manager and worker |
| [Plan.md](Plan.md) | the Master package's file layout and how its modules depend on one another |
| [error-conventions.md](error-conventions.md) | how every cluster module reports a failure, and how the code measures up |
| [build-patterns.md](build-patterns.md) | what to build in the Minecraft world so the cluster has machines to run on |
| [storage-spec-draft.md](storage-spec-draft.md) | a shared storage tier for the cluster (design) |
| [ai-operator-spec-draft.md](ai-operator-spec-draft.md) | an add-on in which a language model watches the cluster and drives the Master through a fixed list of operator actions (built 2026-11-22 as `ai-exec`, `ai-uplink` and `ai-proxy`, and 2026-12-23 with a reactor behind [rbmk-control](../rbmk/README.md)'s `reactor-guard`; §14 is the as-built record) |

## Tests

The OpenOS side is tested from `TOS-Extras/`: `lua cluster/openos/test_cluster_worker_frames.lua` (the Manager's side of the worker bridge and the worker agree on every authenticated frame) and `lua cluster/openos/test_worker_setup.lua` (the setup wizard). The Master and Manager are tested in the base OS's suite, where they run against the real kernel modules; `python run_tests.py` in the TOS source runs all of them.

`storage-skeleton/` has its own: `lua cluster/storage-skeleton/test_store.lua` (the on-disk key store: leases, TTL, eviction, index persistence — 67 checks, run against an in-memory filesystem and a controllable clock), `lua cluster/storage-skeleton/test_storaged.lua` (the daemon's wiring: the §4.6 namespace authorization gate, the write-plane handlers and the unauthenticated read plane, run against the REAL `kernel.net.protocol` and `cluster.protocol` rather than a duplicate fake of either — 36 checks) and `lua cluster/storage-skeleton/test_storage_wire.lua` (the Master's real client against the real daemon over a modelled radio that drops anything sent to a port the destination has not opened — 34 checks).

The operator agent: `lua cluster/ai-exec/test_ai_exec.lua` (the gate against the real cluster modules — 92 checks), `lua cluster/ai-exec/test_ai_exec_guard.lua` (the gate against the real `reactor-guard` — 117 checks), `lua cluster/ai-uplink/test_ai_uplink.lua` (the real `ai-exec` and the real `aid` against each other — 34 checks) and `python -m pytest cluster/ai-proxy/test_ai_proxy.py` (the proxy, including the same pair driven through it over HTTP — 35 tests).
