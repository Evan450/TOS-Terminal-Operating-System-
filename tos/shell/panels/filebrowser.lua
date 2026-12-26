-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- ╔══════════════════════════════════════════════════════╗
-- ║  TOS Shell - Panels File Browser Operations          ║
-- ║  Navigate, copy, move, delete, rename, mkdir, etc.   ║
-- ╚══════════════════════════════════════════════════════╝

local helpers = require("shell.panels.helpers")
local dialogs = require("shell.panels.dialogs")

local M = {}

local function pullSignal()
  if coroutine.isyieldable and coroutine.isyieldable() then
    local P = package.loaded["kernel.process"]
    if P and P.promptWait then return P.promptWait() end
    return coroutine.yield()
  end
  return require("computer").pullSignal(0.05)
end

--! An empty list and one that could not be read looked the same here.
local function sayShort(S)
  if S.browser.short then S.lastOut = { "This may not be all of it: " .. S.browser.short, S.T.warning } end
end

function M.navigateUp(S)
  -- Route through fs.normalize so trailing slashes, "//" runs, and any
  -- ".." that survives the regex match end up resolved instead of
  -- leaking into S.browser.path. Cheap insurance — the regex alone is
  -- correct for clean inputs but not robust against odd ones.
  local parent = S.browser.path:match("^(.*)/[^/]+/?$") or "/"
  if parent == "" then parent = "/" end
  S.browser.path = S.F.normalize and S.F.normalize(parent) or parent
  S.browser.sel = 1; S.browser.scroll = 0; helpers.loadFiles(S, S.browser)
  S.cwd = S.browser.path
  sayShort(S)
end

function M.navigateInto(S, dirName)
  local target = S.F.join(S.browser.path, dirName)
  if not helpers.canRead(S, target) then return end
  S.browser.path = target
  S.browser.sel = 1; S.browser.scroll = 0; helpers.loadFiles(S, S.browser)
  S.cwd = S.browser.path
  sayShort(S)
end

-- Yes/No confirmation prompt drawn on the output row. Returns true if
-- the user pressed y/Y, false otherwise. Used by paste-overwrite,
-- rename-overwrite, and any other "are you sure?" gate.
local function promptYN(S, message)
  local D, T, W = S.D, S.T, S.W
  D.fill(1, S.OUT_ROW, W, 1, " ", T.fg, T.bg)
  D.set(1, S.OUT_ROW, (message .. " (y/n)"):sub(1, W), T.warning, T.bg)
  while true do
    local sig, _, ch = pullSignal()
    -- Shift alone (char 0) is not an answer: Shift+Y used to mean no.
    if sig == "key_down" and ch ~= 0 then
      if ch == 121 or ch == 89 then return true end
      return false
    end
  end
end

--! Paste, move and rename all go through shell/filemove.lua, which is where
--! a file is kept from being lost on the way: this used to remove the target
--! before a rename, and on a server that ignores case the target of
--! notes.txt -> Notes.txt IS notes.txt. (test_cp_mv_safety.lua)
--- Copy or move, asking before a file is replaced. true; nil for "no";
--- or false and why.
local function putAsking(S, src, dst, move)
  local okM, FM = pcall(require, "shell.filemove")
  if not okM then return false, tostring(FM) end
  local ok, why, kind = FM.put(S.F, src, dst, { move = move })
  if ok or kind ~= "exists" then return ok, why end
  local name = dst:match("[^/]+$") or dst
  local overDir = S.F.isDirectory(dst)
  if overDir and (move or not S.F.isDirectory(src)) then return false, why end
  if not promptYN(S, overDir and ("Copy into the folder '" .. name .. "' that is there?")
                     or ("Overwrite '" .. name .. "'?")) then return nil end
  ok, why = FM.put(S.F, src, dst, { move = move, force = true })
  return ok, why
end

