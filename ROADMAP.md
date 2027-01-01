# TOS Roadmap

What is actually open. Generated from our working notes, which are not published — the notes interleave open work with a long done-history and occasional machine-local paths, so this is the extracted, scrubbed view of it. Do not hand-edit; raise an item in an issue or pull request instead.

**31 open items.** This is the honest list, including the things deliberately *not* done and the reasons why — those entries are often the most useful ones to read before proposing a change.

| Status | Count | Meaning |
|---|---:|---|
| Open bug | 0 | Known broken. Fixing one of these is the most valuable thing you can do. |
| In progress | 1 | Started, unfinished. Ask before duplicating the work. |
| Planned | 14 | Planned or under investigation. Most contributions belong here. |
| Idea / far future | 16 | Idea, no commitment. Discuss before building. |

**By area:** [Testing in the game](#testing-in-the-game) (5) · [Add-ons](#add-ons) (4) · [Packages](#packages) (6) · [Networking](#networking) (1) · [Security and accounts](#security-and-accounts) (2) · [Boot, memory and the kernel](#boot-memory-and-the-kernel) (4) · [Files and storage](#files-and-storage) (1) · [Shell and interface](#shell-and-interface) (3) · [The project](#the-project) (5)

The *Testing in the game* items need a real OpenComputers machine to check — the off-box suite runs on stock Lua and cannot see that class of bug. Many can now be run without Minecraft on the headless machine (`build/headless-session.py`); the rest are good contributions if you play the mod.

See [`CONTRIBUTING.md`](CONTRIBUTING.md) before opening a pull request.

## Testing in the game

### In-world checks the headless runner cannot do

*Planned* · from the round *What nobody wrote down (2026-10-26)*

IN-WORLD CHECKS THE HEADLESS RUNNER CANNOT DO. Belongs with NEXT REAL-MINECRAFT ROUND (REAL MINECRAFT ROUND, below):

- warhead (ce23a0b): no prediction has been compared with a real detonation, and the transposer's view of HBM items (fluid ids read as damage) is unverified.
- rbmk-control's hbm-ntm driver (99535a3): that a linked console answers in the shapes the fake does; what getColumnData's coordinates mean against getRBMKPos; coreTemp's units; the per-tick cost of a 225-call sweep on each CPU tier; real values for fluxWarn / fluxScram (the summed rod flux has no published scale, and the shipped config says so).
- once the mod is rebuilt and version-bumped: a FRESH world, the dungeon floppy, install from it, `about` names today's build.
- `stock` on a transposer, then a slot number from `inventory` against the same stack through inv.stacks().
- `components` with OpenSecurity's readers and door controller, an adapter on an ME controller and on an NTM battery, and the OpenGlasses terminal, recording the exact names the candidates below need.
- after the key-table fix: `keys set quit F4`, then the picker, a delete confirm, both mail UIs, intercom and `rbmk skala`.
- rbmk-control 1.1.0 on a real reactor: AZ-5 tried again until the rods are down, the line about it on the panel, and the telemetry after the network card was swapped. rc-pilot 1.3.1 with a key held and let go. Both before the pack is signed, if possible.
- a screen block added or taken away with `calc` or `web` in front: it draws itself again at the new size (454f76a1).
- a graphics card and a network card swapped while logged in.
- docs/screenshots/rbmk.png: the supervisor's core map on a linked console, 640x400 at 80x25 (SHOTS.md has the method). The README shows files.png in its place until it exists.

### Next real-minecraft round

*Planned* · from the round *Real Minecraft round (2026-08-11)*

NEXT REAL-MINECRAFT ROUND — the point of these four is that they were all reachable in one sitting, so the checklist is worth more than more off-box tests:

- attach a printer and run the whole printer/write path now that the cap actually arrives
- `stock` with a transposer, which by the above analysis has NEVER worked against real hardware
- `redstone`/`robot`/`inventory` from a shell, same
- boot from a read-only disk on purpose and confirm the banner, `df` and `doctor` all say so
- a T1 (192K) box: type `reboot` under memory pressure and confirm it now explains itself
- \[headless 2026-10-09: runs end to end, U too -- MULTI-DISK checklist; still worth seeing in a real world\]
- THE TWO-FLOPPY FLOW END TO END, which has never once run correctly: insert disk 1, confirm disk 2's packages are listed and dimmed with "On disk 2 (not inserted)", tick one, install, swap when asked, confirm it finishes in ONE run. Then the same again pressing U at the prompt and confirm the already-installed packages are really gone.
- check the boot banner's RAM line against `mem` — they read from the same place now and must agree
- THE EXIT KEYS, on every full-screen program: open `write`, `calc`, `stock`, `snake`, `ttt`, `tetris`, the picker and `rc-pilot` and confirm each one can actually be left WITHOUT touching Esc. This is the check that would have caught #7 and it takes two minutes.
- press Esc in one of them anyway and confirm the expected thing happens: the Minecraft screen closes and the program is still there when you re-open it. That is not a bug any more, it is the documented behaviour — but it is worth seeing once.
- `keys list`, then `keys set quit F4`, then open ttt, calc, write and stock in turn and confirm F4 closes ALL of them and ^Q no longer does. That single sequence is the whole feature; if one program ignores it, that program is still hard-coding a scancode.
- `keys set quit ^B` must be REFUSED and say why
- `keys reset`, then confirm ^Q works everywhere again
- `menu show`, then `menu hide "Flash EEPROM"`, then `menu reset`; then the same with --system as root and as a non-admin (the second must be refused by securefs)
- put deliberate junk in \~/.menu.cfg and confirm the bar still draws

HEADLESS 2026-10-09 -- everything here a machine with no mods can show, run on the headless machine with the Optional Utilities pack:

- exit keys: calc, write &lt;file&gt;, stock, snake, ttt play, tetris and the picker all leave on ^Q. stock did NOT -- its footer said "^Q quit" and only plain Q worked (fixed, stock 1.0.1, e212a02, waiting for the pack signing). rc with no address prints its setup help.
- `keys set quit F4`: ^Q no longer leaves ttt, F4 leaves ttt, calc, write and stock; `keys set quit ^B` "is reserved by the kernel and never reaches a program"; `keys reset` brings ^Q back.
- `menu show` / `menu hide "Flash EEPROM"` (one line fewer) / `menu reset`, and the same with --system as root (/etc/menu.cfg); as a USER --system says "Save failed (needs admin for /etc)". A junk \~/.menu.cfg ("junk junk {{{ not lua"): the bar draws.
- RAM: POST "Total Memory: 2048KB", boot banner "1803K free / 2048K total", `mem` "1416K used / 2048K total" -- the totals agree.
- the two-floppy flow: see MULTI-DISK. The 192K `reboot` line is moot: TOS needs 1 MB (THE RAM FLOOR IS 1 MB below).

STILL FOR A REAL WORLD: printer/write, stock on a transposer, redstone/robot/inventory from a shell, a read-only boot disk (a managed hard drive cannot be made read-only here, and TOS does not fit a floppy), Esc closing the Minecraft screen.

SINCE, ON THE RUNNER (2026-11-01..07): a read-only boot disk (--readonly-boot, 802e916: noticed, and the copy-to-hard-drive offer run end to end); stock on a stand-in transposer (stock 1.0.3); and `redstone` and `inventory` from a shell, which had NEVER worked: the shell held no caps at all (f647ab8), `redstone set` lied about bad levels (c3e5c03), plain `inventory` could not read (c1f5944). The runner gained --redstone for it. LEFT FOR A REAL WORLD, each needing what Ocelot does not have: printer/write (OpenPrinter), `robot` from a shell (TOS running inside a robot body), stock against a real chest with many slots, Esc closing the Minecraft screen.

### Emulator checklist - the RBMK SKALA panel (Extras, v0.2.0)

*Planned* · from the round *Signed manifests round (2026-08-11)*

Emulator checklist - the RBMK SKALA panel (Extras, v0.2.0). NOTE: all of this is blocked behind rbmk/Plan.md open question #1 -- the console's real method names -- which only an in-world survey can answer. Do the survey FIRST; everything below assumes `rbmk survey` reports `usable: YES`.

- `rbmk survey` against a real HBM console: does anything bind to `columns`? If nothing does, the panel is scalars-only and the core map never appears. That is a supported outcome, and the point of this check is to find out WHICH world we are in.
- `rbmk skala` on a tier-3 screen: 15x15 cells must line up with the column ruler. A cell that renders 5 characters shifts its whole row -- the off-box tests pin the formatter, but only a GPU proves the ALIGNMENT.
- the same at 80x25: the rail should be gone and the numbers should have survived (layout drops the rail before the digits, deliberately). Check the header still names the selected parameter, since that is the only place it appears without a rail.
- a screen too small for the core map: must print the SIZE IT NEEDS, not "too small", and still show the scalar readings.
- N/T/X/K/G swap the parameter; arrows move the inspection cursor and the status line follows it; TAB cycles the pages; Q leaves and GIVES THE SCREEN BACK.
- `rbmk skala --wall` on a multi-seat box: each seat shows a DIFFERENT page, and seats keep their identity across a reboot (they are sorted for that reason). Confirm plain `rbmk skala` leaves the other seats alone -- that is the whole reason --wall is opt-in.
- THE OVERRIDE: drive the core to a scram and confirm every unpinned pane switches to the alarm page, a pinned one does not, and a mere WARNING leaves the wall alone. Then pull the controller's modem and confirm every pane goes STALE.
- the OpenOS satellite: rbmk-display.lua on a second machine must render the same picture. Then give it MORE SCREENS THAN GPUs and confirm the time-slicing works and does not flicker or reset resolutions.
- `mapInterval`: watch for per-tick component-budget warnings on a real console. The map read is throttled separately from the safety poll precisely because this is unknown; if a real `getColumnData` is slow, this is the knob.
- colour on a TIER-2 GPU: the bands were chosen to survive 16 colours, unverified in-world.
- off-box tests cover the arithmetic, the wire and the painted CELL CONTENTS (against a fake display that models state); what needs a GPU is alignment, colour on real hardware, and the multi-seat/multi-GPU behaviour.

### Emulator checklist (needs OpenPrinter installed): Printer + word processor round

*Planned* · from the round *Printer + word processor round (2026-08-11)*

Emulator checklist (needs OpenPrinter installed):

- no printer at all: `printer` says so; `write` still opens, paginates and saves, and the rail says \[estimated widths\]
- with a printer: rail must flip to \[printer widths\], and the two must AGREE on where a long paragraph breaks (this is the one thing off-box tests cannot prove — if they disagree, the transcribed CharacterWidth table is wrong and printerfmt's W table is what to fix)
- `printer test`: the row of #s must reach the right margin and NOT be clipped. A short row means our measure and the printer's disagree.
- empty the paper slot -&gt; a 3-page job must be REFUSED with the shortfall named, and print NOTHING
- pull the paper mid-job -&gt; the error must report how many pages already came out, and they must be there
- an all-black document must leave the colour cartridge untouched (read the level before and after)
- one `.color` line: colour level drops by exactly 1
- a CENTRED black line still costs a colour unit (the alignment arg sits after the colour) — confirm the cost line predicted it rather than surprising you
- `printer scan` on a page printed by TOS -&gt; round-trips
- a 1.7-era printer if one is available: width/maxWidth absent, `printer` must say "older build: no width,..." and still print
- `write` a 25-line document: the page rule must appear between lines 20 and 21, and F5 page view must agree
- put `.title` at the top and confirm the rule does NOT move (the directive prints nothing; this is the drift regression the unit tests pin)
- print from `write` (F3) and from `printer file` on the same document -&gt; byte-identical pages

### Run a verification round in real Minecraft OpenComputers

*Planned* · from the round *Planned (near future)*

Run a verification round in REAL Minecraft OpenComputers: the Ocelot emulator has been running at \~6 TPS (cause unknown), which makes testing sluggish and may distort timing-sensitive behaviour (waits, live refresh, cooperative yields). Real-MC results are the ground truth anyway.

## Add-ons

### A manager's own scratch on public storage

*Planned* · from the round *What nobody wrote down (2026-10-26)*

A MANAGER'S OWN SCRATCH ON PUBLIC STORAGE. A node accepts writes to domain-&lt;id&gt;/ from a Manager its config declares, and cluster.placement knows where they go, but no Manager writes any: nothing yet needs it. Build it with the first thing that does.

### Optional Utilities candidates from the pack's own components

*Idea / far future* · from the round *What nobody wrote down (2026-10-26)*

OPTIONAL UTILITIES CANDIDATES FROM THE PACK'S OWN COMPONENTS. AUDIT 4 read every jar in the pack: nothing drives OpenSecurity, OpenGlasses, holograms, AE2, the geolyzer, printer3d or any NTM energy, radiation or non-RBMK reactor. Ranked value to the pack + value to public TOS users, 0-3 each: access control for OpenSecurity doors and readers on TOS accounts (3+2); an HBM energy monitor (3+2); a watchdog for unattended machines over mesh, notify and intercom (3+2); an AE2 source for stock (2+3); an OpenGlasses HUD (3+1); NTM radiation alarms, small enough to ride in the energy monitor (3+1); a hologram status board (2+2); a 3D-print helper (2+2); an EEPROM kit for microcontrollers and drones (2+2); a text-tools pack -- diff, sort, uniq, cut, tr, sed, hexdump, base64, sha256sum, tee, seq, sleep, yes (1+3); the other NTM reactors once rbmk-control's safety core generalises (3+1). Built since: the RBMK supervisor and the text-mode browser. Each is one package; none belongs in the base image. Confirm OpenSecurity's component names in-world first.

### Specialized per-machine launcher profiles (doors, reactors)

*Idea / far future* · from the round *Far future / ideas*

Specialized per-machine launcher profiles (doors, reactors).

### Tape "personal menu" ecosystem polish

*Idea / far future* · from the round *Far future / ideas*

Tape "personal menu" ecosystem polish.

## Packages

### Get listed in `oppm list`

*In progress* · from the round *Planned (near future)*

Get listed in `oppm list`: a PR adding this repo to OpenPrograms/openprograms.github.io's repos.cfg. The `master` branch (build/oppm/) makes `oppm register` work; repos.cfg is what makes TOS show up for people who never heard of it.

PR OPENED 2026-11-07, the operator's yes: https://github.com/OpenPrograms/openprograms.github.io/pull/28 (three lines). WAITS ON OPENPROGRAMS: that repo last merged a pull request in 2019, so it may sit. Close this when it merges, or when it is refused.

FOUND FIRST, AND FIXED: the master branch's bootstrap was a copy of the 2026-09-07 source, from before releases were signed, so `oppm install tos` installed TOS without the signature check the wget one-liner makes. programs.cfg now names main/bootstrap.lua (oppm fetches raw.githubusercontent.com/&lt;repo&gt;/&lt;key&gt;, so the first segment is the branch), the copy is gone from master, and the note's stale figures (\~1.5 MB; Lua 5.4 needing 1.8.0) match the README, which test\_oppm\_index.lua now ties them to. SEEN on OpenOS 1.8.9 with upstream oppm and a live Internet Card: register, info, install, then `bootstrap` from /usr/bin: "checking the publisher's signature... valid", 172 files in 139 s, Setup v1.5.0's language prompt.

### What the last check left (2026-12-26)

*Planned* · from the round *The operator's request of 2026-12-25*

WHAT THE LAST CHECK LEFT (2026-12-26). floorcheck and a real upgrade from the signed v1.5.0 had not been run for a month. Both found something, and it is fixed (a55e8d82, 4ab64010, 86248a66, and the newest copy of a package being taken, not the first found). What is left:

- START HERE. A 2 MB machine STOPPED during `pkg upgrade --all`: the blue "Unrecoverable Error: not enough memory". clusterd, ai-exec, intercom and mail ran, about 310 KB was free. Every package was still at its old version afterwards. Once in two runs on the headless machine; the second had `mem` typed before it and `pkg outdated` reading fewer manifests, so whether it is gone is NOT known. Not looked into. An upgrade that runs out of memory should be refused, as it is elsewhere. To see it: every signed package in /usr/repo, a fresh pack as the disk, start those four services, upgrade with --force and the two --allow flags.
- In the same place on another machine three of seven upgrades were refused for want of memory ("cannot read source file ... not enough memory for buffer allocation"). Nothing was lost and the old versions stayed. Trying those again once the others are done, with the garbage collected, would likely get them in.
- `pkg install <name>` still takes the first copy found. It should rank them as `pkg upgrade` and a dependency do.
- Memory. The Desktop, the menus and the Monitor cost about 120 KB: on 1.5 MB 330 KB is free after the login (450 on 11-21), with a network card 130 (280). Everything still opens there. A pass over what stays loaded behind the Desktop is the place to look. Run `python tos.py floorcheck` after anything that keeps more in memory.
- Between `pkg upgrade` and `service restart`, a package's command is the new one and its library still the old one. A command that calls something the old library lacks would end in an error until then. The commands of cluster-master, ai-exec, intercom, mail and webproxy were run in that state, old signed version to new, and all worked. cluster-storage has no command; its service restarted. cluster-manager and rbmk-control were not tried: no Master and no reactor there, so their services did not run.
- `rbmk scram` between an upgrade and the restart reaches the running controller again. Read from the code and held by a test on a stand-in; try it at a reactor with the checks in the world.

### The add-on index has room for about one more package (2026-12-31)

*Planned* · from the round *The operator's request of 2026-12-25*

THE ADD-ON INDEX HAS ROOM FOR ABOUT ONE MORE PACKAGE (2026-12-31). The pack published that evening had an index that cost 68,584 of the 65,536 a machine spends on one (pkgremote's MAX\_INDEX\_COST), and every machine refused the whole repo. It is 62,485 now, at about 2,230 a package, and make-repo-index.lua will not write one over the limit.

- For more room: raise MAX\_INDEX\_COST in a release, and let make-repo-index.lua's MACHINE\_LIMIT follow only once the machines out there have it. It is a security limit (a hostile index must not fill a 192 KB machine), so how far is THE OPERATOR'S CALL.
- "returned an index that is not a table" is the wrong thing to say of an index that is too big. The decoder's own words say so and are dropped.
- The comments beside the limit in pkgremote.lua and pkgops.lua still say the largest real index is charged 26 KB. Left alone so as not to make the release signed that day older than its source: change both with the next edit there.

### Slice 3: resolution

*Planned* · from the round *Federated package repos (2026-09-27)*

SLICE 3: RESOLUTION. Winner order: one shared copy satisfies everyone &gt; higher trust &gt; newer &gt; less disk; a tie asks. Private copies when no shared copy works; consensus and freshness across mirrors (a signature cannot stop a mirror serving an OLD signed version; agreement between repos can).

UPDATES FROM REPOS, BUILT 2026-11-05, ahead of the rest because it was a hole, not a refinement: a package installed with `pkg fetch` was never offered an update, since `pkg outdated` read mounted disks only and `pkg upgrade` could not fetch. Both read configured repos now, and the upgrade runs on the staged copy with every gate it has. SEEN against the real optional-utilities branch: snake 1.0.0 from a disk was listed, then upgraded to the signed 1.0.1.

Still not built: known repos (an upgrade has no floor, so it only reads configured ones), the winner order, private copies, mirror consensus.

WINNER ORDER DRAFTED 2026-11-06, NOT MERGED (the draft is kept apart from the release until it is finished). pkg.plan ranks every root's copy (shared copy in passes, claimed-signer trust, newer, smaller; ties to opts.chooseCopy or the earliest root, recorded in plan.ties), with slice 1's own-disk rule above it; the decisions are in docs/FEDERATED-REPOS.md. The existing package tests pass on it. Before merging: its own test (test\_pkg\_winner\_order.lua, named in the code, not written), the full suite and selftest, ties shown by `pkg install --dry-run`, and the shell passing a chooseCopy that asks.

WINNER ORDER MERGED 2026-11-06 with all four: test\_pkg\_winner\_order.lua (47; 22 of its first 42 fail on the old first-found code), the shell's chooseCopy (a box per other copy, --yes and seats that cannot ask keep the earliest; test\_pkg\_tie\_shell.lua, 26), ties in --dry-run and in every install's output, suite and selftest green. Two things the draft had wrong, both found by running it: the passes asked the operator the same question once per pass (answers are remembered now), and two unhashed copies with one package.lua and different files counted as identical, so a real tie was never asked (the files are compared when the manifest has no hashes). SEEN on the headless runner: --dry-run showed the tie, the box named both paths, "Use other" installed the other disk's file.

Still not built: known repos for upgrades, private copies, mirror consensus, upgrading a shared dependency.

BUILT 2026-12-24: upgrading a shared dependency (asked first, put back if the install then fails), freshness across configured repos (the one that has fallen behind is named and passed over for the same signer's newer copy), a fetch that installs everything or nothing, and `upgrade --all` in dependency order. Closed on the way: a package could ship /var/pkg/archive/\*, which the next boot laid under /usr past every check; a repo asked for A could answer with B; upgraded commands ran their old code until a reboot.

WHAT IS LEFT IS THE OPERATOR'S CALL, both written up in docs/FEDERATED-REPOS.md under Open questions: upgrades from repos that are known but not configured (recommended: only on `pkg upgrade <name>`, from the package's own `repos`, by the key it was installed with, while that key is trusted), and private copies (recommended: not until a package needs one; of 27 add-ons none names a version).

FOUND ON THE WAY, the operator's call: a fresh machine does not trust the Optional Utilities key, so everything fetched from the official repo says "valid, but the key was not trusted at install time". Shipping it trusted would make that read "trusted", and would make the key the one that decides what installs without asking.

ANSWERED 2026-11-05: the installer asks whether to trust the Optional Utilities key, showing its fingerprint, and the operator decides (8bda89c). Seen through real GitHub on 2026-11-06: a signed install answered yes lists discover at 335F F7B2 43C5 1D97.

### Slice 4: discovery and revocation

*Idea / far future* · from the round *Federated package repos (2026-09-27)*

SLICE 4: DISCOVERY AND REVOCATION. Opt-in bounded crawl over index `siblings`; signed revocation/rotation notices (revocations honoured automatically, successors never trusted automatically); in-world repos over the modem network; namespaced names.

### Not done, deliberate: OPPM's master list

*Idea / far future* · from the round *Internet card + remote pkg round (2026-08-04)*

NOT DONE, deliberate: OPPM's MASTER LIST (the index-of- indexes at openprograms.github.io that lets `oppm` search every registered repo). TOS works one repo at a time by URL. Adding it means trusting a list of hosts you did not write down, which is exactly what the allowlist exists to prevent — it needs an operator-facing "add all of these?" step, not a silent federation.

## Networking

### Later: per-group mesh sealing

*Idea / far future* · from the round *Intercom round (2026-07-28)*

Later: per-group mesh sealing (today a group send is N sealed unicasts, which is correct but O(N) floods). The other half, `intercom cue add` and `cue rm`, is built (6326161e, 2026-12-24).

## Security and accounts

### Run-this-once confinement

*Idea / far future* · from the round *What the rest of the field does better (2026-09-20)*

RUN-THIS-ONCE CONFINEMENT. Plan9k composes namespaces at launch from the command line: `sandbox wl fc0 wl fcd component spawn /bin/a.lua` (exactly two components), `sandbox module spawn ...` (fresh module namespace), quietin/quietout/quieterr. Their cgroup kinds are signal, filesystem (a root, i.e. chroot), network, module (its own package.loaded/preload) and component (whitelist/blacklist, parent-chained allow(addr)), inherited from the spawning thread.

Our caps are declared in a package manifest and accepted by an admin at install; progenv.lua already builds a process env from an opts.caps table. What is missing is the operator verb: run THIS program, right now, with no network -- the thing you want when someone hands you a script and you are not installing it as a package. A front-end over progenv and the existing cap vocabulary, not new mechanism.

\[\*\] and not \[ \] because the one genuinely new primitive in their list -- the FILESYSTEM cgroup, a per-process root -- is a design question we have not answered. securefs' per-user ACLs are a different and mostly better answer; a confined root is still the natural thing to hand an untrusted one-off, and it composes with the COW overlay above. Decide that before building.

NOT GAPS from this pair, recorded so they are not re- investigated: Plan9k's MODULE CGROUPS shadow module tables with setmetatable({}, {\_\_index = kernel.modules.x}) per group -- we already do that AND lock the metatable, filter pairs(), and (in the H-01 work) mask kernel-only hook keys so a sandbox cannot reach compat.term.\_gpuForCaps. Ours is strictly stricter. Fuchas' SJF SCHEDULER needs job-length estimates nobody in this ecosystem has; our wall-clock + per-resume instruction budget (process.lua:960) is a harder guarantee than any scheduling policy. MineOS' DOUBLE-BUFFERED GUI is our shadow buffer, and the workload-specific second renderer is already scoped in LOG WALL. MineOS' desktop, app market, IDE, FTP client and 3D library are a different product, as the README already says. Plan9k's procfs/sysfs/devfs is the Cynosure survey's decision unchanged. MineOS hand-maintains EFI/Full.lua AND EFI/Minified.lua; we generate the flashable BIOS through strip.lua --minify with a test on the budget -- ours is better, do not copy theirs.

### "Ask" as a third state

*Idea / far future* · from the round *From the KittenOS Neo survey (2026-08-10)*

"ASK" AS A THIRD STATE. We are binary and install-time: an admin accepts a package's declared caps, all of them, before any are used. They defer hardware access to FIRST USE and prompt with package name, PID and the permission, offering No / Always / Yes — and "Always" writes the grant into settings, which is the bit that makes prompting tolerable rather than nagging.

- BLOCKED ON A DESIGN ANSWER, which is why it's \[\*\]: KittenOS is single-user, single-seat, GUI. We are multi-seat with rc.d services and sandboxed daemons that have NO operator attached — that is why notify.lua exists at all. A naive port hangs a service forever waiting for an answer nobody is there to give.
- If we do it: "ask" is legal ONLY in an interactive session and resolves to DENY everywhere else. Decide that first, in writing, before any code.

## Boot, memory and the kernel

### Line disciplines — direction, not a task, and expensive

*Idea / far future* · from the round *Second pass: the compat number (2026-09-20)*

LINE DISCIPLINES -- direction, not a task, and expensive. Their comment is the clearest statement of it (Cynosure 2, src/disciplines/main.lua): a line discipline is "a middle layer between the raw stream and the character device... the TTY line discipline is what makes ctrl-C, ctrl-\\, and ctrl-Z work. This line discipline can be put over a network socket, a serial connection, or a virtual TTY provided by the kernel - and the application (ideally the user, too) will see no difference in behavior."

THREE OF OUR PROBLEMS ARE ONE PROBLEM IN THAT FRAMING:

- H-04 (open): term.read() takes signals off the machine-wide queue. A per-stream input queue with a discipline in front is where that read should get its characters.
- H-06 (open): two sandboxes share compat.term's cursor. A discipline instance per stream owns its own line state.
- rsh has no pty. A remote shell is a socket; with a discipline over it the remote side behaves like a local terminal and rsh knows nothing about terminals.

This is NOT a proposal to rewrite the terminal layer. It is a note that the next time one of those is patched, the patch should move TOWARD one input-stream abstraction with a discipline, instead of adding a fourth special case to compat.term.

OTHER ROUND-2 NOT-GAPS, recorded so they are not re-investigated: OCOS' SEMVER PACKAGE DEPS -- pkg.lua already takes { name = ..., version = "&gt;=1.0", optional = ... } and has compareVersion (:1072, :1157). OCOS' DOUBLE-BUFFERED COMPOSITOR -- our shadow buffer; their README names MineOS as the source. Cynosure 2's PLUGGABLE BINFMT (src/exec/{lua,cle,shebang}.lua) -- we run .lua and that is the whole population. ULOS 2's LUAPOSIX COMPATIBILITY PUSH -- their target is \*nix programs; ours is OpenOS programs, which is the population that actually exists.

### A driver registry with per-device probing

*Idea / far future* · from the round *What the rest of the field does better (2026-09-20)*

A DRIVER REGISTRY WITH PER-DEVICE PROBING. Fuchas resolves a device to a driver instead of hardcoding one: drivers live at Drivers/&lt;component type&gt;/&lt;name&gt;.lua along a DRV\_PATH search path, each returns a spec with isCompatible(addr), findBestDriver(type, addr) probes candidates, changeDriver pins a specific driver to a specific address, and in SAFE\_MODE only a basicDrivers set (drive, gpu) may load at all. Two printer drivers ship side by side -- openprinter.lua and ccprinter.lua -- which is the whole point.

WE ARE ALREADY HAND-ROLLING THE SPECIAL CASES THIS GENERALISES. The printer checklist in the PRINTER round says "a 1.7-era printer: width/maxWidth absent, printer must say 'older build: no width' and still print" -- that is isCompatible(addr) written by hand inside one module. `rbmk survey` ("does anything bind") is the same shape again. Third instance is coming; the second is where the abstraction gets built.

A NEW DEVICE NEEDS A KERNEL EDIT today: hal.lua is a fixed type -&gt; {address, proxy, tier, label} registry and tos/peripheral/ is three kernel modules. Extras ships mouse and printer as ordinary libraries in a "drivers" category, outside the cap system. A pkg-installed driver the kernel FINDS is strictly better, and etc/component\_caps.cfg + `component reload-caps` is already the authority half of the design.

DO NOT COPY THEIR AUTHORITY RULE: "a process must use drivers unless it is admin" means root bypasses the abstraction. Our sandbox has no such escape and must not grow one. A driver is a BINDING mechanism (which code drives this device); the cap check stays where peripheral/redstone.lua:requireCap puts it.

PARKED 2026-11-01, by this entry's own rule that the second instance is where the abstraction gets built. There is one printer driver, and printer.lua's feature probe already handles the old builds. A kernel that finds package drivers runs package code with kernel authority, which needs a sandbox answer first, and the disk budget is 330 KB over. Back on the list the day a second driver for one device type exists. Yours to reverse.

### Build-time feature config

*Idea / far future* · from the round *From the Cynosure 2 survey (2026-08-10)*

BUILD-TIME FEATURE CONFIG. The best idea in that kernel. A .defconfig + a source preprocessor give it Linux menuconfig semantics: COMPONENT\_\* per device type, FS\_\*, NET\_\*, PART\_\*, EXEC\_\* — features compile OUT of the image. Our boot profiles (minimal/normal/full/diagnostic/safe) gate what LOADS at runtime; the code is still in the image, still on disk, still parsed the moment something requires it. On a RAM-bound box compile-time exclusion strictly dominates runtime skipping.

- We already own the machinery — strip.lua plus the manifest auto-pruning already emit a tailored tree. This is a .config on top of what build-release.sh does, not a new build system.
- Natural first axes: cluster, internet, tape, blockfs, mesh, i18n. All optional, all currently unconditional.
- Keep ONE canonical full build as the tested default. A matrix of configs nobody boots is worse than no configs — pick the variants we actually run.

SUPERSEDED (marked \[\*\] 2026-10-26) by SELF-STRIPPING, NOT BUILD-TIME CONFIG above, the operator's 2026-08-11 decision; kept for the Cynosure argument. Scheduled in THE OS-SURVEY SUGGESTIONS.

### /Proc-style read-only introspection

*Idea / far future* · from the round *From the Cynosure 2 survey (2026-08-10)*

/proc-STYLE READ-ONLY INTROSPECTION. Their /proc is a real filesystem (proc\_config, proc\_events, proc\_binfmt). We expose the same facts as COMMANDS (lsdev, hw, sysinfo, doctor), which suits our idiom and shouldn't change. The one property worth wanting: a sandboxed program can read a file it already has read access to WITHOUT being granted a new capability. Today a sandboxed program that wants its own PID or free memory needs it handed in. Not urgent; remember it if the sandbox ever feels too tight.

NOT a gap, recorded so it isn't re-investigated: their "fastest VT100 in OC" is write batching (accumulate a run, one gpu.set per colour run) plus hardware gpu.copy for scroll and insert-char. No cell diffing, no shadow, no off-screen buffer. Different workload from ours — see the LOG WALL item below — and we already use gpu.copy for scrolling (display.lua \~585).

## Files and storage

### A read-only foreign-volume reader

*Idea / far future* · from the round *What the rest of the field does better (2026-09-20)*

A READ-ONLY FOREIGN-VOLUME READER. Split from the entry above: now TOS can NAME another OS's disk, the next step would be listing and copying files off it (OSDI/MTPT partitions, SimpleFS), which is a real base-admin task. A line, not a round.

## Shell and interface

### What its builders left

*Planned* · from the round *The operator's request of 2026-12-25*

WHAT ITS BUILDERS LEFT. Small, none urgent.

- TSR suspends nothing: a "suspended" program goes on running without a screen, and the Monitor's S is no different. THE OPERATOR'S CALL.
- The Foreman, THE OPERATOR'S CALL: what a person must show (`needs`: code, tape, either, both), whether ADMIN is enough (`tier`), whether somebody who may only watch may let the model shut a reactor down (ROLE in usr/lib/foreman/ask.lua says yes).
- A program's own coroutines are not in the tree: nothing tells the kernel of them. Counting them means wrapping coroutine.create.
- monitor.canAct and proc.kill disagree about a process with no seat.
- A program that ends with os.exit(1) counts as having succeeded, for &amp;&amp; and ||. The manual says so; a shell elsewhere would not.
- Add-ons bring menus and a bottom row for their tabs, but cannot add rows to Actions; their commands have tiles.
- The menus and bottom rows are English only; Actions, the Desktop and the menus' last row are in Russian too.
- `edit` typed at the prompt wants an admin, while View &gt; Edit File and a file's own menu open the editor for anybody (the manual says so). Which of the two is meant: THE OPERATOR'S CALL.
- The first command of a session keeps about 150 KB (the command files load and stay): the largest thing left to win back on a small machine.
- The minimal system is near its 540 KB again and again. `vault` went to a file of its own (shell/panels/vaultcmd.lua); next in line are `keychain` and `trash`, whose modules it does not have either.
- No Manager can be preferred for a job (the Foreman knows which is quickest; clusterd's submit has no field for it).
- Once, with the test suite running beside it, a Master was back at the login screen after `cluster managers`, nothing in the log. Not seen again in later sessions.
- On a 1 MB machine the package manager stays loaded (51 KB) once it was used, also when no package is installed. Whether to give it back there: THE OPERATOR'S CALL.
- The BIOS forgets a parked fault code when `d` is pressed at it. Whether it should keep it: THE OPERATOR'S CALL.
- `net scan` ended with Ctrl+C gives the count so far as if it were done.
- kernel.pkgops did not fit once on a 2 MB Master with two people logged in, clusterd and ai-exec; the message was right, and a power cycle made the room. Splitting install from the rest would ask for less.
- A schedule of the Foreman's that stopped because its account was locked stays off after the unlocking (its README says so). A password change in TOS ends no session, either.
- HELPER ignores a .helper.cfg over 16 KB, learns nothing until a clock that was once in the future gets there, and does not refresh its tab's list when one comes back to it. A password given as an argument to a program of one's own is learned like any other word.
- PaneUI, the kiosk, a user's name at the login and the emergency prompt take only English letters. textcol.typed does the rest elsewhere.
- The helper tab takes no paste (M.paste is the hook for it).
- The Monitor hides programs on other seats, from root too, while `ps -t` lists them. Better: dimmed, for admins and root.
- `pkg install --all` names --yes and does not ask, as `upgrade --all` does now.
- /etc/netfs-exports.cfg can be written only by root and with `protect off`. Meant that way; `netfs export` is the way to change it.
- executor.lua's handOff is dead weight on the minimal system, which has no programs that own the screen. It could go to apps.lua; four tests look for its text in executor.lua.
- A machine that started without a network card uses one from the next reboot on: the services the network brings start only at boot.

### Split tabs — two or more tabs sharing one screen

*Idea / far future* · from the round *Deferred by operator: split tabs (design captured)*

SPLIT TABS — two or more tabs sharing one screen. Operator asked for it and deferred it in the same breath ("probably not as easy as it sounds"), which is right: the blocker is not the splitting, it's that EVERY APP CURRENTLY ASSUMES IT OWNS THE SCREEN. Design sketch so the work starts from a plan rather than a blank file:

1. REGIONS. Add S.regions = { {x,y,w,h, tabs={idx...}, active=n}, ... }; today's behaviour is exactly one region covering the content area. S.activeRegion picks the focused one. Tabs stay a single flat S.tabs list — a region just holds INDICES into it, so nothing about tab identity/lifecycle changes.
2. THE REAL WORK — VIEWPORTS. apps.lua contracts pass (S, tab) and every app draws with S.W/S.H and absolute coordinates. Introduce S.view = {x,y,w,h} set before each app's draw/onMouse, and convert apps to draw relative to it (ui.lua helpers do the offsetting so most app code changes by using S.view.w instead of S.W). This is the bulk of the effort and the reason to do it as its own pass; it is also independently useful (a "preview pane" or a status sidebar becomes possible).
3. INPUT. events.lua routes keys to the FOCUSED region's active tab. New binding to move focus between regions (F6 / Ctrl+arrows), plus split/unsplit verbs (a Window menu entry beats another hotkey to memorize).
4. MOUSE. mouse.lua already reads S.\_tabSpans stored at draw time (the anti-drift contract) — make those PER REGION, and a click inside a region focuses that region first.
5. TICKS. Live apps currently tick only while front; with splits, tick every VISIBLE region's active tab. Watch the cost: two live tabs = two repaints per interval on one CPU (see the multi-seat cooperative-yield lesson).
6. MINIMUM SIZES. 80x25 split vertically is 40 columns — under calc's and Monitor's usable width. Apps need a declared minW/minH in their app spec, and a region too small for its app renders a dim "needs N columns" notice instead of a corrupted layout. T1 (50x16) probably refuses splits outright.
7. PERSISTENCE. Per-user landing already exists; a saved layout would live alongside it. Defer until the rest works.

Verify with: Desktop | Shell side-by-side, then Monitor | Shell (a live tab next to an interactive one), then a too-narrow region showing the notice.

### Translate TOS to other languages by the following priority table

*Idea / far future* · from the round *Far future / ideas*

Translate TOS to other languages by the following priority table:

| Rank | Language                  | Priority                                                |
| ---: | ------------------------- | ------------------------------------------------------- |
|    1 | 🇷🇺 Russian              | **Very high**                                           |
|    2 | 🇨🇳 Simplified Chinese   | **Very high**                                           |
|    3 | 🇩🇪 German               | **Very high**                                           |
|    4 | 🇧🇷 Brazilian Portuguese | **High**                                                |
|    5 | 🇪🇸 Spanish              | **High**                                                |
|    6 | 🇫🇷 French               | **Medium-high**                                         |
|    7 | 🇵🇱 Polish               | **Medium**                                              |
|    8 | 🇯🇵 Japanese             | **Medium**                                              |
|    9 | 🇰🇷 Korean               | **Medium**                                              |
|   10 | 🇺🇦 Ukrainian            | **Lower, but worthwhile if community interest appears** |

## The project

### What the review of the add-ons left (2026-12-26)

*Planned* · from the round *The operator's request of 2026-12-25*

WHAT THE REVIEW OF THE ADD-ONS LEFT (2026-12-26). Every add-on was read and driven by two reviewers; what they found is fixed (the merges 4cdea30d and 516a7d3d, and 25267b11 to f762359a for TOS itself). None of this loses anything:

- write has no Find and no undo. Find first.
- web leaves out the text inside tables and forms, where many pages have their content. A table's rows and a form's text as plain lines.
- printer: OpenPrinter queues 32 pages, so a longer job stops after 32 and says how far it came. It could wait for the queue and go on. The cost it shows for a line in colour 0 counts colour ink; the mod takes black.
- snake and tetris keep no score when a game is quit in the middle, and snake drops a second turn within one step (a fast U-turn). In tetris a piece that locks partly above the board ends the game even when it completes a line. Whether that is meant: THE OPERATOR'S CALL.
- stock could take clicks and the wheel; it no longer recommends the mouse driver, which it did not use.
- `drive defrag` does not say which files it could not move (its answer has them, in `left`).
- logwall with two walls: a line that one of them did not get is not sent to it again if the other did.
- Some test leaves an empty TOS-Extras/dist behind; not known which.

### What the reviews left (2026-12-24)

*Planned* · from the round *The bug hunt (2026-12-22)*

WHAT THE REVIEWS LEFT (2026-12-24). Small, none urgent. DONE 2026-12-24 and -25, with what a look at each turned up beside it:

- The kernel's loop no longer waits 0.1 s between the slices of a program that only paused (57337daa). A wait of less than that, event.pull(0.05), is still rounded up to the loop's idle tick, ON PURPOSE: the shells pull 0.05 themselves, and honouring it would double what an idle machine costs.
- Patterns over long texts: each one that can meet a long file or line is done (the ecf-3 merge; fixture\_work.lua measures it).
- A cluster task can pause(), and has 5 seconds of its own (f58a5c6d). WORSE THAN IT SAID: tasks shared the Manager's 5 seconds, so a job of many short ones failed as "too long without yielding".
- Stored results come eight parts to an asking (ac56a1cd): 39 KB through a relay took 16 s, 8 now. (The runner's own times were 18.9 and 11.2: 3 s of each are its typing, which the shell draws at 18 keys a second. Take that off any `wait` that follows a `type`.) Beside it: inputs that grow when sealed (a map of spaces) were refused.
- The graphical installer asks about a shared library, and the shell says the whole reason of whatever did not go in (4b057c8a).
- A job's `deadline` (76b8fb1c): it is `timeout` now, seconds from the submit, and a retry counts from its own start.
- jbod's listing says which member did not answer; a pool or overlay with one never passes a short listing off as the whole.
- An entry in /etc/cron.dat that is not a table. WORSE THAN IT SAID: the kernel panicked at every boot (E-201). `cron list` names it now.
- `jbod create`, `overlay on`, umount and mount take the name `df` shows. jbod also took the overlay's own disk as a member: an admin could write over the kernel's layer.
- Two Ctrl+C in tetris and the like: no crash message. They also ended the whole login session; one program ends now.
- `mv` of a folder off a disk that would not list said "Moved" and deleted it. PaneUI lost the old file on a full disk, and saved the first 64 KB of a big file over the rest. `backup` was right; "Reboot to finish." is gone, and test\_cowfs shows what is written before the reboot is kept.
- A package's command starts in the shell's folder. One user's folder also reached the next user's program.
- The installer asks again at an answer it does not list, and at a port or level that is no number.
- A proof of identity in kernel context (a1dc10d6): the services go on while the peer thinks (net.whenVerified). Also: a challenge in a machine's first second after boot was ignored.
- webproxy between two booted machines, scp and rsh beside it: driven.
- http://wikipedia.org/ through webproxy, which moves to https: driven 2026-12-25. The move was followed; the page (119 KB) then ended in "not enough memory", with a card of one's own too: the renderer took 1035 KB for it, 257 KB now (722e714b). And eight pieces come for one asking (e12e5940).

STILL OPEN:

- A Manager writes its stored results a part at a time, each waiting for the answer: 0.5 s for 2 KB through a relay. In the background, so it only makes a job end later. Several at once would NOT help: a relay has one queue for both directions (tried for the reads, ac56a1cd). It takes one answer for several parts, which is a new packet.
- Two installed packages that can only be upgraded together (old app needs lib &lt;2, new app lib &gt;=2) are refused without --force. pkg.plan can check such a set already. No add-on needs it.

### GitHub, now that CI has run

*Planned* · from the round *What nobody wrote down (2026-10-26)*

GITHUB, NOW THAT CI HAS RUN. CI, Issue triage and Push on dev have all run green on dev (Actions API, 2026-10-26).

- DONE 2026-11-01, the operator's call: main and dev refuse force pushes and deletion. No pull requests or status checks are required, because publish.ps1 pushes directly and that must keep working. master and optional-utilities are unprotected, as asked.
- triage's match thresholds (list 0.35, label 0.60) were tuned on CHANGELOG and ROADMAP text. Re-check them on the first real reports; there are none yet.
- Dependabot opens its PRs against dev, which publish.ps1 replaces whole, so a bump is taken in the workflow source and the PR closed by hand, as PR #1 was. Nothing automates that, by the never-decline rule.

### Error registry: the rest of the migration

*Planned* · from the round *Planned (near future)*

Error registry: the rest of the migration. The first slice (2026-09-10) gave tos/kernel/errors.lua its codes and tagged the refusals `why` already explained -- protected paths, permissions, the tier gates, rm's guards, the trash, unknown and unloadable commands. Everything else TOS prints in the error colour is still untagged prose: pkg, the network layer, vault, the drive and deploy commands, hardware faults (5xx-7xx are reserved and still empty). Tag them as they are touched, never renumber, and let test\_error\_registry.lua's scan of every shipped file keep each literal tag honest.

2026-10-02, the first 5xx/6xx entries, for `pkg fetch` (touched that day): E-501 ERR\_NET\_NO\_ANSWER (a repo that did not answer whether it signs its index), E-601 ERR\_PKG\_NOT\_FOUND, E-602 ERR\_PKG\_BAD\_NAME, E-603 ERR\_PKG\_DEPENDENCY. A dependency refusal drops the inner lookup's tag so it carries one code, its own. `why` explains all four; Appendix C lists them. Still untagged: the rest of pkg (install/upgrade gates), the network layer proper, vault, the drive and deploy commands, hardware.

Same day, vault and deploy (both touched that day): E-305 ERR\_VAULT\_UNLOCK, tagged at its source in kernel.vault's MAC check so every caller carries it (vault, tape-auth's log/menu, the tape toolbox), and E-306 ERR\_DRIVE\_TOO\_SMALL on deploy's pre-flight refusal. Still untagged: the rest of pkg, the network layer proper, drive format/mount failures, hardware.

2026-10-10, pkg's install copy (touched that day for the floor check): E-604 ERR\_PKG\_FILE\_MISSING and E-605 ERR\_PKG\_FILE\_UNREADABLE. The second is what an install that runs out of memory reading a file now carries. `why` tells it to free memory or add a stick.

2026-10-16, federated slice 2's floor: E-606 ERR\_PKG\_UNTRUSTED\_SOURCE. Same day, the rest of pkg's install and upgrade gates: E-607 unverified (no hashes), E-608 hash mismatch, E-609 a signature that does not verify, E-610 `pkg trust require on`, E-611 the wrong publisher (a pin, or an upgrade's key change), E-612 a protected target, E-613 a conflict (test\_pkg\_refusal\_codes.lua drives each through the real pkg.install). Still untagged: the network layer proper, drive format/mount failures, hardware.

2026-11-06, the network layer's two refusals that this week's mesh work touched: E-502 ERR\_NET\_NO\_SECRET (net.send and the mesh, with nothing sent) and E-503 ERR\_NET\_PAIR\_FAILED (no confirmation). `why` explains both and says pairing crosses the mesh. Still untagged: drive format/mount failures, whose text is blockfs's and would cost a re-sign, and hardware.

2026-11-07, the hardware range's first code, for the device commands touched that day: E-701 ERR\_NO\_DEVICE on `redstone`, `inventory` and `robot` when the device is not attached; `why` explains it, Appendix C lists it. Tagged at the command, not in peripheral/\*.lua, whose strings OpenOS programs see through compat. Still untagged: drive format/mount failures (blockfs's text, a re-sign). This entry is a standing rule -- tag as touched -- so it stays open by design.

### A prefab base designer

*Idea / far future* · from the round *Operator notes from testing the published build (2026-10-30)*

A PREFAB BASE DESIGNER. The design pass is done and the first slices are built: docs/PREFAB.md, and `prefab` 0.2.0 in TOS-Extras/modules/prefab, held off the pack because it is 0.x.

BUILT: the blueprint file, the designer (slices along X, Y and Z with the one behind showing faintly, rectangles, copy and paste, undo, keyboard and mouse), and the planner (build order, floating blocks, materials, loads, moves). test\_prefab.lua (91). SEEN on the runner: a 9x4x7 hut drawn, reported, saved, read by `prefab info` and reopened through `open`. The mouse has only been driven in the fake sandbox.

FOUND reading the OC 1.8.10 jar: a geolyzer leaves air at exactly 0 and only adds noise to real blocks, so "is something there?" has no noise at all. A drone holds 8 slots and 4 KB; a robot holds 64.

DECIDED: robots build and drones come later as couriers. The robot gets a generated program on a floppy rather than a live link through rc-pilot, whose wireless setup is unfinished.

SURVEY BUILT 2026-10-31 (test\_prefab.lua 91 -&gt; 142): reads in 4x4x4 cubes and prices a floor at every height. CORRECTED against the bytecode: scan costs 10 energy a CALL, not a block as the config comment and the first draft of the doc said; and its answer is always 64 long, with raw noise past the box. A cave first came out cheapest, so blocks above the building now count against a level. SEEN on the runner through the real sandbox, proxy and Lua VM, against a stand-in geolyzer (--geolyzer) that follows the bytecode: the report matched the Lua simulation line for line. A real geolyzer has not been tried.

EXPORT BUILT 2026-10-31 (test\_prefab\_export.lua, 62): one Lua file for OpenOS, run for real against a simulated world. Facing-independent, so no compass; refills at the corner, saves its place when it stops, resumes; export names the step that needs a hover upgrade, and the simulator stopped at that same step. Blueprint strings go through %q and comments lose control characters: a bare CR would have ended the comment and made the rest code. SEEN on the runner: exported on real TOS, run on real OpenOS against the stand-in robot (--robot): 42 of 42 in the right cells from the right slots, none twice. A real robot has not been tried. Its place is lost on a power cut, and it cannot dig.

CHEST SUPPLY BUILT 2026-10-31 (test\_prefab\_export.lua 62 -&gt; 90): export --chest; an empty robot reads a chest behind its start, takes what the rest of the build needs by name and damage, and returns leftovers. Export's route counts include the trips. SEEN under real OpenOS with an inventory controller stand-in (--robot-chest): took exactly 40 cobblestone and 2 glass past a stack of dirt, 42 of 42 cells right.

LINKS BUILT 2026-10-31 (test\_prefab\_links.lua, against the real stock, printer and calc code): prefab need, watch, print and csv, all optional. There is no package called supply: the operator's "supply package" was taken to be stock. SEEN on real TOS with all three really installed and a stand-in transposer (--transposer): need read a real chest through the kernel's library, watch then `stock low` flagged both shortfalls, and they were still there after a reboot.

OTHER PAIRS WORTH LINKING, not done: web showing &lt;img&gt; through pic; stock's listing through printer, or to CSV for calc; warhead's reports through printer.

CLEARING BUILT 2026-10-31 (test\_prefab\_export.lua 90 -&gt; 124): export --chest --clear empties the building's space top down, digs through its route, leaves replaceable blocks and liquids, empties itself at the chest, and takes spare pickaxes from it. SEEN under real OpenOS with --robot-rubbish: dug 4 blocks, dropped 4, took 40 and 2, 42 of 42 right. It does not fill gaps under the floor.

PARTS BUILT 2026-10-31 (test\_prefab\_base.lua, 88; test\_prefab.lua, 188): 7x7x5 tiles, a door the middle 3 of an edge, 11 parts, turning, your own blueprint as a part with its doors found by looking, a .base layout that compiles to one blueprint, so every command takes it. `prefab base` opens a tile designer with keys and mouse. SEEN on a booted TOS: 5 parts placed and turned by keys, checked, saved, reopened, 21x5x21, 705 blocks, exported. SEEN under real OpenOS: a hall and a room compiled into one, built with the real export: 273 of 273 cells in the right place, no doubles, 482 moves.

NEXT, in order: drones, floors over floors, then a real world. Blocks with a facing (stairs, doors) are an open question, in the doc, and multi-floor bases wait on it.
