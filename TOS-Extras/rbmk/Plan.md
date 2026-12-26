# RBMK Controller — plan (v1.1.0: bound to the real console, and a guard for the operator agent; in-world verification still to do)

A reactor control + display add-on for HBM's Nuclear Tech Mod RBMK
multiblocks, structured like the cluster add-on: the **safety-critical
controller runs on TOS**, and **non-critical display walls run on
OpenOS** satellites.

## Why this split (mirrors cluster/)

- TOS brings the security model the controller wants: capability
  sandbox, admin-gated commands, trust-bound networking with HMAC +
  replay protection, rc.d service lifecycle. A reactor SCRAM path
  should live here.
- Displays are glorified dashboards. OpenOS machines are cheaper to
  field in bulk, and a crashed display must never matter — they get a
  single-file client like `cluster/openos/cluster-worker.lua`.

## Pieces

| Piece | Where | Kind |
|-------|-------|------|
| `rbmk-controld` | TOS, rc.d service | polls the RBMK console component, evaluates safety rules, broadcasts telemetry, owns SCRAM |
| `reactor-guard` | TOS, a second rc.d service, off by default | takes a rod level from the cluster Master, inside an envelope, and puts the rods back when it goes silent |
| `rbmk` command | TOS shell | status, limits, manual SCRAM, the SKALA panel, the display wall, the guard's state and switch |
| `rbmk-display.lua` | OpenOS | single-file telemetry renderer; drives every screen on the machine, time-slicing one GPU across several if need be |

## Hardware / capability notes

- HBM exposes RBMK control via the OC component `rbmk_console`.
  `getColumnData(x, y)` reads a channel, `pressAZ5()` shuts the reactor
  down, `getRBMKPos()` reports the linked core. Answered from the mod's
  bytecode in 1.0.0 — see **open question #1** below.
- Third-party component types are NOT on the sandbox's base allowlist;
  the package documents an `/etc/component_caps.cfg` entry (FEAT-5)
  gating the RBMK component behind a `peripheral.reactor`-style cap,
  rather than widening the kernel allowlist.
- `net` cap for telemetry broadcast; `peripheral.redstone` for the
  hard-wired AZ-5 backup line (see Safety).

## Safety design (drafting rules)

1. The controller is authoritative; displays are strictly read-only
   consumers. No network input moves a rod, with one exception that is
   off until an operator starts it: `reactor-guard` (1.1.0) lets the one
   machine named in its config ask for a level, and the controller still
   decides whether the rods may move.
2. SCRAM must work with the network down: local command + a redstone
   AZ-5 input line evaluated in the controld poll loop.
3. Watchdog both ways: controld marks telemetry frames with a sequence
   + uptime; displays render a loud STALE banner when frames stop.
   controld logs (and optionally beeps) when the console component
   disappears.
4. Safety rules (temp/flux limits → auto-SCRAM) evaluate locally per
   poll tick; thresholds in `/etc/rbmk.cfg`, admin-edited only.

## Protocol sketch

Reuse the cluster wire conventions: dedicated port, `magic = "RBMK"`,
kernel.serialize frames, HMAC via existing net trust secrets for
anything that isn't pure telemetry. Telemetry itself can be broadcast
unauthenticated (read-only data; displays are untrusted by design) —
**open question #2**: whether column-level detail fits one 8 KB packet
per tick or needs delta frames.

## Open questions

1. HBM RBMK OC component type names + methods (in-game survey).
2. Telemetry frame size/rate vs OC packet limits (delta encoding?).
3. Multi-reactor: one controld per reactor vs one controld, many
   consoles.
4. Whether rod-target writes belong in v1 at all, or v1 ships
   read-only + SCRAM and earns write control later.

## Status

**v1.1.0 (2026-12-23) — reactor-guard: a level asked for from the Master.**
**v1.0.0 (2026-10-23) — bound to the real console.**
**v0.2.0 (2026-09-05) — the SKALA panel and the display wall.**
**v0.1.0 (2026-07-19) — controller half, survey-first.**

`controller-skeleton/` is the `rbmk-control` package (`kind="service"`,
installed DISABLED). It left `build/build-disk.lua`'s SKIP list at 1.0.0:
that rule is "below 1.0.0 is not finished", and the reason it was below
1.0.0 — a console binding that was a guess — is gone.

