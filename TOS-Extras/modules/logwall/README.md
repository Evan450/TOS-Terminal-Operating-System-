# logwall — one screen that scrolls what your machines are saying

A wall display for the control room. It scrolls this machine's log over the whole screen, and the log lines other machines send it, each marked with who said it. The colour is the level: grey for information, yellow for a warning, red for an error.

## Install

As **root**, with the Optional Utilities disk inserted, on the machine with the screen and on every machine that should speak to it. No disk? [Install it over the network](../../README.md#installing-them). Then:

```
pkg install logwall
service start logwalld
logwall
```

Root because its service runs at boot outside the package sandbox. It installs **disabled**: it puts log lines where anyone at the screen can read them, which is your decision.

`logwall status` says what the service shows, what it sends, and what is stopping it. `^Q` or `Q` closes the wall.

## Other machines' lines

Say the wall is machine W, and machine M should speak to it.

1. The two must trust each other: `net scan`, then `net trust <number> full`, on both. They agree a secret by themselves, and everything M sends W is sealed with it.
2. On M, find W's address with `net peers`, and put it in `/etc/logwall.cfg`. The 8 characters `net peers` prints are enough:

   ```
   forward_to = { "1a2b3c4d" },
   ```

3. On M, `service start logwalld` (or, if it was running, stop it and start it again). M's warnings and message boxes now appear on W.

M sends once every 5 seconds, at most 10 lines at a time, through the mesh, so W can be several hops away. While W is off, M holds the last 40 lines and then says how many were never sent.

## Settings

`/etc/logwall.cfg`, which an admin can edit. Stop and start the service after a change.

| Setting | Default | What it does |
|---|---|---|
| `min` | `"warn"` | This machine's own lines, from this level up: `info`, `warn`, `error`. |
| `notices` | `true` | Also every message box a program here raises, whatever the level. |
| `skip` | `{}` | Log sources to leave out, such as `{ "power" }`. |
| `admin_sources` | `false` | Also the sources only admins may read (`auth`, `users`, `trust` and the like). A wall is read by whoever walks past, so they are neither shown nor sent. |
| `accept` | `"trusted"` | Whose lines this machine shows: any trusted machine's, `"none"`, or a list of addresses. |
| `forward_to` | `{}` | The walls this machine speaks to, at most four. |

A file that cannot be read shows this machine's warnings and nobody else's, and says so in the log.

## A machine that does nothing else

The kiosk does this. Make the account (`useradd kiosk`), and put this in `/etc/kiosk.cfg`:

```
{
  banner = "Control room",
  allowed = { "logwall", "logout" },
  start = "logwall",
}
```

Log in as `kiosk`. The wall opens by itself, and comes back a minute after somebody closes it. A kiosk still has to be logged in once after a restart: TOS has no way to log an account in by itself.

## What a line can and can't do

A screen that shows whatever arrives is a way in, so:

- A line from another machine is shown only if it came sealed with the secret you share with that machine, the machine is trusted at that moment, and `accept` lets it in. Over the mesh the sender's address is only a claim, and the seal is what proves it.
- It is labelled with the name and address **this** machine knows the sender by, never with something the line says.
- It is one line of plain text. Control characters, invisible characters and text-direction marks are taken out, and it is cut at 240 bytes.
- One machine gets 60 lines a minute. The wall says how many it left out.
- What arrives is never logged, so it is never sent on: two walls that feed each other cannot make a loop.

## What's here

| Path | What it is |
|---|---|
| `usr/lib/logwalld.lua` | the feed: what is shown, whose lines are believed, sending |
| `usr/modules/logwall/init.lua` | the program: drawing and keys, in the sandbox, asking the service for lines |
| `usr/modules/logwall/view.lua` | wrapping, and the streaming renderer |
| `etc/logwall.cfg` | the settings |
| `etc/rc.d/logwalld.lua` | the service shim |
| `test_logwall.lua` | all of it, with two real network stacks and the real log and service channel (64) |

The renderer is deliberately not the one the rest of TOS uses. That one remembers the screen and sends only what changed, which suits a screen repainted in place. On a scrolling log every cell changes on every line, so this one moves the picture up with one `gpu.copy` and writes the new row with one `gpu.set`.
