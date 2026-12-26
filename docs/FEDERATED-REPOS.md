# Federated package repos — design (2026-09-27)

**Status:** agreed in a design interview on 2026-09-27. **Slice 1 is built** (2026-09-27) and **slice 2 is built** (2026-10-16), both with off-box tests only and not yet seen in-world; slices 3–4 are design only. Every claim about the code below was checked by driving the real modules off-box, not by reading them — the probes are described where each finding is.

## The idea

Any package can optionally say *"here's my repo"*: where it comes from, where its dependencies can be found, and which sibling packages it vouches for. It is Windows' "bring your own dependencies" crossed with Linux's one package manager — except the only thing that spreads is the list of **repos**, so discovery grows by itself while the package manager stays single and unified.

The motivating problem is conflicts. Once more than one source can offer a package called `libX`, the package manager needs a way to know *which* `libX` a package meant. The answer here is that a package's identity is its name **plus the key that signs it**, and every repo is just a mirror. Nothing in this design is mandatory: a package that says nothing about repos behaves exactly as it does today.

## What exists today

`kernel.pkgremote` fetches OPPM-shaped repos (`programs.cfg` at the root) over an internet card. Its header states four rules; the first is *"HOST ALLOWLIST … There is no default repo, no discovery, and no way for an index to introduce another host."* **This design deliberately revises that rule** (see *Trust*): hosts stop carrying trust, signatures carry all of it, and a repo nobody configured can be a mirror but never an authority. Rules 2–4 (vetted paths, bounds, disposable staging) stand unchanged.

The signing machinery the design leans on is already in the tree: Ed25519 `package.sig` beside `package.lua`, a publisher trust store (`/etc/pkg_trust.cfg`, `pkg trust add`), `pkg trust require on`, and the verdict (`trusted` / `unknown` / `unsigned`, plus a hard-refused `invalid`) recorded on every installed manifest as `_sigState` / `_sigKey`. Version constraints (`>=`, `^1.2`, `~1.2.3`) and the table form of `requires` (`{ name=, version=, optional= }`) exist too.

### Findings (verified 2026-09-27)

These were bugs in `pkg` as it stood, found while scoping the design. Findings 1–4 and 7 are fixed by slice 1; 5 and 6 were fixed on their own on 2026-10-02, ahead of the rest of slice 2.

1. **A dependency on another disk never resolves.** `pkg.installByName`'s doc comment says it "resolves deps across all available sources"; `installWithDeps` is handed a single root and looks nowhere else. Probe: `app` on root `/x/a` requires `lib` on root `/x/b` — `pkg.findInRepos("lib")` finds `/x/b/lib`, and `pkg.installByName("app")` fails `resolve failed: unknown package: lib`.
2. **`pkg upgrade` can change who publishes a package.** Probe: `libx 1.0.0` signed by a trusted key (`_sigState = trusted`) upgraded to a `9.9.9` signed by a stranger — accepted, now `unknown`; then to an unsigned `9.9.10` — accepted, now `unsigned`. No refusal and no prompt. `upgrade` picks its candidate with `findInRepos`, which is first-match by name.
3. **`pkg upgrade` checks the signature only after deleting the old version.** It runs the hash, licence, conflict, validation, service and protected-path gates before `uninstall`, but not the signature gate, which only `install` runs. Probe: a trusted `libx 1.0.0`, upgraded to a `2.0.0` whose manifest was edited after signing — `upgrade FAILED after removing libx: … its signature does not verify` — and `libx` is no longer installed at all.
4. **Version constraints are checked after the files are written, as a warning.** `resolveInstallOrder` skips an installed dependency whatever its version, and the only constraint check is `checkRequires` after install (`"Unmet constraints don't fail the install"`). `upgrade` never checks whether the new version breaks an installed package that depends on it.
5. **`pkg fetch` never fetches dependencies.** `installRemote` fetches one package and installs it; its `requires` are left unmet. **Fixed 2026-10-02, from the configured repos only:** the whole set is staged and resolved before anything installs (`test_pkgremote_deps.lua`).
6. **An OPPM index signed as a whole loses its signature through `pkg fetch`.** `pkgremote.fetch` stages a *re-encoded* one-package `programs.cfg` and never downloads `programs.sig`. Probe: a `programs.cfg` + `programs.sig` pair signed by a trusted key installs as `unsigned`. TOS's own index format is not affected — Optional Utilities ships each package's `package.lua` and `package.sig` as files, and the same probe in that layout records `trusted`. **Fixed 2026-10-02:** fetch stages the index bytes the signature covers together with the `.sig` (`test_pkgremote_signed_index.lua`).
7. **An optional requirement that no source has blocked the install.** `resolveInstallOrder` ignored `optional = true` and failed `resolve failed: unknown package`. Found while writing slice 1's tests; reproduced on the code from before it.

