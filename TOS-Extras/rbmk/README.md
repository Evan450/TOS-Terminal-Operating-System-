# RBMK reactor supervisor (HBM Nuclear Tech Mod)

Safety supervisor and operator panel for HBM's RBMK multiblocks. The
safety-critical controller runs on TOS; the display walls are cheap and
disposable, which is the same split the cluster add-on uses.

**Bound to the mod's real console, not yet run against it in a world.**
The component is `rbmk_console`; it is read one channel at a time with
`getColumnData(x, y)` and shut down with `pressAZ5()`. Those names, and
the shape of what `getColumnData` returns, were read off the mod's own
bytecode with `javap` (HBM-NTM 1.12), not guessed. What a jar cannot
tell us is how it behaves in play, so **run `rbmk survey` before you
start the service** — it proves the console is linked to a reactor and
that a full scan of the core comes back. Everything that is pure — the
safety rules, the scan's arithmetic, the panel's geometry and colour,
the wire format — is tested off-box. See [Plan.md](Plan.md).

## What's here

| Path | What it is |
|---|---|
| `controller-skeleton/` | The `rbmk-control` package (v1.1.0, `kind="service"`). Two services, `rbmk-controld` and `reactor-guard`, both installed DISABLED. |
| `openos/rbmk-display.lua` | The OpenOS display satellite. Single file, read-only, never transmits. |
| `test_rbmk.lua` | Binding + safety rules (73 assertions). |
| `test_rbmk_skala.lua` | Panel model, display wall, wire format, and the satellite's copied constants (196). |
| `test_rbmk_panel.lua` | End-to-end: console → controller → wire → painted screen (75). |
| `test_rbmk_ntm.lua` | The real-console driver: scan arithmetic, SCRAM result handling, a failed SCRAM tried again, survey, service (146). |
| `test_rbmk_guard.lua` | The guard's rules: the config, the envelope, the deadman (125). |
| `test_reactor_guard.lua` | The controller, the guard and the Master over two real `kernel.net`s, with rods that travel (171). |
| `test_reactor_faults.lua` | Damage and failure: the wrong console, a broken config, a power cut under a level, rods without power, an old order played back (88). |
| `guard_rig.lua` | What those two machines are made of. Also used by ai-exec's own test. |

Run them from the `TOS-Extras` root: `lua rbmk/test_rbmk.lua`, and so on.

## The commands

```
rbmk survey            what the console REALLY exposes, and how it binds
rbmk status            live reading + safety evaluation
rbmk limits            the active safety limits
rbmk scram             manual shutdown
rbmk skala [--wall]    the SKALA information panel
rbmk wall              what each screen on this machine would show
rbmk guard             what the operator agent may ask here, and what it has asked
rbmk guard off | on    the switch (admin); off stays off until `rbmk guard on`
```

`rbmk skala` draws a coordinate-ruled **core map** of one reading per
channel, with a rail of lettered parameter keys — **N** power, **T**
core temp, **X** steam, **K** rod depth, **G** coolant — that swap what
the map shows, plus **alarm** and **trend** pages. Arrow keys move an
inspection cursor; `Q`, Ctrl+Q or F10 leaves. It says WARN, with the
reason on the alarm page, while the service is not running or a SCRAM
that fired has not been cleared, however good the readings are. A screen
too small for the map lists the readings and what is wrong.

`--wall` drives *every* screen on the machine, each with a different
page. It is opt-in because TOS is multi-seat: painting every display by
default would take over screens other logged-in operators are working
at.

## What the console gives us, and what we make of it

`getColumnData(x, y)` takes `x, y` in `0..14` — the console's own frame,
which the mod rotates to the world — and returns a table for a channel
or `nil` where there is none. The keys that matter: `type`, `hullTemp`,
and per kind `coreTemp`/`coreMaxTemp`/`enrichment`/`fluxQuantity`
(fuel), `level` (control), `water`/`steam` (boiler, in mB).
`core.scanCore` folds all 225 positions into the readings the safety
rules use:

| Reading | Is | Why this and not the mean |
|---|---|---|
| `temp` | hottest hull of any column, °C | one column over 1500 melts, whatever the rest are doing |
| `melt` | hottest rod as a **% of its own fuel's melting point** | fuels differ, so one temperature limit would be wrong for most of them |
| `flux` | sum over the rods | first-guess limits — calibrate on a healthy run |
| `rodDepth` | mean insertion of the control rods, % | `level` 0 is fully **in**; that is what AZ-5 sets |
| `water` | the **lowest** boiler feed tank, % of 10000 mB | an average hides the one that ran dry |
| `steam` | mean boiler steam, % of 1,000,000 mB | |

