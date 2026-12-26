# write — a word processor

TOS already has `edit`, and this is not a second text editor. The difference is the **page**: `write` knows how wide a printed line is in pixels and how many lines fit on a sheet, so it shows where your document breaks, live, while you type, along with what it will cost in paper and ink before you spend either.

## Install

As admin, with the Optional Utilities disk inserted: `pkg install write`. No disk? [Install it over the network](../../README.md#installing-them). It **requires** the `printer` package, and the picker selects `printer` alongside it, marks it `[+]` and counts it in what will be installed, so nothing arrives behind your back. `mouse` is recommended, not needed.

The printer *hardware* is optional. Writing, pagination, the page view and saving all work on a machine with no printer in the world.

## Use

```
write /home/report.txt
```

opens the document, creating it if it doesn't exist. A name without a folder is one in the folder you are in. An older TOS cannot tell the program which folder that is: there, give the full path.

write tells TOS that `.wri` is its own format, and that a `.txt`, `.doc` or `.text` file is a write document when one of its lines starts with a dot command (`.title`, `.page`, `.center`, `.left`, `.color`, `.nf`). So `open report.txt` and Enter in the file browser bring such a file here, any other text file stays the editor's, and `edit` on a write document says so on its status line, with Ctrl+O to switch (`man open`).

| Key | Does |
|---|---|
| F1 | help |
| F2 or Ctrl+S | save |
| F3 | print |
| F4 | set the title |
| F5 | switch between the text and the page view |
| F6 | start a new page here |
| F7 | centre from this line on; again to undo it |
| Ctrl+B | send it to the background; Ctrl+T brings it back |
| Ctrl+Q | quit, asking to save first if there are changes (Ctrl+Q again goes back) |

A save that cannot be made (a full disk, a file this account may not write) leaves the old document as it was on the disk and the new one open on the screen, and says why. F2 again then asks for another name. `write` does not close on a save that failed.

The page view is a read-only proof: PgUp and PgDn turn the sheets, and on a screen too low for the 20 lines of one, go through it first.

Any letter your keyboard types goes in, and what you paste goes in at the cursor. A click puts the cursor there. A document can be 64 KB; one that is full says so and takes no more. There is no search yet: `edit` has one, and the file is the same plain text.

The rail under the title shows the page and line you are on, the word count, and the cost in sheets, black ink and colour ink. It ends `[printer widths]` when the breaks come from the attached printer's own measurements, or `[estimated widths]` when they come from the driver's transcribed table, because an estimated break and a real one are not equally trustworthy.

## The file is plain text

Formatting rides on dot commands at the start of a line, the roff way:

```
.title My Report      the printed item's name
.center               centre from here on (.left goes back)
.color 0xFF0000       colour from here on (.color off stops); FF0000 will do
.page                 start a new page
.nf                   no fill: lines print as typed, spaces and all (.fi fills again)
..                    a line that really does start with a dot
```

Ordinary text is filled: each line is re-flowed to the page, which squeezes a run of spaces to one, the right thing for prose. Between `.nf` and `.fi` a line keeps its spacing whenever it fits, so a table lined up with spaces stays lined up on paper; one too wide for the page still wraps rather than being clipped.

So a document can be read with `cat`, searched with `grep`, fixed in `edit` and sent by `mail`, and it is never executable. Colour costs a unit of colour ink for every line printed in it, which is why it is something you turn on rather than a default.

## Opening a document from another program

`write` exports `api.open(path, text, o)` for other packages. It opens `text` as an unsaved document that F2 would save at `path`, so nothing reaches the disk unless the operator decides it should. calc's `/Print Document` uses it to hand over a range laid out as pages, inside calc's own process. A caller checks that `api` exists before using it: write 1.0.0 has none.

## Why it depends on `printer`

It is the one hard dependency between add-ons in the set, and it is deliberate. The page model (widths, wrapping, pagination, costs) lives in the driver's `printerfmt.lua`. Without it there is no page, and a word processor with no page is `edit` with extra steps. A `write` that carried its own copy would mean two definitions of how tall a page is, drifting apart. The reverse does not hold: plenty of machines want the driver and the `printer` command with no word processor anywhere near them, so the two stay separate packages.

## Files

| Installed at | What it is |
|---|---|
| `/usr/modules/write/init.lua` | the program: drawing, keys, files |
| `/usr/modules/write/doc.lua` | the document model: parsing the dot commands and finding the page breaks; pure |

It asks for `fs.read` and `fs.write` for documents, `component` for the screen and `peripheral.printer` to print. No `load`, because a document is never run, and no network. When backgrounded it freezes completely, since an editor holds unsaved work and nothing should touch it while you are not looking.

## Tests

From `TOS-Extras/`: `lua modules/write/test_write.lua` for the document model and `lua modules/write/test_write_ui.lua` for the program, installed and typed at. Most of the first pins the mapping from a line of the source to its page, because when that goes wrong the ruler drifts silently.
