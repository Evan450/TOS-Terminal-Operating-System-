# webproxy — fetch pages for peers with no internet card, and keep them

A machine with an internet card runs `webproxyd` and fetches pages for TRUSTED peers that have none, from its own allowlist. Every page it fetches is kept, so a repeat read costs the far website nothing, and a page stays readable after the card (or the internet) is gone. The design is [../browser-spec-draft.md](../browser-spec-draft.md) §3-§5; this package is its build steps 3 and 4, on the §10 answers the operator approved on 2026-11-07. The reading side is the [`web`](../browser/README.md) browser, 1.1.0 and later.

## Setting one up

1. `pkg install webproxy` on the machine with the card. It ships **disabled**.
2. As an admin, edit `/etc/webproxy.cfg` and list the hosts it may fetch in `allow_hosts`: an exact name, or `*.` and a suffix (`"*.wikipedia.org"` takes `en.wikipedia.org`, not `wikipedia.org` and never `evil-wikipedia.org`). An empty list serves no fetch at all.
3. `service start webproxyd`, and `webproxy status` to see what it reports.
4. On each machine that will borrow it, and on the proxy for each of them: `net trust <address> full`. Both ways: TOS seals traffic between TRUSTED peers, so the exchange works when each trusts the other.
   To let a neighbour read only the pages already kept, `net trust <address>` (without `full`) on its side is enough: the proxy serves its cache to peers it holds at `cache_read_trust` and up, and `known` is the default. Both sides must stay below TRUSTED for that; if the proxy trusts the neighbour, trust it back.
5. On the borrowing machine, as an admin: `web proxy list`, then `web proxy set <address or name>`. From then on `web <url>` uses the proxy whenever that machine has no card of its own.

## The rules, and why

| Rule | Why |
|---|---|
| A fetch is TRUSTED-only and challenge-verified | It spends this machine's card, memory and name with the far host (§2). |
| The URL is parsed and re-rendered before anything else | Userinfo (`http://allowed.com@evil.com/`) is refused, and the page checked against the allowlist is the page fetched (§3.1). |
| Only the proxy's own fetches enter the cache | Otherwise any TRUSTED peer could put a chosen page at a chosen URL for everyone else (§4.3). |
| `max_per_min` fetches per peer (6) | It protects the far website, which never agreed to serve a room full of computers. Not for speed (§3.3). |
| `max_page` (256 KB), checked while the page is read | The proxy pays the memory for a page another machine wanted (§3.2). |
| A cached page says how old it is, and "stale" past `cache_ttl` | Staleness is shown, not hidden (§4.4). |
| Who may read the cache is `cache_read_trust` | `known` by default; `webproxy trust unknown` opens it to anyone in range and asks you to type `public` first (answer 2). |

Every fetch is logged with the peer that asked for it. The wire refusal is always just `denied`; the reason is in this machine's log.

## Things that are not what the spec says, and why

- **Redirects.** §3.1 rule 4 says a redirect off the allowlist is refused. OpenComputers' card follows a same-scheme redirect by itself, to any host, without saying so (it uses Java's HttpURLConnection and never turns that off), so the proxy cannot see it. A redirect that changes scheme (`http` to `https`) comes back as an error. The proxy does not follow it, and tells the reader where the page is; `web` 1.2.1 then asks for that address, which has to pass the allowlist like any other. The allowlist binds the first hop: allow only hosts whose redirects you accept.
- **No `internet.proxy` capability** (answer 3). rc loads a service's library with the service's authority, so a capability would gate nothing here. What the answer was for is kept: the proxy has its own byte cap, its own rate limit and a log of who asked.
- **Reading the cache below TRUSTED.** The proxy answers a peer it holds at KNOWN or UNKNOWN when `cache_read_trust` allows, but it cannot seal that reply, and a machine that holds the proxy TRUSTED with a shared secret drops anything unsealed from it. So a neighbour reads this cache by holding the proxy at KNOWN (`net trust <address>`, without `full`), which `web` 1.2.0 accepts: it reads the pages the proxy already keeps, never asks it to fetch, and marks each one "not sealed", because it crossed the air in the clear. An admin still has to name the proxy (answer 1).
- **"public cache" on the status line.** TOS has no status-bar indicator a service can set. A public cache says so in `webproxy status`, in the `status` reply every client sees (`web proxy list` prints it), and in the log at every start.

## What's here

| Path | What it is |
|---|---|
| `usr/lib/webproxyd.lua` | the daemon: the one gate, the five ops, the rate limit |
| `usr/lib/webproxy/url.lua` | the canonical URL key (answer 4) and the allowlist match |
| `usr/lib/webproxy/cache.lua` | the standalone cache: adopt, look up, read by offset, evict oldest |
| `usr/modules/webproxy/init.lua` | `webproxy status`, `webproxy trust <level>` |
| `etc/webproxy.cfg` | the operator's settings |
| `etc/rc.d/webproxyd.lua` | the service shim |
| `test_webproxy.lua` | the URL rules, the allowlist, the cache and the gate (82) |

The client half is in the base OS, `kernel.internet.viaProxy`: TOS-Dev's `test_internet_proxy.lua` runs it against this daemon over a loopback. It lives in the kernel so that no program can listen in on the pages another user fetched.
