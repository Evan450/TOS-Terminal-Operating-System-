# foreman — who does what at the cluster Master, and a log of it

The Foreman is a service on the cluster Master, beside `clusterd`. People sign on with it for a shift, with an access code, their identity tape, or both. They start work orders, which are jobs you have written beforehand, and what they do is written in a log that shows when somebody has altered it. From the orders that have run it learns how long the next one will take. It was made for the Citrine Computing Center's Master and works on any.

## Setting it up

1. On the Master, as root: `pkg install foreman` (it needs `cluster-master`), then `service enable foreman` and `service start foreman`.
2. Put people on the roster, still as root: `foreman enroll bob role=work`. It asks for an access code, twice, without showing it. With their card in a tape drive, `foreman enroll bob card` binds that card to them.
3. Bob logs in to TOS and types `foreman sign-on`.

Cards are the ones [tape-authenticator](../../modules/tape-authenticator/README.md) makes with `tape-auth init <label>`. Make them on this Master: a card is good only on the machine that made it.

## Using it

| Command | What it does |
|---|---|
| `foreman` | who is signed on at this seat |
| `foreman sign-on [NAME]` | begin a shift; the name is only needed when it is not your account's |
| `foreman sign-off` | end it |
| `foreman report [12h]` | what happened since your last shift, what is wrong now, and what to do about it. It comes by itself when you sign on |
| `foreman orders` | the work orders there are, and their parameters |
| `foreman start ORDER [name=value ...]` | start one |
| `foreman jobs [ID]` | the Foreman's jobs, or one with what its tasks answered |
| `foreman stop ID` | stop one |
| `foreman schedule ORDER every 30m [name=value ...]` | run it again and again; `every 2 hours` works too, and `at 06:00` is the game's time |
| `foreman schedules`, `foreman unschedule ID` | what is scheduled; take one off |
| `foreman model` | what it has learned from the runs so far, and how well |
| `foreman train` | learn again, on the Managers; needs the role `manage`. `foreman train here` does it on the Master alone. Ctrl+C twice stops it, and what it knew before stays |
| `foreman ask TEXT` | talk to the cluster's language model, if you have one ([below](#the-language-model)) |
| `foreman confirm WORD`, `foreman deny WORD` | allow or refuse what it proposed to you |
| `foreman code` | change your own access code. It asks for the one you have, or, if you only use a card, for that in the drive |
| `foreman log [N, NAME or 2h]` | the last lines, or one person's (`root` works too), or the last two hours' |
| `foreman log check` | go through the whole log and say where it was altered |
| `foreman people` | the roster |
| `foreman enroll NAME [role=...] [needs=...] [card]` | root: add somebody, or change them. Enter at the code keeps the one they have. A new code, or another card in place of theirs, ends a shift they have open |
| `foreman enroll NAME card=off` | root: their card is lost. It lets nobody in from then on, and a shift they have open ends |
| `foreman remove NAME` | root: take somebody off; their shift ends at once |
| `foreman orders add FILE [NAME]`, `foreman orders remove NAME` | root: put a work order in place, or take it away |

A code is always asked for, never taken from the command line, where it would stay in the history.

**A shift ends** at `foreman sign-off`, after 15 minutes without a `foreman` command, when that TOS login ends, and when the machine or the service restarts. It belongs to the login that began it, so somebody at another seat does not have it, even under the same account.

**Roles.** `watch` looks. `work` also starts orders, stops its own jobs and sets schedules. `manage` also stops anybody's, and sees the roster and everybody's log lines. A role only ever takes away: the TOS account needs ADMIN (or ROOT, with `tier = 3` in the settings) whatever the role, and only root changes the roster. Root needs no shift for the roster and the log, and is written down as root.

**Settings** are in `/etc/foreman.cfg`, which only root may write: what a person must show (`needs`: `code`, `tape`, `either` or `both`), the tier, how long an unused shift lasts, how big the log gets, and how many of its ended jobs keep their results on the Master (`results`, 20). Copy a result you want for longer: `foreman jobs ID` shows it. `foreman enroll NAME needs=both` asks one person for more than the machine's setting; it can never ask for less.

## Work orders

An order is a file: a table of data, and in `task` the code its tasks run. One ships, `count-primes`:

