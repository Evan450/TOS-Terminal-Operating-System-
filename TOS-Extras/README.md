# TOS Extras

Optional add-ons for TOS: programs, games, drivers and services that run on TOS but are not part of the OS. None of them is installed with TOS. They ship as the **Optional Utilities** pack, a pick-and-choose set modelled on MS-DOS 6.22's Supplemental Utilities Disk, and each is its own package, so you can take almost any subset: the few that need or exclude another are listed under [Conventions](#conventions).

## Installing them

**With an internet card**, which is the easy way, as admin:

```
pkg repo add utils https://raw.githubusercontent.com/Evan450/TOS-Terminal-Operating-System-/optional-utilities
pkg search
pkg fetch <name>
```

The first line only needs doing once on each machine. (TOS manual, §7.9.)

**From a floppy:** insert the Optional Utilities disk and run `pkg install`. It opens a checkbox picker grouped by category: tick what you want and it installs the lot in one pass. `pkg install <name>` installs one add-on by name. To make a disk, build one as described under [Building the pack](#building-the-pack), or run `pkg make-disk <mount>` on a machine that already has the add-ons.

Every add-on marked **Root** below needs root, not just admin: the services (`mail`, `intercom`, `rbmk-control`, the three cluster packages, `webproxy`, `logwall`, `ai-exec`, `ai-uplink` and `foreman`) run at boot outside the package sandbox, and a `selftest` check runs inside the kernel.

The signed pack is published on the repository's `optional-utilities` branch. This directory is the source, and the pack can trail it until its next signing; the picker shows the version of each package it offers.

## The add-ons

Grouped as the picker groups them, in its order. Each name links to that add-on's README: what it does, how to use it, and where its files go.

**Games**

| Add-on | Command | What it is |
|---|---|---|
| [snake](modules/snake/README.md) | `snake` | Classic snake, with a high-score board for each player. |
| [tetris](modules/tetris/README.md) | `tetris` | Classic Tetris, with levels and a high-score table for each player. |
| [ttt](modules/ttt/README.md) | `ttt` | Tic-tac-toe against a machine that cannot lose, or two players at one keyboard. |

**Productivity**

| Add-on | Command | What it is |
|---|---|---|
| [calc](modules/calc/README.md) | `calc` | A spreadsheet the Lotus 1-2-3 way: the control panel, / menus, pointing at cells, formats, copy and move, sort, graphs. Prints through `printer` and into `write` when they are installed; nothing in a cell can ever run as code. |
| [write](modules/write/README.md) | `write` | A word processor that shows where the printed page breaks as you type, and what it will cost in paper and ink. Brings `printer` with it. |
| [helper](modules/helper/README.md) | `helper` | Learns what you do when, and offers up to nine lines that fit the moment, each with its reason, at one key. Off until you switch it on. Root. |
| [pic](modules/pic/README.md) | `pic` | Shows a MineOS `.pic` or a PNG on any GPU, from a disk or a URL, and turns a PNG into a `.pic`. |

**Network**

| Add-on | Command | What it is |
|---|---|---|
| [mail](modules/mail/README.md) | `mail` | Store-and-forward email between TOS machines, sealed end to end, with no server. Root. |
| [intercom](modules/intercom/README.md) | `intercom` | Facility announcements: a recorded message plays from tape, and the same words go out over the network. Root. |
| [logwall](modules/logwall/README.md) | service, `logwall` | A wall display: scrolls this machine's log, and the lines trusted machines send it, over the whole screen. Root. |
| [cluster-master](cluster/README.md) | service, `cluster` | The cluster's one control machine: registers Managers, schedules jobs, keeps the persistent state. Root. |
| [cluster-manager](cluster/README.md) | service, `cluster-manager` | A compute machine: takes the Master's assignments and runs them, itself or on OpenOS workers beside it. Root. |
| [cluster-storage](cluster/storage-skeleton/README.md) | service | A Storage Node: the scratch tier the cluster Master spills oversized task lists into, alone or as one member of a pool the Master spreads keys across. Root. |
| [web](web/browser/README.md) | `web` | A text-mode browser: headings, paragraphs, lists, links and `<pre>`, read with this machine's internet card or a trusted peer's `webproxy`. |
| [webproxy](web/proxy/README.md) | service, `webproxy` | Fetches allowed pages for trusted peers with no internet card, and keeps what it fetched. Root. |
| [ai-exec](cluster/ai-exec/README.md) | service, `ai` | An operator agent for the cluster Master: a language model proposes one action per turn from a fixed list. Every change is rate-limited; forgetting a Manager, submitting a job or shutting a reactor down also waits for a person's `ai confirm`. With `rbmk-control`'s `reactor-guard` it can ask one reactor for more or less power. Root. |
| [foreman](cluster/foreman/README.md) | service, `foreman` | A foreman for the cluster Master. People sign on for a shift with an access code, an identity tape or both, and everything done on a shift is written in a log that shows when it was altered. Root. |
| [ai-uplink](cluster/ai-uplink/README.md) | service, `ai-uplink` | Carries the agent's turns from the Master to the model proxy ([cluster/ai-proxy](cluster/ai-proxy/README.md)), on a separate box with an internet card. Root. |

You don't usually install the cluster packages by name: `cluster-setup`, which is part of TOS itself, picks the right one for a machine's role and installs it. See [cluster/README.md](cluster/README.md).

**Storage**

| Add-on | Command | What it is |
|---|---|---|
| [blockfs](modules/blockfs/README.md) | through `drive` | TBFS, a real filesystem for unmanaged drives, which TOS can even boot from. |
| [tape](modules/tape/README.md) | `tape` | Everything a Computronics tape drive does: file archives, audio, raw bytes and encryption. |

**Security**

| Add-on | Command | What it is |
|---|---|---|
| [tape-authenticator](modules/tape-authenticator/README.md) | `tape-auth` | A tape as an unforgeable keycard, carrying a private log and a personal command menu. |

**Drivers**

| Add-on | Command | What it is |
|---|---|---|
| [mouse](modules/mouse/README.md) | `mousetest` | Makes the TOS shell clickable and scrollable, and gives programs `require("mouse")`. |
| [printer](modules/printer/README.md) | `printer` | Prints on PC-Logix's OpenPrinter, checking the paper and ink before a job starts. |

**Control**

| Add-on | Command | What it is |
|---|---|---|
| [rbmk-control](rbmk/README.md) | `rbmk` | A safety supervisor and operator panel for HBM's RBMK reactors, bound to the mod's real `rbmk_console` (read from its jar). Its second service, `reactor-guard`, lets the operator agent ask for a rod level inside limits you write. Root. Not yet run against a world: `rbmk survey` first. |
| [rc-pilot](modules/rc-pilot/README.md) | `rc` | Fly a robot or drone from the keyboard, with every keystroke signed. `rc scan` finds the robots in range and shows their addresses. |

**Automation**

| Add-on | Command | What it is |
|---|---|---|
| [stock](modules/stock/README.md) | `stock` | Totals every item in the chests around a transposer, and warns when something runs low. |

**Dev**

| Add-on | Command | What it is |
|---|---|---|
| [selftest](modules/selftest/README.md) | `selftest` | The boot self-test battery: checks that run inside the kernel on real hardware, for testing what you add to TOS. Root. |

**HBM Nuclear Tech**

| Add-on | Command | What it is |
|---|---|---|
| [warhead](modules/warhead/README.md) | `warhead` | Designs the best custom nuke for the blast you want, and simulates any of the mod's warheads first: crater, blast, radiation, fallout, and how thick a shelter must be. Reads a real bomb through a transposer. |

### Here, but not on the pack

| Path | What it is |
|---|---|
| [pane-ui/](pane-ui/README.md) | PaneUI, the TOS look and file manager for OpenOS machines. One file, copied by hand rather than installed with `pkg`. |
| [prefab](modules/prefab/README.md) | A base designer: lay out a base from hallways and rooms, or draw blueprints in slices along X, Y and Z, count what a build takes, read a real site with a geolyzer, and write a program for a robot to build it. Works with `stock`, `printer` and `calc`. 0.7.2, held back until a robot has built one in a real world. |
| [robot/](robot/README.md) | The program on the robot's own chip for `rc-pilot`. The rc-pilot package ships it ready to burn. |
| [cluster/openos/](cluster/README.md) | The cluster's OpenOS worker and its setup wizard, copied onto OpenOS machines by hand. |
| [cluster/ai-proxy/](cluster/ai-proxy/README.md) | The model proxy `ai-uplink` talks to: a Python program for a real computer, not a TOS package. `ai-exec` and `ai-uplink` do nothing without it. |
| [rbmk/openos/](rbmk/README.md) | `rbmk-display.lua`, a reactor display for an OpenOS machine, copied by hand. |
| [web/](web/README.md) | The design behind `web` and `webproxy`. Its build steps 1-4 are those two packages; step 5, a cluster back end for the page cache, is design only. |

A package below version 1.0.0 is not finished, so it stays off the pack: the builder goes by the version number and prints each one it skips, and why. Today that is prefab (0.7.2) alone; every other package is 1.0.0 or later.

## Building the pack

`build/` holds the builder. Run `build-disk.ps1` from PowerShell, `build-disk.cmd` from cmd.exe or `build-disk.sh` from a POSIX shell: it finds every add-on with a `package.lua` and lays the pack out in `dist/optional-utilities/`, split across as many 512 KB floppies as the set needs (two, today). `--install <dir>` copies a single-disk build onto an OpenComputers floppy folder and refuses a split one, so today you copy each `dist/optional-utilities/diskN/` yourself. `lua build/make-repo-index.lua` writes the `programs.cfg` that `pkg fetch` reads. [build/README.md](build/README.md) explains the packing, the set manifest each disk carries, and signing.

`dist/` is build output: regenerated by every build and safe to delete.

Every add-on's Lua tests run with the OS's own: `python run_tests.py` in the TOS source. The model proxy's are Python and run on their own: `python -m pytest cluster/ai-proxy/test_ai_proxy.py`.

## Conventions

Each package (a directory with a `package.lua`) should be a self-contained installable unit, so the picker can offer it as a separate checkbox. Don't introduce cross-Extras dependencies without flagging it: the user should be able to install any subset without surprise. This is why the games ship as **three standalone packages** (`snake`, `ttt`, `tetris`) rather than one bundle: you can take Snake without Tic-Tac-Toe.

**Flagged cross-Extras dependencies.** Four packages `require` another, and `requires` also means the packer keeps each pair on the same floppy:

- **`write` → `printer`.** It is here rather than merged because the two are genuinely separable in use: plenty of machines want the driver and the `printer` command with no word processor anywhere near them. The reverse is not true — the word processor's whole point is the page, the page model lives in the driver's `printerfmt.lua`, and a `write` that shipped its own copy would be two definitions of "how tall is a page" drifting apart. The picker auto-selects `printer` alongside it, marks it `[+]`, and counts it in the install set, so nothing installs behind your back.
- **`ai-exec` → `cluster-master`.** ai-exec is the operator agent's gate on the Master, so it has nothing to run on without one.
- **`foreman` → `cluster-master`.** The Foreman works through the Master's own job list and shares its memory, so it lives where that is.
- **`cluster-storage` → `cluster-manager`.** A known wart: the storage node needs only the shared `cluster.protocol` module, which ships inside `cluster-manager`, so installing it also brings a Manager daemon it never runs. A small `cluster-protocol` package of its own is the real fix (`TOS-Dev/TODO.txt`).

**One package excludes others.** `ai-uplink` conflicts with `cluster-master`, `cluster-manager` and `ai-exec`: it is the one box with an internet card, and a cluster machine runs job code from the Master, which must not happen next to that card ([ai-operator spec](cluster/ai-operator-spec-draft.md) §1.4).

**Optional integration is not a dependency.** A package may use another when it is installed and work fully without it: calc's `/Print` offers Printer only with the `printer` driver and Document only with `write`, finds them by their files, and loads them only when used. The manifest says so with `recommends`, and declares any capability the integration needs (calc's `peripheral.printer`), so `pkg info` stays the record of what a package can touch. A package that opens files says which in `handles` (TOS manual, §7.3), and TOS ranks the candidates by rule rather than by which was installed first.

**Categories.** A manifest may declare `category = "..."`. The picker lists games, productivity, network, storage, security, drivers and control first, in that order, then any other category alphabetically (the set uses automation, dev and hbm), then uncategorised packages under "misc" / Other. Keep a package's *scope* to one program; use the category to relate it to its neighbours.

When adding a new add-on, give it its own subdirectory, a clear entry point, and a `README.md` saying what it is, how to install and use it, and where its files go. Add a row for it to the catalogue above.