## Decisions

### Identity

- **A package is name + publisher key.** `libX` signed by key A and `libX` signed by key B are different packages, whatever repo either one came from.
- **Layered signatures.** The publisher signs the package (`package.sig`); a repo may also sign its index (`programs.sig`). A package from a signed index *and* a trusted publisher ranks highest; the publisher signature is the one identity rests on.
- **Pins first, namespaces later.** A dependency can pin the publisher it means (below). Namespaced names (`publisher/libX`) are the long-term form, but they break every existing manifest and OPPM's flat names, so they come last.

### Where "here's my repo" lives

All three places, each with its own meaning:

| Field | Meaning |
|---|---|
| `repos` on the manifest | Repos that carry **this** package — its mirrors and its update source. |
| `repos` on a `requires` entry | Where to find **that dependency**. |
| `recommends` entries in table form | Sibling packages this one **vouches for**. Still soft: never installed behind the operator's back. |
| `siblings` in a repo index | Repos this repo vouches for. What an opt-in crawl follows. |

### What counts as a repo

Anything `pkg` can read — an HTTP(S) URL, an in-world server on the modem network, removable media — but they are not equal (see *Trust*). A floppy can never be re-read to check for news; a URL can.

### Trust: two questions, not one scale

The interview's "chain of how trustworthy it is" separates into two independent questions:

- **Is it authentic?** Only a signature answers this. A package signed by a trusted key is fully authentic even off a floppy nobody can re-check.
- **Is it current?** Re-checkable sources and **consensus across repos** answer this. A signature does not stop a hostile mirror serving an *old*, validly signed version (one with a known hole); several independent repos agreeing on the newest version does. Consensus does **not** prove authenticity — one person can run five mirrors.

Signals that raise trust: signed by a trusted key; re-checkable source; consensus across repos. **"An admin added this repo" is not a trust signal on its own.** The consequence is deliberate: the signature now carries everything the host allowlist used to.

### The floor (default; the operator chooses how strict)

| The package is… | Default behaviour |
|---|---|
| Signed by a trusted key | Installs normally. The admin gate still applies; a package that runs outside the sandbox (`pkg.outsideSandbox`: a `service`, a boot self-test check, a library the shell loads) still needs root. |
| Signed by an unknown key | Shown once — fingerprint, where it was seen, how current it looks — and the admin pins the key (trust on first use, like SSH). **Never for a `driver`, or for a package that runs outside the sandbox**: those need an explicit `pkg trust add`. |
| Unsigned | Visible in search. Installable only from a repo an admin added, with `--allow-unverified`, as today. **Never pulled in automatically as a dependency from a discovered repo** — it has no key, so nothing can pin it and identity has nothing to resolve against. |

The operator can tighten this (no trust-on-first-use at all; `pkg trust require on` already exists at the strict end) or loosen it. The knob's exact shape is slice 2.

### Discovery

- **Default: learn on install.** Installing a package records the repos it names as *known* — not trusted. Growth follows what the operator actually uses.
- **Opt-in: bounded crawl.** An explicit command follows index `siblings` a bounded number of hops, with caps on repos and bytes, because these are 192 KB machines with 2 MB disks.
- Sharing known repos between machines over the mesh is later, if at all.

### Conflicts and contradictions

All four kinds are in scope:

1. **Version ranges** — A needs `libX >=2`, B needs `libX <2`.
2. **Repos disagree** — two repos serve `libX 1.4` with different bytes.
3. **Package vs repo claims** — a package says it lives at repo R; R does not carry it, or carries a copy signed by someone else.
4. **Manifest vs installed state** — what an update wants does not match what is installed (orphaned or vanished dependencies).