A reading with nothing to read from (no boilers, no control rods) is
`nil`, never `0`. The scan is always the full 15×15 whatever footprint
the panel draws, and the same scan feeds the core map, so a poll costs
225 `direct` component calls and not 450. A channel that raises is
counted as `unread` and warns; a console that returns nothing at all
has no temperature, which the safety rules treat as a SCRAM.

**SCRAM, honestly.** `pressAZ5()` sets the target of every *manual*
control rod within 7 blocks of the core centre to 0. It does not raise
when there are none — it *returns* `"No control rods found"` — so the
controller treats a returned message as "that did not shut anything down"
and tries the redstone line too. If nothing worked, the SCRAM is still
wanted: it is tried again on every poll until something accepts it, even
if the readings recover, and until then the panel, the displays and
`rbmk status` say `SCRAM FAILED` and why. Only one that worked latches.
It is pressed again only when the core is over a limit a minute or more
later with rods still out: they had no power, or somebody withdrew them.
Automatic control rods are not driven
by it, and the ReaSim control rods only move while they have power, so a
core whose rods can lose power wants the hard-wired AZ-5
(`az5RedstoneSide`: 0 to 5, or a name such as `"back"`). `rbmk limits` and
`rbmk survey` say so when that line cannot work, because the side is none or
there is no redstone card, and a line that cannot work does not count as a
way to shut the core down.

**Which console.** The one of the profile's own type, and the lowest address
when there are two, which the log then says. `address` in `/etc/rbmk.cfg`
pins one: if that one is not there, nothing else is taken in its place. The
service refuses to start, looks again every 30 seconds, and `rbmk scram`
says it failed (the redstone line still fires).

**A damaged `/etc/rbmk.cfg`** does not leave the core unwatched: the built-in
limits apply, and because those are not the limits you wrote, the state is
never better than a warning, on every screen, until the file is right and
the service restarted.

## reactor-guard: letting the operator agent ask for power

The cluster's operator agent (`ai` on the Master, see
[ai-exec](../cluster/ai-exec/README.md)) can turn a reactor's power up and
down, inside limits you write. It is a **second service, off until you
start it**, and starting it is the decision: without it, nothing that
arrives over the network can move a rod.

1. The reactor's machine needs a network card and `rbmk-controld` running.
   It and the Master must trust each other: `net trust <address> full` on
   both, the same secret on both.
2. Paint the control rods the agent may use in one colour at the console.
3. `edit /etc/reactor-guard.cfg`: put the Master's full address in
   `master`, the colour in `rods` (0 red, 1 yellow, 2 green, 3 blue,
   4 purple), and set `level_max` to the most you want.
4. `service start reactor-guard`. On the Master, put this machine's address
   in `guard` in `/etc/ai-exec.cfg` and restart `ai-exec`.
5. `rbmk guard` shows what you allowed and what is being asked.

**A level is how far the rods are out**: 0 is fully in, 1 is fully out. That
is the mod's own scale, and it means `safe_level` has to be *low*.

**`rods` is empty on purpose.** A level puts every rod of the group at the
same height. `rods = "all"` does that to every manual rod within 7 blocks of
the core centre and flattens any pattern you set by hand; a colour group
leaves the others alone.

What it does with a request:

- **Outside the envelope** (`level_min`, `level_max`): brought to the edge,
  and the answer says so.
- **More power** is taken only while the controller's own verdict is `ok` on
  a fresh reading, at most `level_rate` (0.05) per request and one raise
  every `raise_interval` (10 s). The first request starts from where the
  rods really are.
- **Less power** is taken in a warning too, at once, however large.
- **More power that cannot be written down first** is refused. A raise is
  noted in `/var/lib/reactor-guard.dat` before a rod moves, so that a power
  cut a moment later does not leave rods out that nobody knows of.
- **An order from another time** is refused: each carries a ticket from the
  guard's last answer, good for one level and for this run of the machine.
- **After a SCRAM** nothing is taken until you restart `rbmk-controld`.
  The machine losing power is not you: after that the agent stays off until
  `rbmk guard on`.
- **AZ-5 from the Master** goes to the same shutdown as `rbmk scram`: tried
  on every poll until something accepts it, and pressed once even when
  `rbmk-controld` is not running. The answer says whether it worked.