What landed in 0.1.0, and why it's shaped this way: open question #1
(HBM's OC component names + methods) can only be answered in-world, so
instead of hard-coding a guess the controller treats method names as
**data**.

| Piece | State |
|-------|-------|
| `rbmk.core` — driver binding + safety rules | **done, 73 assertions** |
| `rbmk.core` — per-channel map + packed wire | **done** (0.2.0) |
| `rbmk.skala` — panel model: layout, bands, cells | **done** (0.2.0) |
| `rbmk.wall` — which screen shows what, alarm override | **done** (0.2.0) |
| `rbmk survey` — enumerate real components + their ACTUAL methods, show how the profile binds | **done** (this is the answer to open question #1) |
| `rbmk status` / `limits` / `scram` | done |
| `rbmk skala [--wall]` / `rbmk wall` | **done** (0.2.0) |
| `rbmk-controld` — poll, evaluate, broadcast, own SCRAM | done, **unverified against the mod** |
| `/etc/rbmk.cfg` — limits, grid, wall, profile | done |
| `openos/rbmk-display.lua` (OpenOS satellite) | **done** (0.2.0), **unverified against the mod** |

Safety rules from §Safety are implemented and unit-tested off-box: a
MISSING or STALE reading is itself a SCRAM (never an "ok"), a typo'd
limit falls back to the DEFAULT rather than to "no limit", the service
REFUSES TO START without a temperature reading and a SCRAM path, the
SCRAM latch never clears itself, and telemetry frames carrying anything
that looks like a control field are refused by the display-side
validator — so the unauthenticated broadcast channel can't become rod
control.

Open question #4 answered for 1.0: **read-only + SCRAM**. That is still
all `rbmk-controld` does by itself. 1.1.0 below is write control, earned
as a separate service.

### 0.2.0 — the panel

`rbmk skala` draws the operator panel: a coordinate-ruled **core map**
of one reading per channel, a rail of lettered parameter keys (N power,
T core temp, X steam, K rod depth, G coolant) that swap what the map is
showing, plus **alarm** and **trend** pages. `rbmk skala --wall` drives
every screen on the machine at once, each with a different page;
`rbmk wall` prints what each would show.

Three things in it are load-bearing rather than cosmetic:

- **The coolant ramp is inverted.** 100% is healthy and `waterMin` is a
  scram, so its colour is measured downward. Drawn on the normal ramp a
  dry loop would render in the same calm blue as a cold core — the
  display would be calmest at the moment it should be loudest. Pinned
  from both directions, and pinned again on the satellite's copy.
- **A SCRAM or stale telemetry takes the wall over.** Unpinned panes
  switch to the alarm page; a wall showing a tidy trend during a scram
  reads as normal, which is worse than a blank one. A *warning* does
  not, because a wall that seized every screen on every advisory would
  train the room to ignore it.
- **A missing reading is drawn as missing.** Never blank (which would
  shrink the visible core every time a reading dropped out) and never
  the bottom colour band (which would make it look cold).

### 0.2.0 — a defect this fixed

Telemetry went out as a TOS protocol `MSG` packet. `net/trust.lua`'s
PERMISSIONS table allows `msg` only at TRUSTED, and displays are
**untrusted by design** (§Protocol) — so every satellite would have
dropped every frame at the trust gate, and an OpenOS satellite could not
have parsed it at all (`net/protocol.lua`: TOS machines only talk to TOS
machines). The broadcast could not reach the audience it was written
for. Nothing caught it because the display half did not exist yet.

It is now a **raw modem broadcast on port 2200** of fixed primitive
arguments — no serialized table, so there is no parser for an
unauthenticated channel to attack. Still strictly one-way: the
controller never opens the port, so telemetry gives the machine that
owns SCRAM no inbound network path.

### 1.0.0 — the binding stops being a guess

Everything above shipped against *candidate* method names (`getTemp`,
`getFlux`, `setAZ5`, ...) that nobody had checked. Opening the mod's jar
showed the shipped profile could not have bound beyond the component
type: **there is no `getTemp`, `getFlux`, `getWater` or `setAZ5`**. The
real console exposes exactly seven callbacks — `getColumnData`,
`getRBMKPos`, `setLevel`, `setColumnLevel`, `setColorLevel`, `setColor`,
`pressAZ5` — all `direct`, and everything a supervisor wants has to be
derived from per-channel reads.

What changed, and why each piece is the way it is:

- **`core.scanCore`** aggregates the 225 positions into the readings the
  rules need (README has the table). Pure, so it is tested against
  tables shaped exactly like the mod's reply.
- **A `melt` reading and `meltWarn`/`meltScram` limits** (80/90 % of the
  fuel's own melting point). Fuel melting is the hazard that ends a run
  and it differs per fuel, so it is a percentage of each rod's own
  `coreMaxTemp`, not an absolute temperature. The hull limit stays: one
  column past 1500 melts regardless.
- **SCRAM result handling.** `pressAZ5` returns `"No control rods found"`
  rather than raising. A call that moved no rod is not a SCRAM; the
  redstone line still gets its turn. Pinned by test.
- **One scan per poll**, shared by the safety rules and the core map.
- **`rbmk survey` proves the link**: it asks `getRBMKPos`, scans once,
  and prints the channel count by kind and the hottest hull and rod.
- The old name-matching profile stays as `hbm-generic` for a fork that
  really has getters, and is no longer the default.

### 1.1.0 — reactor-guard

The operator agent (`cluster/ai-operator-spec-draft.md`, section 6) wants to
ask for reactor power. What was decided, and why:

- **A second service, not a mode of the first.** "Nothing arriving over the
  network can move a rod" is worth more as a sentence with no conditions in
  it than as a default setting. Not started, `reactor-guard` leaves it true,
  and a test counts the controller's network handlers: none.
- **The controller stays the only code that touches the console.** It grew
  one function, `moveRods(rods, level, why)`, which checks for a SCRAM and a
  fresh `ok` reading itself, and `requestScram(why)`, the same latch the
  poll uses. A guard with a bug in it still cannot withdraw a rod out of a
  warning.
- **The revert runs in the controller's poll**, through a hook. A timer in
  the guard, or a packet, would be one more thing that can fail in exactly
  the situation the revert is for.
- **It only ever pushes in.** The target of a revert is
  `min(what was applied, safe_level)`. The spec's first draft had
  `safe_level = 0.70`, on the idea that 0 is out; on the real console 0 is
  fully *in*, so that would have pulled the rods most of the way out when
  the link died.
- **setColorLevel rather than setLevel.** `setLevel` puts every manual rod at
  one level. A colour group leaves the operator's own pattern alone, so that
  is what the config recommends, and it defaults to no rods at all.
- **`getColumnData` gives a rod's position, not its target**, and rods take
  about 18 seconds from end to end. The guard therefore compares later
  requests with the level it last *applied*, and only the first one with
  where the rods are.
- **Rods found below where they had already got to were put there by
  somebody.** The guard hands them over and switches the agent off, rather
  than fighting a hand on a lever.

- **What the agent holds is on disk before a rod moves, and the controller
  undoes it.** The file is read by `rbmk-controld` at its start, because the
  guard itself refuses to start without a network or a config, and those are
  the days a level is left standing. A raise that cannot be written down is
  refused. A file that cannot be read counts as a level of 1.
- **Unknown means in.** Rods the scan cannot see after a restart, or a guard
  that raises five polls in a row, get a target of 0 rather than
  `safe_level`: only 0 is never a withdrawal.

What the console cannot tell us, and so is not claimed: whether the rods
that were told to move are moving. A ReaSim rod without power accepts its
target and stays where it is. So the guard looks again after a minute, tells
them once more and says so on the screen; it cannot do more than that.

### Open questions, updated

1. **HBM RBMK OC component names + methods — ANSWERED (1.0.0), from the
   jar.** What remains is verification in a world: that a console linked
   to a built core returns the shapes `test_rbmk_ntm.lua` assumes, and
   that the scan's per-tick cost is acceptable on a real CPU tier.
   `profile.columns` is retained for the generic profile only.
2. **Telemetry frame size — ANSWERED.** A full 15x15 core map of five
   parameters is ~3.6 KB packed, and the whole wire frame ~3.8 KB,
   against `protocol.MAX_SIZE` of 8192. As plain Lua tables the same
   data is roughly 12 KB, which is why the map is a packed base-36
   string. No delta encoding needed. Pinned by test.
3. Multi-reactor: still untouched. The panel takes a reactor `name` from
   the frame, so several controllers on one port would interleave —
   a display would need to filter on it.
4. Answered in 1.0 (read-only + SCRAM), and again in 1.1.0 (a level,
   through `reactor-guard`).

### Next
1. **The in-game survey** — run `rbmk survey` against a console linked
   to a real core. Expect `usable: YES`, `core: linked`, and a channel
   count that matches what was built. Then look at `rbmk status` on a
   healthy run at full power and set `fluxWarn`/`fluxScram` above it:
   those two limits are the only numbers here that are still a first
   guess (the summed rod flux has no published scale).
2. Then verify the panel in-world: cell alignment at 15x15 on a tier-3
   screen, the satellite's GPU time-slicing across more screens than
   GPUs, and whether `mapInterval` needs raising on a real console.
3. The same for `reactor-guard`: that a colour group painted at the console
   follows `setColorLevel`, how fast it travels, and that the level read
   back settles where it was sent (the tests assume a tolerance of 0.005).
4. Multi-reactor (#3) if more than one reactor ever shares a port.