Every transaction (install, upgrade, rollback) works out its whole plan **before writing a byte**, and reports contradictions in the order the plan meets them. When more than one resolution exists, the winner is decided in this order:

1. one shared copy satisfies everyone;
2. higher trust;
3. newer version;
4. less disk.

A tie after all four means **ask**. When no single shared copy can satisfy everyone, the Windows-style fallback is a **private copy** of the dependency for the package that needs the other version. (Not built; slice 3 says why. Until then such an install is refused, naming both sides.)

### Revocation and rotation

A publisher posts a signed notice to its repos: *key X is retired (or compromised); its successor is Y*. Re-checkable sources spread it — one more reason they rank higher. Two rules keep this from becoming an attack of its own:

- **A revocation is always honoured automatically.** The worst a forged one can do is stop updates, which is loud and recoverable.
- **A successor is never trusted automatically.** A stolen key can sign a "rotation" to the thief's key just as easily as the real owner can. The successor goes through the floor like any unknown key.

## Manifest format

```lua
return {
  name = "mail-client", version = "2.1.0", kind = "command",
  -- Repos that carry this package (slice 2 reads it).
  repos = { "https://example.com/oc/master" },
  requires = {
    "tape-storage >=1.0",                          -- unchanged string form
    { name = "libgui", version = "^3.0",
      -- The publisher meant. 64 hex: the full Ed25519 public key, not the
      -- 16-hex fingerprint -- a pin is read by a machine, and truncating
      -- it only makes it cheaper to collide.
      key = "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
      repos = { "https://gui.example/oc" },        -- slice 2 reads it
    },
  },
  recommends = {
    "calc",                                         -- unchanged string form
    { name = "mail-filters", key = "…", repos = { "…" } },   -- slice 2
  },
  -- files, hashes, capabilities, … unchanged
}
```

A pin only ever **narrows** what is acceptable. It never makes an untrusted key trusted and never relaxes `pkg trust require on`: a pinned dependency still goes through every gate an unpinned one does, and additionally has to be signed by exactly that key.

## Slices

### Slice 1 — identity, cross-source dependencies, contradiction detection

**Built 2026-09-27**, one commit per item: `bf472c2` (cross-source), `f3f958d` (signature before removal), `6a448fe` (upgrades keep their publisher), `dc11da1` (pins and `pkg.plan`), `0cc13ce` (version contradictions), `f87ff17` (finding 7). Tests: `test_pkg_cross_source`, `test_pkg_upgrade_identity`, `test_pkg_pins`, `test_pkg_plan`, `test_pkg_optional_requires` — each fails on the code before its commit.

Local sources only (the built-in repo roots, mounted media, `extraRoots`). No network behaviour changes.

