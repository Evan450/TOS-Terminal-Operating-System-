-- Optional Utilities — web: a text-mode browser for TOS.
--
-- 1.1.0 — with no internet card here, pages come through a TRUSTED peer
--   running webproxyd, named with `web proxy set` (never discovered and
--   taken); `web proxy list` shows the TRUSTED peers that answer. A page
--   from the proxy's cache says how old it is, and "stale" past its TTL.
--
-- 1.2.1 — links work. A relative one was fetched as "http://" and its own
--   text, "&amp;" in one was sent as it stood, and a "<" inside a script
--   took the rest of the page with it. A site that moves from http to https
--   is followed there, where it ended at "HTTP 301". A long page opens: one
--   of 205 KB ended in "too long without yielding", and one of 119 KB with
--   many tags in "not enough memory". An address may be longer than the
--   screen, pasted, and in any alphabet, and a page is wrapped by its
--   letters, not its bytes. "it&#8217;s" was "it?s"; a list item with a
--   paragraph in it had no mark, and a link around a heading no words. A
--   text file keeps its lines, back goes to where you were, and a page too
--   big for the machine no longer ends the program. (test_web.lua,
--   test_web_ui.lua, test_web_big_page.lua)
--
-- browser-spec-draft.md's steps 1-2 are this package: the pure HTML
-- renderer (render.lua, §6) and the browser (init.lua). Steps 3-4, the
-- proxy and its cache, are the `webproxy` package; the exchange with a
-- proxy runs in kernel.internet, not here, so no program can listen in
-- on the pages another user fetched.
--
-- render(html, width) is pure and unit-tested off-box against fixture
-- HTML (test_web.lua, §6.3 — "touches no network, no screen, no
-- filesystem"). init.lua is fetching, drawing and keys; its own
-- seam with the engine is driven the same way calc/write's UI tests
-- drive theirs (test_web_ui.lua): a fake GPU, a scripted keyboard, a
-- fake `internet` capability.
--
-- `internet` is the capability with real weight here: this machine's
-- card, or a proxy this machine trusts. fs.read and fs.write are for one
-- file, /etc/web.cfg (the chosen proxy), which only an admin can write.
return {
  name        = "web",
  version     = "1.2.1",
  kind        = "command",
  category    = "network",
  description = "Text-mode browser: headings, paragraphs, lists, links and <pre>, read with this machine's internet card or a trusted peer's webproxy.",
  author      = "Strata Systems",
  files       = {
    "/usr/modules/web/init.lua",
    "/usr/modules/web/render.lua",
  },
  -- Full-screen program: the shell hands it the seat as its own
  -- process, so Ctrl+B can push it to the background and Ctrl+T
  -- brings it back instead of it owning the terminal until it exits.
  fullscreen  = true,
  -- Background policy (freeze): a rendered page is static once it's on
  -- screen -- no timer, no in-flight recalculation, nothing that should
  -- keep running while the operator isn't looking at it.
  background  = "freeze",

  commands     = { web = "/usr/modules/web/init.lua" },
  capabilities = { "internet", "component", "fs.read", "fs.write" },
  requires    = {},
}
