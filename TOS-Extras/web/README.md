# web — text-mode browser and the TOS-to-TOS fetch proxy

`browser-spec-draft.md` is the design for a text-mode web browser
package plus the fetch proxy that lets a TOS box *without* an internet
card borrow one that has it, and the page cache that turns a network of
TOS machines into a small shared archive.

**Steps 1-4 of the spec's build order are built.**

- [`browser/`](browser/README.md), the `web` package: the pure
  HTML-to-text renderer and the browser. With no card of its own it uses
  the proxy an admin named with `web proxy set` (1.1.0; since 1.2.0 a KNOWN
  one too, for the pages it already keeps).
- [`proxy/`](proxy/README.md), the `webproxy` package: `webproxyd`, which
  fetches from its own allowlist for TRUSTED peers and keeps what it
  fetched, and the `webproxy` command. Built 2026-11-07 on the §10
  answers the operator approved; its README says where two of them had to
  be built differently and why.

The exchange between a browser and a proxy runs in the base OS
(`kernel.internet.viaProxy`), not in either package, so that no program
on a machine can listen in on the pages another user fetched.

**Step 5 is design only:** a cluster back end for the cache (a `web/`
namespace in `cluster.store`). The standalone cache is behind one
interface so it can be swapped in.

The browser is its own package, never part of the base image — see the
deferred "text-mode WEB BROWSER" idea of 2026-08-04 in `ROADMAP.md`.