function M.doCopy(S)
  local T = S.T
  if S.clipboard then
    local dst = S.F.join(S.browser.path, S.clipboard.name)
    local ok2, err2 = putAsking(S, S.clipboard.path, dst, false)
    helpers.refreshBrowser(S)
    if ok2 then
      S.lastOut = { "Pasted: " .. S.clipboard.name .. " -> " .. S.browser.path, T.highlight }
    elseif ok2 == nil then
      S.lastOut = { "Cancelled", T.dim }
    else
      S.lastOut = { "Paste failed: " .. tostring(err2 or "unknown"), T.error }
    end
    S.clipboard = nil
  else
    local path, f = helpers.selPath(S)
    if not path then S.lastOut = { "Select a file or folder to copy", T.warning }; return end
    if not helpers.canRead(S, path) then return end
    S.clipboard = { path = path, name = f.name }
    S.lastOut = { "Marked: " .. f.name .. "  -- navigate & F5 to paste", T.highlight }
  end
end

function M.doMove(S, path, f)
  local T = S.T
  if not path then
    path, f = helpers.selPath(S)
    if not path or f.dir then S.lastOut = { "Select a file to move", T.warning }; return end
  end
  if not helpers.canWrite(S, path) then return end
  local dest = dialogs.promptInput(S, "Move to: ", 60)
  if not dest or #dest == 0 then S.lastOut = { "Cancelled", T.dim }; return end
  local dst = helpers.resolvePath(S, dest)
  if S.F.isDirectory(dst) then dst = S.F.join(dst, f.name) end
  if not helpers.canWrite(S, dst) then return end
  local ok, why = putAsking(S, path, dst, true)
  helpers.refreshBrowser(S)
  if ok then S.lastOut = { "Moved: " .. f.name .. " -> " .. dst, T.highlight }
  elseif ok == nil then S.lastOut = { "Cancelled", T.dim }
  else S.lastOut = { "Move failed: " .. tostring(why), T.error } end
end

function M.doDelete(S, path, f)
  local T = S.T
  -- This action is now the most recent thing that happened on the seat, so
  -- whatever `why` was holding is stale. F8 is not a command and never
  -- reaches the executor's dispatch, which is where typed commands clear it.
  helpers.clearFailure(S)
  if not path then
    path, f = helpers.selPath(S)
    if not path then S.lastOut = { "Nothing selected", T.warning }; return end
  end
  if path == "/" then return helpers.fail(S, "Cannot delete root", nil, "delete") end
  if not helpers.canWrite(S, path) then return end
  -- INTRUSIVE confirm. Deletion is destructive and irreversible, so it
  -- earns the modal box (danger-coloured, default focus on the safe
  -- [Cancel]) rather than a status-line (y/n) the operator can blow
  -- past on reflex. The caller's `draw = 3` repaints over the box after
  -- we return, so no redraw callback is needed here.
  --! F8 GOES THROUGH THE TRASH, like `rm` does.
  --!
  --! It used to call fs.remove directly, so the same operation was
  --! recoverable when typed and irreversible when pressed -- and the box
  --! said "This cannot be undone", which was true only because of the
  --! bypass. An operator who deleted from the browser and then looked in
  --! the trash found nothing, which is one of the two halves of the
  --! reported "the trash seems to be broken".
  --!
  --! The system paths that `rm` keeps out of a user's home trash are kept
  --! out here too, and they are the paths this prompt still describes as
  --! permanent. (test_delete_trash_report.lua)
  local sysSkip = path:match("^/tos") or path:match("^/etc")
                  or path:match("^/var") or path:match("^/usr")
  local trashMod
  if not sysSkip then
    local okT, m = pcall(require, "kernel.trash")
    -- A guest has no trash: the box promised one, and the file was gone.
    -- (test_leaving_unsaved.lua)
    if okT and m and m.put and not (m.has and not m.has(helpers.sessionOf(S))) then trashMod = m end
  end
  local go = dialogs.confirm(S,
    "Delete '" .. f.name .. "'?\n" ..
    (trashMod and "It goes to the trash; 'trash restore' brings it back."
               or "This cannot be undone."),
    { title = "Delete File", severity = "danger",
      yes = "Delete", no = "Cancel", default = "no" })
  if not go then S.lastOut = { "Cancelled", T.dim }; return end

  if trashMod then
    local ok2, err2 = trashMod.put(path, helpers.sessionOf(S))
    if ok2 and S.F.exists(path) then
      helpers.refreshBrowser(S)
      helpers.fail(S, "Not removed: " .. f.name .. " is still there, because its disk would not "
        .. "let it go. A copy is in the trash.", nil, "delete")
      return
    elseif ok2 then
      helpers.refreshBrowser(S)
      local full = helpers.trashFull(S.F)
      S.lastOut = { "Trashed: " .. f.name .. " (use 'trash restore' to undo)" .. (full and ". " .. full or ""), T.highlight }
      return
    end
    local why = tostring(err2 or "unknown reason")
    if not why:find("no trash", 1, true) then
      -- The trash exists and refused (too large, move failed). Do NOT
      -- quietly turn a recoverable delete into a permanent one.
      helpers.fail(S, "Not trashed: " .. why
        .. " — still there; use  rm --hard  to force  [E-304 ERR_TRASH_REFUSED]", nil, "delete")
      return
    end
  end

  -- Capture and surface fs.remove's return value. An earlier version
  -- dropped it and always printed "Deleted: foo" — including for
  -- non-empty directories, where OC's filesystem.remove returns false,
  -- leaving a green success message beside a dir still in the list.
  local ok, err = S.F.remove(path)
  if ok and S.F.exists(path) then ok, err = false, f.name .. " is still there" end
  helpers.refreshBrowser(S)
  if ok then
    S.lastOut = { "Deleted: " .. f.name, T.highlight }
  else
    -- Through helpers.fail so `why` can explain it. This is the message the
    -- protected-path guard arrives in when F8 is pressed on /tos: securefs
    -- returns its refusal as `err`, and it is long enough that the operator's
    -- first instinct is to ask `why`.
    helpers.fail(S, "Delete failed: "
      .. tostring(err or "is the directory non-empty?"), nil, "delete")
  end
