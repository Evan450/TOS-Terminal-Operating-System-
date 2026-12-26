-- Optional Utilities — calc: a spreadsheet for TOS, the Lotus 1-2-3 way.
--
-- A keyboard program of the DOS era: the three-line control panel, the
-- MODE indicator, every command a / and a few letters away, pointing at
-- cells with the arrows while typing a formula. 1-2-3's syntax
-- (@SUM(A1..A9), $A$1, label prefixes) beside calc 1's (=SUM(A1:A9)),
-- and calc 1's files open unchanged in meaning.
--
-- The formula engine is a hand-written TOKENIZER + RECURSIVE-DESCENT
-- PARSER, deliberately NOT `load()`-based. The usual shortcut is to
-- rewrite "=A1*2" into Lua and execute it; that would make every saved
-- sheet an executable file and the sandbox the only thing between a
-- shared .calc and the machine. Nothing a cell contains is ever
-- executed here — a hostile formula's worst outcome is #SYNTAX!. It is
-- also why this package does NOT request the `load` capability.
--
-- Runs fully inside the pkg sandbox: draws through the sandboxed
-- `component` GPU proxy, pulls raw signals, and reads/writes through the
-- session-bound `fs` — so a sheet is always saved with the calling
-- user's permissions.
--
-- OPTIONAL COMPANIONS, never required. With the printer driver
-- installed, /Print offers Printer; with write, it offers Document (the
-- range laid out as pages and handed to write, unsaved). Both are found
-- by their files and loaded only when used, so neither costs a byte of
-- memory until then — and printing is why this manifest now declares
-- peripheral.printer: the driver checks the CALLER's capability, and
-- paper and ink are the operator's to spend, so `pkg info calc` says so.
-- Every print asks first, with the cost.
--
-- The model + engine (sheet.lua, ops.lua) and the layouts (print.lua,
-- graph.lua) are pure and unit-tested off-box; test_calc_ui.lua drives
-- the real screen.
return {
  -- 2.0.3 — it draws only what changed. It drew the whole sheet at every key,
  -- and three letters a second was all it took. A CSV carries the real numbers, not the four digits the grid had
  -- room for. A failed save keeps the old file and the open worksheet, a save
  -- asks before it replaces a file it did not open, an import that does not all
  -- fit says so, and large whole numbers no longer wrap round. `calc book` opens
  -- the book in the folder you are in, not always the one in your home. /Copy
  -- and /Move pointed at with the arrows go to the cell pointed at: Copy filled
  -- every cell on the way there, and Move moved nothing. A letter that is not
  -- English, pressed in the menu, no longer ends calc, and labels, titles and
  -- file names take any letter, which the text functions count as one. A graph
  -- of a number too large to draw no longer runs for ever. Insert no longer
  -- drops the last row of a full sheet, and the print, sort and graph ranges
  -- follow Insert, Delete and Move. /Range Value keeps a label as it is. The
  -- menus say when a print, a graph or a sort did not go and why, and can be
  -- read on 50 columns. A long title is printed whole, and a 5" in a CSV no
  -- longer takes the rest of the file into its cell.
  --
  name        = "calc",
  version     = "2.0.3",
  kind        = "command",
  category    = "productivity",
  description = "Spreadsheet, the Lotus 1-2-3 way: / menus, pointing, @functions, formats, copy/move, sort, graphs, print.",
  author      = "Strata Systems",
  files       = {
    "/usr/modules/calc/init.lua",
    "/usr/modules/calc/sheet.lua",
    "/usr/modules/calc/ops.lua",      -- Copy/Move/Insert/Delete/Sort: formula rewriting
    "/usr/modules/calc/menu.lua",     -- the / menu tree, as data
    "/usr/modules/calc/print.lua",    -- page layout: printer, file, write
    "/usr/modules/calc/graph.lua",    -- /Graph, in characters
  },
  -- Full-screen program: the shell hands it the seat as its own
  -- process, so Ctrl+B can push it to the background and Ctrl+T
  -- brings it back instead of it owning the terminal until it exits.
  fullscreen  = true,
  -- Background policy (drowsy): let an in-flight recalc finish if you glance away.
  background  = "drowsy",

  commands     = { calc = "/usr/modules/calc/init.lua" },
  -- What `open` (and Enter in the file browser) hands to calc: its own
  -- .calc, and CSV, which it imports into a new worksheet.
  handles      = {
    { ext = { "calc" }, as = "native" },
    { ext = { "csv" } },
  },
  -- No `load` cap on purpose (see above). fs for sheets, component for
  -- the GPU, peripheral.printer for /Print Printer. Nothing else.
  capabilities = { "fs.read", "fs.write", "component", "peripheral.printer" },
  requires    = {},
  -- Soft suggestions, never installed behind your back: the mouse makes
  -- cells and menu items clickable; printer and write each add a /Print
  -- destination.
  recommends  = { "mouse", "printer", "write" },
}