```lua
return {
  description = "Count the primes up to n",
  params = {
    n     = { type = "int", min = 100, max = 20000000, default = 200000 },
    parts = { type = "int", min = 1, max = 40, default = 4 },
  },
  parts = "parts",     -- how many tasks: a number, or the name of an int parameter
  size  = "n",         -- the parameter that says how big the work is, if one does
  task  = [[
    local n, part, parts = _input.n, _input.part, _input.parts
    ...
    return count
  ]],
}
```

- **Parameters** are `int` or `number` (with `min` and `max`), `bool`, `choice` (with `choices`) or `text` (up to 200 characters, `max` for less). One without a `default` has to be given. Anything outside its bounds is refused.
- **The task** gets them in `_input`, with `part` (1, 2, ...) and `parts`. It runs on a Manager or an OpenOS worker, as [the cluster's README](../README.md#a-job-file) describes: call `pause()` in long loops. What a person types only ever arrives as a value, never as part of the code.
- **Optional:** `role = "manage"` keeps an order from people with the role `work`; `worker = true` lets an OpenOS worker take its tasks when one is up; `timeout` (seconds a try may take), `priority` (0 to 9) and `retry` (`safe`, `once`, `none`) are the job's.

Write it in a file and, as root, `foreman orders add mine.lua`. The file is read as data on the Master, so nothing in it runs there; its task is code on your Managers, so add only what you would run with `cluster submit`. An order of your own takes the place of a shipped one with the same name. Yours are kept in `/var/foreman/orders`.

A person who has signed on needs only ADMIN to start an order, though `cluster submit` needs ROOT: an order is something root put there, with its bounds. `tier = 3` in the settings asks for ROOT all the same.

**A schedule** runs under the name of the person who set it, and stops for good when they are taken off the roster, lose the role the order needs, or their TOS account may no longer use the Foreman. It does not start again while its last job is still running.

## The shift report

Signing on prints it, and `foreman report` prints it again: the jobs that ended, failed (and why) or still run, schedules that could not start their order, Managers and Storage Nodes that went away or came back, refused sign-ons, changes to the roster, what the model did, and what looks wrong at this moment. Each person gets what has happened since the end of their own last shift.

```
Since your last shift, 12-25 06:00 (33 min ago):
Jobs: 3 done, 2 failed, 1 stopped.
  failed: 4 oops, 21 s, manager 1; 1 of 1 tasks
    failed: task:1: no coal
Manager 2 went away 4 times and is still gone.
6 refused sign-ons, at screen 9.
Suggestions:
1. Look at the order oops. It failed 2 of 2 times,
   last with: task:1: no coal.
```

The suggestions are plain rules, each with its reason, and none of them is carried out by itself.

## What it learns

Every assignment of an order that ends is one line of history: which order, on which Manager, how many tasks, how big, how much that Manager had in hand, the hour, how long it took and whether it went well. The last 400 are kept (`history` in the settings).

**From an order's third run on** the Foreman answers with the median of its past runs, those of about the same size when there are three. That is the simple rule.

**`foreman train`**, once there are 40 runs, fits two regressions by hand-written code: one for the time (ridge, on its logarithm) and one for failing (logistic). They see the order, the size, the number of tasks, the Manager, its work in hand, the hour, and how the order's last three runs went. Each step of the fitting is a job on your cluster: the runs are cut into parts, each part's sums are made by one task on a Manager or an OpenOS worker, and the Master adds them up. A part that does not come back is done on the Master, and with no Manager all of it is; the result is the same to the last digit.

Every fourth run is kept back and never trained on. What was learned is used only if, on those, it is at least a twentieth better than the rule, by more than chance would do, and no worse than what was learned before. Otherwise the median stays, and `foreman model` says so with both numbers:

```
How long: what was learned is used. On 73 runs it
  never saw it was off by 11 %; the median of an
  order's past runs by 52 %.
```

It is used to say how long a job should take when you start one, to warn when such a run often fails, and to call a job slow in the log and in `foreman jobs`. A job is slow when it has run a quarter longer than any of the runs kept back turned out against what was expected, and the line says how many those were. The cluster's scheduler places the work as before; which Manager is quickest is there for you to read. When you change an order's task, its history begins again.

What to expect of it, measured on made-up histories with a known answer: with 300 runs whose time depends on size, Manager and work in hand it was off by 11 %, about what the noise in them allows, and the median by 52 %. On 800 histories of pure chance it claimed to have learned something in 9. With fewer than about 100 runs, learning why work fails mostly finds nothing.

## The language model

`foreman ask` works when [ai-exec](../ai-exec/README.md) is installed and running on this Master: it is the only way to the model, through an uplink box and a proxy to a model on your own PC or elsewhere. Without it the rest of the Foreman works and `foreman ask` says what is missing. Everything ai-exec does for `ai` holds here too: a fixed list of verbs, limits on how often, and a yes from a person for what cannot be taken back.

What the Foreman adds is who asks. Your role decides what the model may have done for you:

| Role | The model may |
|---|---|
| `watch` | look at the cluster, and propose a reactor shutdown |
| `work` | also propose a job from a template |
| `manage` | also drain a Manager, cancel, retry and forget, and set a reactor's level |

What it proposes to you is yours to allow, with `foreman confirm`, for a minute: nobody else can, `ai confirm` as root included, except for a shutdown. If your shift ends while the model is thinking, nothing it proposes is done.

Your name stands beside the TOS account in ai-exec's record and in the Foreman's log. The log has the start of what you asked, and what the model did as a line of its own (`model, for bob`). The model itself is not told who asks. What it says is text on your screen and nothing more: it cannot sign anybody on, see a code, read or write the log, or start a work order.

## What signing on proves, and what it does not

It proves that whoever sat at that seat knew the code, or had the tape. **It does not prove who they were.** A code can be told or watched over a shoulder. A tape can be lent, and it can be copied, since anybody with a tape drive and a minute can read all of it. That is why the log says how each person was recognised, and why it should be read as "presumably Bob". `needs = "both"` makes it harder to be somebody else, not impossible.

A refused try reads the same whatever was wrong: no such name, wrong code, wrong card. After two wrong ones the next has to wait, 5 seconds and then twice as long each time, up to five minutes. The wait counts for the name and for the seat, and a restart does not clear the name's. So somebody can make Bob's *code* wait by guessing at it. Bob's card still gets him in.

## The log

Every sign-on and sign-off, every action and every refusal is one line: when (real time where TOS has it, and game time), who presumably, their TOS account, how they were recognised, the seat, what, and how it ended. It is in `/var/foreman/log`, at most about 128 KB (`log_kb`), and the oldest goes first. Only root's session can read or change those files, so nobody else and no program they run can, and root only after `protect off`; people read the log through the Foreman. Codes are never written, nor a name nobody has, because people type their code there by mistake.

Each line is signed together with the one before it (HMAC-SHA256, with a key the kernel made and keeps in `/var/pkg/secrets/foreman`). `foreman log check` says which entry was changed, which are missing, and whether the end was cut off. It cannot show two things: a log put back whole to an older copy of itself while the machine was off, and the work of somebody who had root or the disk in their hands and used the key. If that worries you, note the last entry's number now and then.

When the disk is full, nothing that would have to be written down is done.

## What it costs

The Foreman takes about 120 KB of the Master's memory while it runs, and each job whose results are kept about 3 KB. A Master with 2 MB runs `clusterd`, the Foreman and one person at the command line; give it more for a second seat. The parts for orders, reports and learning are loaded when they are used and let go afterwards. When memory is short, set `results` lower.

Learning is small work. On two emulated machines 46 runs took 0.2 s with `foreman train here` and 2.3 s on a Manager; 400 runs, the most that are kept unless you change it, took 0.3 s and 70 s. Sending the parts out and back takes far longer than adding them up, so use the Managers to keep the Master free, not for speed. What comes out is the same.

## Tests

From the `TOS-Extras` root: `lua cluster/foreman/test_foreman_log.lua` (the log, and every way of altering it), `lua cluster/foreman/test_foreman_people.lua` (signing on, through the real program, ipc and tape-authenticator), `lua cluster/foreman/test_foreman_orders.lua` (orders, jobs and schedules over the cluster's real api, state, jobs and scheduler), `lua cluster/foreman/test_foreman_learning.lua` (what it learns, and does not, from histories with a known truth), `lua cluster/foreman/test_foreman_report.lua` (the shift report) and `lua cluster/foreman/test_foreman_ask.lua` (the model, through the real ai-exec, for people of each role). `lua usr/lib/tests/test_foreman_lan.lua`, from TOS-Dev, runs orders and the training on a real clusterd, cluster-manager and OpenOS worker.