**The rods go back in by themselves.** The Master renews a level every ten
seconds for as long as the agent is on. `ai off`, a Master that crashed, a
dead relay and a dropped trust all look the same from here: `setpoint_ttl`
(30 s) without a renewal and the rods go to `safe_level` (0.10), or stay put
if that would pull them *out*. The same happens `hold_max` (30 minutes) after
the request however well it is renewed, when either service is stopped, and
after a restart of the machine under a standing level. It is the controller's own poll
that does it, so it needs neither the network nor the guard's own timer, and
after a restart not even a guard that starts: with its config damaged or its
network card gone the rods still go in (all the way, when there is no
config to say what `safe_level` is). A
console that refuses is asked again on every poll, and the log and a box on
the screen say the rods are still out. The guard never raises a level by
itself.

**When nobody can tell, the rods go in.** A note on disk that cannot be read
counts as "something stood". Rods the scan cannot see go to 0 after a
restart. A guard that keeps failing on the controller's poll has its rods
put in without it. A SCRAM that nothing had accepted when the power went is
pressed again. Rods that were told to go in and have not moved a minute
later, for want of power, are told again, and a box on the screen says so.

If somebody puts the group's rods in by hand, with a SCRAM on the block or a
lever, the guard lets go of them, and the agent stays off until
`rbmk guard on`, whatever happens to the machine in between.

A value in the config that is missing or makes no sense is replaced by a
stricter one, never by none, and `rbmk guard` lists it.

If the [intercom](../modules/intercom/README.md) package is on the machine,
a raise is announced before it happens and so is a revert
(`announce = false` to stop that).

## Upgrading from 0.x

Delete any `profile = { ... }` block from `/etc/rbmk.cfg`. It overrides
the new default, its guessed method names do not exist on the real
console, and the service will (safely) refuse to start with it.

## Things worth knowing before you change anything here

- **The coolant ramp is inverted.** 100% is healthy, `waterMin` is a
  scram, so its colour is measured downward. On the normal ramp a dry
  loop would draw in the same calm blue as a cold core — the panel would
  be calmest exactly when it should be loudest. Pinned by test in both
  directions, and pinned again against the satellite's copy.
- **Missing is not zero, and not empty.** A channel the console didn't
  report draws as `----` in the missing colour. Blank would shrink the
  visible core whenever a reading dropped out; the bottom colour band
  would make it look cold. Same rule the safety logic already follows.
- **A SCRAM or stale telemetry takes the wall over**, switching unpinned
  panes to the alarm page. A *warning* does not — a wall that seized
  every screen on every advisory would train the room to ignore it.
- **The core map is a lossy, display-only path.** It is quantised into a
  packed base-36 string so a full 15×15 grid of five parameters fits one
  8 KB packet (~3.6 KB; the same data as plain tables is ~12 KB). That
  is safe *only* because no safety decision reads it: `evaluate()` runs
  on the controller's own raw local reading.
- **Telemetry is a raw modem broadcast on port 2200**, not a TOS
  protocol packet, and it carries fixed primitive arguments rather than
  a serialized table. Both are deliberate — see Plan.md §0.2.0 for the
  defect that motivated the first and the reasoning behind the second.
- **The controller never listens.** It broadcasts and nothing else. That
  is why `rbmk wall` cannot list satellites: displays never register. The
  one way in is `reactor-guard`, a separate service you have to start, for
  one machine you have to name; `test_reactor_guard.lua` pins that with it
  not started the controller asks the network for nothing.
- **Every rod moves through `moveRods()` in rbmk-controld**, which checks
  for a SCRAM and a fresh `ok` reading by itself. The guard decides; it
  touches no console.
- **A setpoint is kept in `/var/lib/reactor-guard.dat`** while it stands,
  so that a machine that restarts under one knows to take it back.

## The OpenOS satellite

Copy `openos/rbmk-display.lua` to `/home/rbmk-display.lua` on each
display machine and run it. It needs a modem and at least one screen;
with more screens than GPUs it time-slices a GPU across them, so a
display wall costs one graphics card rather than four. Per-screen pages
go in `/etc/rbmk-display.cfg`.

It cannot `require` any of the controller's libraries — OpenOS doesn't
speak the TOS protocol and doesn't have them — so it carries copies of
the parameter table, the colour bands, the port and the wire format.
`test_rbmk_skala.lua` reads the file and pins every one of those against
the real module, and lifts its `cellText`/`bandOf` out to compare their
*output* too. A display that quietly disagrees with the controller about
which band is "alarm" is worse than no display at all.

## Version control

Part of the `Programs (Scripts)` monorepo; run git from the repo root.
