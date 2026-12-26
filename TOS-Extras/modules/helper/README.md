# helper — what you usually do now, at one key

HELPER is the Heuristic Empathetic Learning Program for Efficient Routines. It remembers the commands you run, and offers up to nine of them that fit the moment: the hour, the folder you are in, the screen or place you are at, and what you just did. It learns from what you pick and what you turn down. A menu you write yourself, like `menu` or a tape menu, stays as you wrote it; this one follows you.

## Install

As **root**, with the Optional Utilities disk inserted: `pkg install helper`. No disk? [Install it over the network](../../README.md#installing-them).

It starts off for everybody. Each person switches it on for themselves with `helper on`, and it remembers from the next line on.

## Use

`helper` opens the list as a tab, or prints it at the plain command line:

```
 1  cat gate.lua            after cd ~/src
 2  edit gate.lua           around this time
 3  mail                    first thing
```

In the tab:

| Key | What it does |
|---|---|
| `1` to `9`, or the arrows and Enter | run that line |
| typing | look for something that is not on the list, first in what you ran before, then among all commands and what their help says |
| Tab | take the line to the prompt, to change it first |
| F7 | make a tile of it on the Desktop |
| Del | leave it out: N not now, A never again |
| the quit key | close |

At the prompt:

| Command | What it does |
|---|---|
| `helper` | the list for this moment |
| `helper 2` | run its second line |
| `helper add 2` | make a tile of it on the Desktop |
| `helper no 2` | not now: it goes down for a day or two |
| `helper never 2`, `helper never LINE` | never offer it |
| `helper again` | list what is never offered, with numbers; `helper again 1` offers the first of them again |
| `helper why 2` | what put it there, and how much each thing counted |
| `helper forget 2`, `helper forget LINE` | forget that line |
| `helper forget` | forget everything about you, and switch off |
| `helper score` | how often it would have been right, beside "the most used" and "the last used" |
| `helper on`, `helper off` | remember the lines you run, or stop and keep what is known |

To see the list each time you log in: `profile startup add helper`.

A line that names something in the folder it was typed in is kept with that folder: `edit gate.lua` in `~/src` is offered elsewhere as `cd ~/src && edit gate.lua`, and in `~/src` as you typed it. If you go to another folder before you say `helper 2`, it still goes to `~/src`, and shows the whole line.

Right after a command failed, the first lines are `why` and the manual page of that command.

## What it keeps

`~/.helper.log`, one line for each command: when (real time and the time of the Minecraft day), the machine and screen, the folder, the command. With a navigation upgrade it also notes which 32-block square of the map you are in, so a tablet can tell the workshop from the mine. The file stays under 24 KB; the oldest lines go first. What it learned is in `~/.helper.cfg`. Other ordinary users cannot read either file. An admin and root can.

It does not remember:

- a line that could hold a password (anything with "pass", "secret", "token", "trust", "vault", "keychain", "crypt", "tape-auth", "enroll" or "usermod" in it, or a web address with a name and password), nor one that sets a variable or an alias, whose value can be anything;
- a line that deletes, stops something or logs you out (`rm`, `kill`, `format`, `service stop`, `reboot` and the like), so none of those is ever one key away;
- a command that failed, what you type inside a program, the startup commands of your profile, or anything run with `sudo`.

An alias counts as what it stands for: with `alias zap rm`, no line with `zap` is remembered. It cannot know what a program of your own does with the words after its name, so type a password where the program asks for it.

Both files are yours to copy: on another machine they go on from there.

## How it learns

There is no model from outside and nothing leaves the machine. For each command it reads ten numbers from the log: is this the hour it is used, the time of the Minecraft day, does it follow what was just done, does it belong to this folder, this place, the start of a session, was it used lately, how often, was it picked before, was it turned down. Old uses count less, half as much after 30 days. The order on the list is a weighted sum of the ten, and the weights are what is learned: each pick moves them so that what you wanted would have stood higher (pairwise logistic regression, the RankNet loss), and each line typed by hand moves them a little so that it would have been likelier (logistic regression over the whole list). The reason shown beside a line is the number that set it apart from the others on the list.

It is the TOS sibling of the Windows HELPER in this author's collection. On made-up people with a strict routine it has the right line first in 74% of 1,466 guesses, where "the most used" has 23% and "the last used" 1%. The first days are guesswork, and so is somebody without any routine: on ten made-up months of that the line was among its first three 30% of the time, where "the most used" had 33%. Your own numbers are in `helper score`.

## Files

| Installed at | What it is |
|---|---|
| `/usr/lib/helper.lua` | remembers the lines run; loaded only for people who have it on |
| `/usr/lib/helper/model.lua` | the ranking and the learning |
| `/usr/lib/helper/book.lua` | makes the list for the moment, keeps the settings |
| `/usr/lib/helper/command.lua` | the `helper` command |
| `/usr/lib/helperapp.lua` | the tab |

## Tests

From the `TOS-Extras` root: `lua modules/helper/test_helper_model.lua` (the learning, on made-up people). From the TOS root: `lua usr/lib/tests/test_helper_session.lua` (a real shell: switching it on, what is and is not remembered, asking, picking, refusing, forgetting, a damaged file, the tab).
