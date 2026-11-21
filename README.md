# TOS — Terminal Operating System

**A multi-user operating system for the OpenComputers Minecraft mod.** Logins, per-user permissions, a capability sandbox, signed packages and an encrypted mesh network.

**You need:**

- **OpenComputers 1.7.5 or newer on Minecraft 1.12.2.** TOS is developed against 1.8.10, the current release.
- **A CPU set to the Lua 5.3 or 5.4 architecture.**
- **1 MB of memory**, or 1.25 MB with a network card. The full interface needs 1.5 MB.
- **A hard drive with about 1.9 MB free.**

The details are under [Requirements](#requirements).

Current release: **v1.5.0 "Aletheia"** — see [`CHANGELOG.md`](CHANGELOG.md) for what changed.

<!-- Screenshots: real captures from Ocelot Desktop. docs/screenshots/SHOTS.md
     has the shot list, how they were taken, and the one still missing (rbmk.png,
     which needs an HBM reactor). The URLs are absolute so the same README
     renders on every branch. -->
<p align="center">
  <img src="https://raw.githubusercontent.com/Evan450/TOS-Terminal-Operating-System-/dev/docs/screenshots/desktop.png" alt="The Desktop: a tile home screen" width="49%">
  <img src="https://raw.githubusercontent.com/Evan450/TOS-Terminal-Operating-System-/dev/docs/screenshots/files.png"   alt="The file browser with a delete dialog open" width="49%">
</p>
<p align="center">
  <img src="https://raw.githubusercontent.com/Evan450/TOS-Terminal-Operating-System-/dev/docs/screenshots/boot.gif"    alt="Boot to login to Desktop to a theme switch" width="80%">
</p>

**Contents:** [Install it](#install-it) · [Your first ten minutes](#your-first-ten-minutes) · [What's in it](#whats-in-it) · [Why not just use OpenOS?](#why-not-just-use-openos) · [Requirements](#requirements) · [Add-ons](#add-ons) · [Known limitations](#known-limitations) · [Where to go next](#where-to-go-next) · [License](#license)

## Install it

On an OpenOS machine with an Internet Card, type one line:

```
wget -f https://raw.githubusercontent.com/Evan450/TOS-Terminal-Operating-System-/main/bootstrap.lua /bootstrap.lua && /bootstrap.lua
```

> [!IMPORTANT]
> Keep the leading slash in `/bootstrap.lua`. `wget` saves the file at the root of the drive, and the root is not on OpenOS's search path, so plain `bootstrap.lua` answers "command not found".

The installer asks which drive TOS goes on when the machine has more than one (`/bootstrap.lua --help` explains it in the game), then a few questions — what kind of machine this is, how strict logins should be, whether to encrypt network traffic — and then offers to write the TOS BIOS: type `flash` to accept. No Internet Card, or want to know what each question does? [MANUAL §1.2](MANUAL.md#12-installing-tos) covers installing from a disk and every question.

## Your first ten minutes

1. **Set root's password.** The first boot asks for it before anything else.
2. **Take the tour**, or press Ctrl+Q to skip it. `tutorial` brings it back.
3. **Look around.** The Home tab shows your files, or tiles of everything this machine can do; F2 flips between the two. The prompt sits at the bottom of both.
4. **Ask for help.** `help` lists every command you can use, `help <name>` explains one, and `why` explains the last thing that refused you.
5. **Make an everyday account.** `useradd alice` asks for her password twice; the account starts as a USER, and `usermod alice admin` raises it. `logout`, then log in as her: root is for administration, not for living in.
6. **Pick a look.** `theme list` opens the list in a viewer (Ctrl+Q closes it), then `theme set midnight`.
7. **Install an add-on.** As an admin, see [Add-ons](#add-ons).

## What's in it

- **Accounts and permissions** — real logins, four tiers (guest, user, admin, root), per-user home directories and access lists, `sudo`, session timeouts, lockout with backoff.
- **A capability sandbox** — programs receive only what they declare and are granted: no ambient `_G`, no raw `component`, no back door into the kernel.
- **Signed packages** — `pkg` installs from a floppy, a folder or over the network, checking an Ed25519 signature and a hash for every file on arrival.
- **A zero-trust mesh** — peers are unknown until paired; trusted traffic is encrypted and authenticated, with replay protection.
- **A tile Desktop and a file browser**, nine colour themes, and a full reference manual — [`MANUAL.md`](MANUAL.md), *The Book of TOS*.
- **OpenOS compatibility** — 15 of OpenOS's libraries, so OPPM packages install and much of what already exists runs. 30 of the 31 Lua files on OpenComputers' 11 loot disks find every library they ask for (`python build/compat_scan.py` counts them). That says a program loads, not that it works: its capabilities, paths and terminal handling can still differ.

## Why not just use OpenOS?

OpenOS gives you a shell. TOS gives you accounts and logins, per-user file permissions, a capability-based sandbox that user programs cannot escape, package signing, and an authenticated encrypted mesh between machines.

It is **keyboard-first and built to run infrastructure**: a base that has to keep working. It runs on a Tier 1 monochrome screen, gives every GPU and screen pair its own independent session, survives power loss without corrupting its own files, and ships a cluster scheduler and an RBMK reactor supervisor for bases that need one. If you want a graphical desktop on a maxed-out machine, MineOS is the better answer, and this is not trying to be it.

## Requirements

| | Memory | What you get |
|---|---|---|
| Minimum | 1 MB (one Tier 3.5 stick) | The command line, which loads each command as you use it. TOS starts there by itself on a machine this size. Very little stays free, often under 50 KB and some boots almost nothing: too little to count on the package manager, which needs 1.25 MB (add a Tier 1.5 stick) and says so. |
| Recommended | 1.5 MB (two Tier 3 sticks) | The full panels interface, with about 450 KB free after you log in. |
| Comfortable | 2 MB (two Tier 3.5 sticks) | Room for add-ons, themes and the OpenOS compatibility layer: about 950 KB free after you log in. |

**A network card needs another 256 KB.** A network card or linked card brings up the network stack and its services: about 170 KB that a machine without one never loads. With one, 1 MB starts the command line but none of its commands load, so the minimum is 1.25 MB, which also runs the package manager. The panels still run at 1.5 MB, with about 280 KB free.

Below 1 MB TOS does not reach a usable shell. At 768 KB the command line starts, but its commands do not load; at 384 KB or less the kernel itself does not fit. (Measured on a fresh install with a T1 CPU, logged in, after one command; free memory moves by tens of KB from one boot to the next, so each figure is about the lowest seen. `python tos.py floorcheck` re-measures every figure in this section.)

- **Drive**: about 1.9 MB free. A Tier 2 drive (2 MB) holds TOS on its own, with about 150 KB left after first boot: enough to run, not to grow, so add-ons and `srm baseline --full` (about 220 KB) want a Tier 3 drive (4 MB). Installing from OpenOS onto the same drive needs a Tier 3 drive (4 MB), since OpenOS is still there while TOS copies. TOS does not fit on a floppy.
- **CPU**: any tier, on the Lua 5.3 or 5.4 architecture. A new CPU is 5.3; to switch one, hold it and sneak + right-click until it names the architecture you want. Lua 5.4 is offered only on OpenComputers 1.8.0 or later, and only where the server has turned it on (`enableLua54` is off by default), so 5.3 is the one to expect. On a 5.2 CPU the installer, the BIOS and TOS all stop and say so.
- **GPU**: any tier, detected automatically. Tier 1 is monochrome, so themes are off there; Tier 2 snaps themes to its 16 colours; Tier 3 shows them exactly.
- **Several screens**: each GPU and screen pair is its own seat, with its own login. One computer has one CPU, so it works best when people take turns — see [MANUAL Chapter 1](MANUAL.md#1-what-tos-is).

## Add-ons

Games, a spreadsheet, mail, a printer driver, tape tools, a filesystem for raw drives, the cluster control plane and more ship separately from the OS as the **Optional Utilities**. With an Internet Card, as an admin:

```
pkg repo add utils https://raw.githubusercontent.com/Evan450/TOS-Terminal-Operating-System-/optional-utilities
pkg search
pkg fetch calc
```

Or insert an Optional Utilities disk and run `pkg install` to pick from a menu. Every package is signed and its files hash-checked; [the add-on catalogue](https://github.com/Evan450/TOS-Terminal-Operating-System-/blob/dev/TOS-Extras/README.md) lists them all.

## Known limitations

- **OpenOS programs run on a best-effort basis.** A program that reaches for raw components or the global environment runs into the sandbox. Programs that use OpenOS's documented libraries generally work, but OpenOS's own `bin/` does not: it needs `tty` and `loadfile`, which TOS does not provide, and TOS has its own commands in their place.
- **One theme for every seat.** The last person to log in, or to change the theme, sets the colours everyone sees.
- **The remote shell is off by default.** `rshd` is registered but not started; `service start 20-rshd` turns it on for this boot and every one after, and even then only TRUSTED peers can use it. `service disable 20-rshd` turns it off again for good; `service stop` lasts only until the next boot.
- **An unverified package needs a deliberate yes.** `pkg install` refuses a package that does not list a SHA-256 for every file, unless you add `--allow-unverified`. A *service* package's setup runs with the authority it declares, so installing one trusts its author with the machine.
- **Seats are bound at boot.** Swapping or renaming screens while TOS runs can leave a seat without input until the next reboot.
- **TOS cannot stop a runaway program.** OpenComputers keeps the hook that preemption would need, so a program that never yields runs until OpenComputers restarts the computer.
- **The boot files are not signed.** The BIOS checks that `/init.lua` parses, not what it contains, so anyone who can write the boot files (an admin) can run code before login.
- **Without a data card, network encryption is weak.** TOS falls back to XOR with a hashed key. Every packet is still authenticated and protected against replay, but its contents are poorly hidden. A machine with a data card refuses XOR packets.

[MANUAL Chapter 15](MANUAL.md#15-the-security-model-in-one-place) has the whole security model, including these.

## Where to go next

| | |
|---|---|
| [`MANUAL.md`](MANUAL.md) | *The Book of TOS*: installing, every command, the security model, configuration, recovery |
| [`docs/API.md`](https://github.com/Evan450/TOS-Terminal-Operating-System-/blob/dev/docs/API.md) | The kernel's functions, for writing add-ons |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Working on TOS: setup, tests, house rules. Work on `dev`, never `main` |
| [`ROADMAP.md`](ROADMAP.md) | What is still open, including what was deliberately not done |
| [`CHANGELOG.md`](CHANGELOG.md) | What each release changed |
| [`SECURITY.md`](SECURITY.md) | Reporting a security problem |

## License

TOS is licensed under the **GNU General Public License, version 3 or (at your option) any later version** (GPL-3.0-or-later) — see [`LICENSE.txt`](LICENSE.txt) for the full text.

Copyright © 2026 Discover! Interactive. This program is free software: you may redistribute it and/or modify it under the terms of the GPLv3. It comes with ABSOLUTELY NO WARRANTY (see sections 15–16 of the license).

The name "Strata Systems LLC" that TOS shows on its splash screen, `about` and installer is in-world branding for a fictional vendor, like the vendor in a game. It is not a company, it holds no copyright, and it is not the licensor.