end

function M.doMkdir(S)
  local T = S.T
  if not helpers.canWrite(S, S.browser.path) then return end
  local name = dialogs.promptInput(S, "New directory name: ", 40)
  if not name or #name == 0 then S.lastOut = { "Cancelled", T.dim }; return end
  local ok, why = S.F.makeDirectory(S.F.join(S.browser.path, name))
  if ok then
    helpers.refreshBrowser(S)
    S.lastOut = { "Created: " .. name, T.highlight }
  else
    S.lastOut = { "Could not create " .. name .. ": " .. tostring(why or "the disk refused"), T.error }
  end
end

function M.doRename(S, path, f)
  local T = S.T
  if not path then
    path, f = helpers.selPath(S)
    if not path then S.lastOut = { "Nothing selected", T.warning }; return end
  end
  if not helpers.canWrite(S, path) then return end
  local newName = dialogs.promptInput(S, "Rename to: ", 60)
  if not newName or #newName == 0 then S.lastOut = { "Cancelled", T.dim }; return end
  local dst = S.F.join(S.browser.path, newName)
  if dst == path then S.lastOut = { "Cancelled", T.dim }; return end
  if not helpers.canWrite(S, dst) then return end
  local ok, why = putAsking(S, path, dst, true)
  helpers.refreshBrowser(S)
  if ok then S.lastOut = { "Renamed: " .. f.name .. " -> " .. newName, T.highlight }
  elseif ok == nil then S.lastOut = { "Cancelled", T.dim }
  else S.lastOut = { "Rename failed: " .. tostring(why), T.error } end
end

function M.doNewFile(S)
  local T = S.T
  if not helpers.canWrite(S, S.browser.path) then return end
  local name = dialogs.promptInput(S, "New file name: ", 40)
  if not name or #name == 0 then S.lastOut = { "Cancelled", T.dim }; return end
  local p = S.F.join(S.browser.path, name)
  --! Writing "" to a file that is there empties it. This did, and then said
  --! "Created". (test_cp_mv_safety.lua)
  if S.F.exists(p) then
    S.lastOut = { "There is already a file called " .. name .. ". It was not changed.", T.warning }
    return
  end
  local ok, why = S.F.writeFile(p, "")
  if ok then
    helpers.refreshBrowser(S)
    S.lastOut = { "Created: " .. name, T.highlight }
  else
    S.lastOut = { "Could not create " .. name .. ": " .. tostring(why or "the disk refused"), T.error }
  end
end

return M