- **Dependencies resolve across every source.** The target's own root is searched first, so a self-contained disk behaves exactly as before; then every other root. The H-20 rule (directory name must equal manifest name) applies to every candidate. Fixes finding 1.
- **`key` pins on `requires`.** Validated as 64 hex. When choosing a candidate for a pinned dependency, candidates signed by another key (or unsigned) are skipped, so an impostor on an earlier disk cannot win by being found first. Selection reads the key the signature file *claims* (cheap, no curve arithmetic); **enforcement** is in `pkg.install`, which refuses unless its own verified verdict carries exactly the pinned key. An already-installed dependency is checked against the key recorded when it was installed.
- **Upgrades keep their publisher.** A package installed signed by key K upgrades only to a candidate verified as signed by K. Unsigned or another key is refused, with `--force` as the override (a real key change is what slice 4's rotation notices are for). An installed *unsigned* package may upgrade to a signed one — gaining a signature is fine. Fixes finding 2.
- **Upgrades verify the signature before removing anything.** The signature gate joins the gates `upgrade` already runs up front. Fixes finding 3.
- **A plan before a byte.** `pkg.plan(repoDir, name, opts)` returns the install order, the copy chosen for each package, the key each pinned one must verify as, and every contradiction it finds, with no side effects: a dependency whose available or installed version fails a constraint; two requirers whose constraints no single version meets; two pins that disagree; an installed dependency whose publisher is not the one pinned; a package going in that an installed one needs at another version or from another publisher. It also validates every manifest it would install. `installWithDeps` refuses a plan with contradictions, naming who needs what, unless forced; a copy that meets a constraint is preferred over one that does not. `upgrade` runs the same checks and refuses only contradictions it would *introduce*. Fixes finding 4.

**Limits, left for later slices.** The first requirement to reach a package decides which copy is chosen; a later one that wants a different copy is reported, not re-resolved (re-choosing is slice 3's resolution). An optional package that is found but cannot itself be installed still fails the install. The shell's `pkg install` has no `--force` yet, so a contradiction refusal can only be overridden through the API; `pkg upgrade --force` works. `pkg install --dry-run` does not yet print the plan's contradictions.

### Slice 2 — remote

**Built 2026-10-16**, in two commits: the hints and the known store, then the floor. Tests: `test_pkg_known_repos`, `test_pkg_discovered`. Finding 6 (staging the raw index with its `programs.sig`) was done before, on 2026-10-02.

- **Hints.** A manifest's `repos` and a table-form requirement's `repos` are validated as URLs: http(s), a plain host, an optional port and a path. No `user@`, query, fragment or dot segment, at most 200 bytes, at most four per list. The rule lives in `pkg` and is handed to `pkgremote` at init, so the known store reads back through the same check.
- **The known-repos store** is `/var/pkg/known-repos.cfg`, apart from `/etc/pkg-repos.cfg`, so no install can add to the allowlist. Installing a package records the repos it names, with the package that named each. The newest 32 are kept, and every entry is re-checked on read. `pkg repo list` shows them separately. `pkg repo forget <n|url|all>` (admin) drops them.
- **Looking further.** `pkgremote.fetch` tries the configured repos first; a configured repo always wins. Only for what none of them has does it try the requirement's hints, then the known store, at most 8 repos per lookup. A repo nobody configured is named from a hash of its URL, for the cache and the staging directory.
- **The floor**, in `pkg.installRemote`, on the staged bytes before anything installs:
  - Trusted key: installs.
  - Unknown key: `opts.confirmKey` shows the admin the fingerprint, repo, requirer and the disk's claimed signer, and a returned name is `pkg trust add`. Never for `service` or `driver`.
  - Unsigned, or invalid: refused, whatever `--allow-*` says.
  - A requirement's `key` pin goes to `pkg.install` as `expectKey`.
  - Refusals carry E-606 `ERR_PKG_UNTRUSTED_SOURCE`.
- **The knob** is `pkg trust discovered tofu|trusted|off`, stored as `discovered` in `/etc/pkg_trust.cfg`. `tofu` is the default. `trusted` takes only keys already trusted and never asks. `off` reads configured repos only. A store that does not read, or a value the code does not know, reads as `off`.

**Limits, left for later slices.**
- `pkg remote` (search) still lists only the configured repos. The floor's "visible in search" for packages from elsewhere is not built.
- An OPPM `programs.cfg` entry has no `repos` field: only native manifests carry hints.
- `recommends` in table form is not accepted yet.
- A package's own `repos` are learned but not used to check it for updates (an open question, below).
- `pkg upgrade` and `pkg outdated` do not look at known repos. (Configured repos since 2026-11-05: slice 3.)

### Slice 3 — resolution

**Built 2026-11-05:** update checks against configured repos. `pkg outdated` lists a newer version a configured repo serves, and `pkg upgrade` fetches it to staging and runs the ordinary upgrade on exactly that copy, so the signature, publisher and contradiction gates all apply. Known repos are not read: an upgrade has no floor. Test: `test_pkg_upgrade_remote`.

**Built 2026-11-06:** the four-step winner order, below, in `pkg.plan`. Tests: `test_pkg_winner_order` (the ranking, ties, the passes), `test_pkg_tie_shell` (`pkg install` asks, `--yes` and `--dry-run` do not, the install says which copy went in). Seen on the headless runner with two tied copies on two disks: `--dry-run` showed the tie, the install asked in a box naming both paths, and "Use other" installed the other disk's file.

**Built 2026-12-24:** upgrading a shared dependency. Test: `test_pkg_shared_upgrade`. Seen on the headless runner with 2 MB: an install that upgraded a library two packages share, and one that failed after the upgrade and put the old version back.

- **When.** The installed copy does not satisfy a package going in, and another copy does. It has to be newer than the installed one, answer every name (its own or through `provides`), constraint and pin that installed packages and the ones going in have for it, carry the same publisher's claimed key, and run on this machine. An installed copy that will do is never touched. Candidates are ranked by the winner order, the target's own disk first. If the new version needs something in turn, that is planned too, upgrades included.
- **Asked.** `plan.upgrades` lists them. `installWithDeps` does not upgrade on the quiet: `opts.upgradeShared` is `true` or a function that asks, and without either the install is refused and says how to agree. `pkg install` asks in a box that names the library, both versions and who else uses it.
- **Done** through `pkg.upgrade`, so every gate it has applies: signature policy, same publisher, no downgrade, every file read and hashed before the old version goes, the operator's settings kept.
- **Undone as a whole.** `pkg.upgrade` alone is only as safe as its own checks; a later step can still fail. So the old version is copied to `/var/pkg/undo/<name>` first (a tree no package may write to), and goes back if anything after that fails. After a power cut the first use of the package manager finds it there and puts back whatever the package has lost, unless it had already moved to the new version. It needs the room for both versions; without it the install is refused, and `pkg upgrade <lib>` on its own needs less.

- **Over the network too** (`test_pkg_fetch_upgrade`). `pkg fetch` stages the newer library from a configured repo, taking the first one whose version will do. What it staged is then checked by the same code as a plan for disks (`examine`) and installed by the same code (`runPlan`). Both used to be missing from a fetch: two packages wanting different versions of a third went in, so did a pin the installed copy did not meet, and a fetch that failed half way kept what it had installed.

**Built 2026-12-24:** freshness across mirrors. Test: `test_pkg_mirrors`.

- **What it compares** is the indexes of the configured repos that have been read this session anyway. Nothing is fetched for it. The indexes themselves are released when the `pkg` command that read them ends, to give the memory back, so what is kept for the next command is only where two repos list different versions of a package (at most 64 of them).
- **Who signed.** An index entry may carry `key`, the signer's 64 hex; `make-repo-index.lua` writes it for the add-on pack (18,184 bytes of index became 20,234). Two entries that name different keys are different packages and make nobody late. One without a key (every OPPM index) could be either, so it can put a repo on the list of late ones and cannot win a fetch.
- **Said** by `pkg outdated` and `pkg fetch`: "repo 'mirror' is behind: it has calc 1.0.0, and 'main' has 1.2.0".
- **A fetch** follows the admin's order, as before, with one exception: a repo that says it has a newer copy by the same signer as the first one's answers instead. The version and the signer are both claims, so the signature is verified in staging, and if it is not that signer's the first repo's copy is fetched after all and the index entry is ignored for the session. Without that, the last repo in the list could win every fetch by saying 99.0.0.
- **An upgrade** knows the signer it needs from the installed copy, so it tries the repos newest first. It used to fetch from the first repo that listed the package: with an old mirror first, `pkg outdated` offered 1.2.0 and `pkg upgrade` answered "already at 1.0.0", every time. A copy that is not what its index says, or damaged, gives way to the next repo.
- **Consensus is not used as trust.** The design counts agreement between repos as a sign that a version is current, and says it proves nothing about who made it. That is what is built. No number of repos agreeing makes an unsigned package acceptable.

**Left out 2026-12-24: private copies.** Looked at with shared upgrades built, and not worth it yet:

- **Nothing needs one.** Of the 27 packages in TOS-Extras, 3 require another package, and none of them names a version or a key. OPPM's dependencies have no versions at all. A requirement of the `>=` kind is answered by upgrading the shared copy, so what is left for a private one is an upper bound (`<2.0`, `^1.2`) or a pin to a second publisher's package of the same name.
- **Two of those three are services.** A service loads its libraries through the kernel's `require`, which knows nothing of packages, so they would be refused anyway.
- **A program has one sandbox, and its libraries are in it.** Each library is loaded once per sandbox, and a library's own `require` is the program's. So with a private `lib` 2.0 for `app`, every other library `app` uses would be given 2.0 too, the ones that need 1.x included. Doing it right takes a `require` per library, or a plan that refuses those cases as well.
- **It would go stale out of sight.** A private copy stays at the version it went in with. `lib` gets the fix for a hole, `pkg list` and `pkg outdated` say it is up to date, and `app` goes on running the old one.

What happens instead is a refusal before anything is written: "app requires 'lib' >=2.0, and the installed lib is 1.0.0 (lib 2.0.0 in /mnt/disk/lib would do, but the installed old needs lib <2.0)".

If it is wanted later: not under `/usr/lib/<pkg>/deps/`, because `require("<pkg>.deps.lib")` reaches that from any other package (tried). A name that has a `+` in it, `/usr/lib/<pkg>+deps/`, can not be required: names are letters, digits, `_`, `.` and `-`, and dots become slashes. The sandbox knows whose code it runs (`opts.pkgName`), so the lookup is one more root in the last branch of its `require`, after the kernel's, TOS's and OpenOS's names have been answered; a private copy can not stand in for any of those. No package may write to another's `+deps`.

Still to decide: update checks against a package's own `repos`.

**Decided 2026-11-06, for the winner order** (built 2026-11-06, the same day):

- **Slice 1's rule stands above it.** The target, and any dependency shipped beside it on the source the operator pointed at, win outright, so a self-contained disk installs what it was built and tested with. Pure "newer wins" would replace a disk's bundled `lib` 1.0.0 with a 2.0.0 found elsewhere that the package never ran against. The four steps decide among the *other* sources.
- **"One shared copy satisfies everyone"** needs every constraint before choosing, so the plan resolves in passes: the first learns the constraints, the next re-chooses with all of them known, and a third runs only if the re-chosen copies brought requirements of their own. When no copy satisfies everyone, the fallback prefers one that satisfies whoever asked, and the plan reports the rest as contradictions.
- **Trust is read from the signer the `.sig` claims**, as pin selection already does: trusted key, then any key, then unsigned. `install` verifies it, so a false claim can lose an install but never win one.
- **A tie** (equal on all four, different bytes) goes to the caller to ask; with nobody to ask, the earliest source keeps it and the plan records the tie. Identical copies are not a tie. "Identical" is the same manifest bytes when the manifest carries hashes (install checks every file against them), and the same files otherwise: two hand-made copies with one `package.lua` and different files were taken for identical on the runner until the files were compared.
- **The shell asks once per question.** The passes re-run the lookup, so an answer is remembered for the same name between the same copies. `pkg install` asks in a box per other copy (the first yes wins); No, Esc, `--yes` and a seat that cannot ask keep the earliest. Ties come back in the plan (`plan.ties`) and the install summary (`summary.ties`).

### Slice 4 — discovery and revocation

The opt-in crawl over index `siblings`; revocation and rotation notices; in-world repos over the modem network; namespaced names.

## Open questions

- **Updates from a repo nobody configured.** A package can name the repos that carry it, and they are remembered as known. `pkg outdated` and `pkg upgrade` do not ask them, so a package fetched from one stays at its version until an admin adds the repo or finds a disk. The floor says who may be *installed* from there; nothing says it for an upgrade. Proposed: only the package's own `repos`, not every known one; only when the installed copy is signed by a key trusted here, and the new one is verified as signed by that same key; only when the operator names the package (`pkg upgrade <name>`), never in passing from `--all` or `pkg outdated`, because it contacts a host no admin chose; and not at all under `pkg trust discovered off`. A key only shown and accepted once (`tofu`) is a trusted one, so those packages are covered.
- **Private copies:** whether they are wanted at all, now that a shared copy is upgraded (slice 3, *Left out*).
- **In-world repos:** the wire protocol, and whether a server on the mesh counts as re-checkable.
- **Crawl budget:** hop, repo and byte caps that a Tier 1 machine can afford.
- **Signature cost:** an upgrade of a signed package now verifies twice (before the old version is removed, and again at install against the bytes install actually read). Ed25519 verification on a T1 machine has never been timed (`ROADMAP.md`, *TIME IT*).
- **CCTOS:** whether the port gets the same model.
