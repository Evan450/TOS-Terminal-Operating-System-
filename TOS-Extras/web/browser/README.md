# web — a text-mode browser

Reads a page with this machine's internet card, or a TRUSTED peer's through its `webproxyd`: no JavaScript, no CSS, no images, no tables-as-layout, no forms. Headings, paragraphs, lists, links and `<pre>` blocks cover most documentation and nearly all plain articles, which is what anyone is realistically reading from inside Minecraft. HTML → readable text is the actual feature; the fetch is the easy 10%.

This is steps 1-2 of [`../browser-spec-draft.md`](../browser-spec-draft.md)'s build order: the pure renderer and the browser. The proxy and its cache (steps 3-4) are the [`webproxy`](../proxy/README.md) package; 1.1.0 of this one reads through it.

## Install

As admin, with the Optional Utilities disk inserted: `pkg install web`. No disk? [Install it over the network](../../README.md#installing-them). Needs an internet card on this machine, or a proxy.

## Borrowing a peer's card

On a machine with no card, an admin chooses a proxy, once:

```
web proxy list            TRUSTED peers that answer as a proxy
web proxy set <peer>      use one (its address, the start of it, or its name)
web proxy clear           stop
```

Only a peer this machine TRUSTS can be chosen, and none is ever taken just because it answered (the spec's answer 1). A page from the proxy says so on the status line, `[via 1a2b3c4d]`, and one from its cache says how old it is, `cached 3d ago`, in red with `(stale)` once it is past the proxy's TTL. Setting a proxy up is [`../proxy/README.md`](../proxy/README.md).

## Use

```
web example.com
web http://example.com/some/page.html
```

A bare host gets `http://` assumed. Inside:

| Key | Does |
|---|---|
| Up / Down | scroll one line; the mouse wheel does three |
| PgUp / PgDn | scroll one screen |
| Home / End | jump to the top / bottom |
| Left / Right | scroll sideways — for a `<pre>` block wider than the screen, which never wraps |
| a digit, then Enter | follow the numbered link `[N]` |
| `o` | open a new URL: type it, or paste it |
| `b` | back to the previous page, where you were on it |
| F10 or Ctrl+Q | quit |

Every link in the text gets a bracketed ordinal (`[12]`) inline and is listed again at the bottom under "References:" with its full URL, so you always know where a number actually goes before you follow it. A link relative to its page is worked out the way a browser does it, `<base>` included. A site that answers "that page has moved" from `http` to `https`, as most do, is followed, up to five times, and the page then stands under its new address, which its links start from. A move that stays `http` or stays `https` is followed inside the internet card, which does not say so: on such a page relative links are worked out from the address you asked for.

When a page cannot be read, the one you were on stays, with the reason under it.

A text file keeps its lines. Something that is no text, a picture say, is not shown, and the reason names what it is. A page made of nothing but tables, forms or scripts says so instead of staying empty. A letter is shown as itself in any alphabet, also from a page in the old Windows encoding of Western Europe; other old encodings (Cyrillic, Greek, Japanese) come out wrong.

## What it is not

- **Not a fetch proxy.** With no card and no proxy set, `web <url>` says both (`no internet card: ...; and no proxy set`) rather than hanging or guessing.
- **Not a cache.** Nothing fetched is kept on this machine; a proxy keeps what it fetched.
- **Not a way around the capability system.** This package declares `internet`; a machine with no card and no proxy cannot browse no matter how it's configured.

## Files

| Installed at | What it is |
|---|---|
| `/usr/modules/web/init.lua` | the program: fetching, drawing, keys |
| `/usr/modules/web/render.lua` | `render(html, width, url) -> { lines, links }` — pure, no network, no screen, no filesystem |

Asks for `internet` (the fetch, here or through a proxy), `component` (the screen), and `fs.read`/`fs.write` for one file, `/etc/web.cfg`, which holds the chosen proxy and which only an admin can write. When backgrounded it freezes: a rendered page is static, so nothing should keep running while you're not looking at it.

## Tests

From `TOS-Extras/`:

- `lua web/browser/test_web.lua` — the renderer against fixture HTML: entities, other alphabets, wrapping, headings, lists, text files, links (including the bug a link near the end of a long paragraph used to trigger — its "text" was the whole paragraph, not just the anchor), `<pre>`, and tolerance for malformed markup.
- `lua web/browser/test_web_ui.lua` — the real screen, driven like an operator would: opening a URL, following a link, going back, scrolling, a page too big for the machine, and the no-capability / no-card / fetch-failure paths.
