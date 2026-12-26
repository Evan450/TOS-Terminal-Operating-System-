-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS System Manifest - Single source of truth for system files.
-- Used by:
--   /init.lua (boot verification, critical files only)
--   kernel.verifySystem() (full integrity check via `verify` command)
--   deploy/install tooling (panels deploy, install.lua)
--
-- Fields:
--   path     = absolute path on the OC filesystem
--   critical = true if the system cannot boot without this file
--   floor    = true if TOS must keep this file when it strips itself: Safe
--              Mode boots and the emergency terminal exists on these alone.
--              test_manifest_floor.lua proves the set closed under require,
--              and build/floorboot.py boots it.
--
-- Coverage rule: every runtime .lua file under /tos, /etc/rc.d,
-- /usr/bin, /usr/modules and the bootstrap files at the root MUST
-- appear here. /usr/lib/tests is intentionally excluded — those are
-- unit tests for development, not part of a deployed install.
--
-- After the Dev/Release/Extras split (see ../../README.md): the
-- master-skeleton and the OpenOS-side cluster worker now live under
-- ../../TOS-Extras/ rather than inside the source tree, and ship via
-- the Optional Utilities installer instead of /tos/deploy.
-- PaneUI (../../TOS-Extras/pane-ui/) lives there too but ships NEITHER
-- way: it targets OpenOS, not TOS, so it is not a `pkg` package and is
-- not on the Optional Utilities disk -- its own README says so, and
-- TOS-Extras/README.md links it as a by-hand copy. This comment used
-- to claim otherwise (Area 4 audit, 2026-10-23); nothing on the
-- Optional Utilities side actually packages it, so the claim was just
-- wrong, not a description of a real, unused shipping path.
-- The bundled-modules entries (tape-storage, tetris) remain listed
-- here for now because the Dev manifest is intentionally inclusive;
-- the Release build's strip pass auto-prunes any entry whose target
-- file isn't present in the dist tree, so the Release manifest stays
-- accurate without a manual edit.
--
-- A coverage test under /usr/lib/tests/test_manifest_completeness.lua
-- enforces this; if you add a runtime file, also add it here, or the
-- test will fail and `deploy` will silently ship an incomplete image.

return {
  -- ── Boot ─────────────────────────────────────────────────
  { path = "/init.lua",                       critical = true, floor = true  },
  { path = "/install.lua",                    critical = false },

  -- ── Kernel core ──────────────────────────────────────────
  { path = "/tos/kernel/init.lua",            critical = true, floor = true  },
  { path = "/tos/kernel/log.lua",             critical = true, floor = true  },
  { path = "/tos/kernel/hal.lua",             critical = true, floor = true  },
  { path = "/tos/kernel/event.lua",           critical = true, floor = true  },
  { path = "/tos/kernel/process.lua",         critical = true, floor = true  },
  { path = "/tos/kernel/fs.lua",              critical = true, floor = true  },
  { path = "/tos/kernel/serialize.lua",       critical = true, floor = true  },
  { path = "/tos/kernel/display.lua",         critical = true, floor = true  },

  -- ── Kernel optional ──────────────────────────────────────
  { path = "/tos/kernel/screen.lua",          critical = false, floor = true },
  { path = "/tos/kernel/clipboard.lua",       critical = false },
  { path = "/tos/kernel/config.lua",          critical = false, floor = true },
  { path = "/tos/kernel/users.lua",           critical = false, floor = true },
  { path = "/tos/kernel/securefs.lua",        critical = false, floor = true },
  { path = "/tos/kernel/sandbox.lua",         critical = false },
  { path = "/tos/kernel/instrument.lua",      critical = false },
  { path = "/tos/kernel/glass.lua",           critical = false },
  { path = "/tos/kernel/power.lua",           critical = false },
  { path = "/tos/kernel/rc.lua",              critical = false },
  { path = "/tos/kernel/crypto.lua",          critical = false, floor = true },
  { path = "/tos/kernel/datacard.lua",        critical = false },
  { path = "/tos/kernel/logo.lua",            critical = false },
  { path = "/tos/kernel/pipe.lua",            critical = false, floor = true },
  { path = "/tos/kernel/env.lua",             critical = false },
  { path = "/tos/kernel/cron.lua",            critical = false },
  { path = "/tos/kernel/audio.lua",           critical = false },
  { path = "/tos/kernel/theme.lua",           critical = false },
  { path = "/tos/kernel/monitor.lua",         critical = false, floor = true },
  { path = "/tos/kernel/proctree.lua",        critical = false },
  { path = "/tos/kernel/taskview.lua",        critical = false },
  { path = "/tos/kernel/pkg.lua",             critical = false },
  { path = "/tos/kernel/pkgops.lua",          critical = false },
  { path = "/tos/kernel/swap.lua",            critical = false },
  { path = "/tos/kernel/compress.lua",        critical = false },
  { path = "/tos/kernel/sysinfo.lua",         critical = false, floor = true },
  { path = "/tos/kernel/bootcfg.lua",         critical = false, floor = true },
  { path = "/tos/kernel/bootsettings.lua",    critical = false },
  { path = "/tos/kernel/bootsteps.lua",       critical = false },
  { path = "/tos/kernel/recovery.lua",        critical = false },
  { path = "/tos/kernel/cowfs.lua",           critical = false },
  { path = "/tos/kernel/pkgfs.lua",           critical = false },
  { path = "/tos/kernel/policy.lua",          critical = false, floor = true },
  { path = "/tos/kernel/policyload.lua",      critical = false, floor = true },
  { path = "/tos/kernel/repair.lua",          critical = false },
  { path = "/tos/kernel/netrepair.lua",       critical = false, group = "internet" },
  -- `strip`: feature groups off the base image, and back (in no group).
  { path = "/tos/kernel/strip.lua",           critical = false },
  { path = "/tos/kernel/srm.lua",             critical = false },
  { path = "/tos/kernel/errors.lua",          critical = false },
  { path = "/tos/kernel/notify.lua",          critical = false },
  { path = "/tos/kernel/ipc.lua",             critical = false },
  { path = "/tos/kernel/sha256.lua",          critical = false, floor = true },
  -- Package signing. All three are LAZILY loaded — nothing requires them
  -- until a signature is actually present to check — but they are listed
  -- here because the manifest is what `verify` walks. A file the image
  -- ships and the manifest omits is a file tampering cannot be detected
  -- in, and ed25519.lua is precisely the file an attacker would want to
  -- edit: make verify() return true and every other gate opens.
  { path = "/tos/kernel/sha512.lua",          critical = false },
  { path = "/tos/kernel/curve25519field.lua", critical = false },
  { path = "/tos/kernel/ed25519.lua",         critical = false },
  { path = "/tos/kernel/x25519.lua",          critical = false, group = "network" },
  { path = "/tos/kernel/pkgsign.lua",         critical = false },
  { path = "/tos/kernel/backup.lua",          critical = false },
  { path = "/tos/kernel/diag.lua",            critical = false, floor = true },
  { path = "/tos/kernel/internet.lua",        critical = false, group = "internet" },
  { path = "/tos/kernel/pkgremote.lua",       critical = false, group = "internet" },
  { path = "/tos/kernel/jbod.lua",            critical = false, group = "jbod" },
  { path = "/tos/kernel/diskmount.lua",       critical = false },
  { path = "/tos/kernel/netfs.lua",           critical = false, group = "network" },
  { path = "/tos/kernel/selftest.lua",        critical = false, floor = true },
  { path = "/tos/kernel/keychain.lua",        critical = false },
  { path = "/tos/kernel/profile.lua",         critical = false },
  { path = "/tos/kernel/i18n.lua",            critical = false, group = "i18n" },
  { path = "/tos/kernel/ustr.lua",            critical = false },
  { path = "/tos/kernel/trash.lua",           critical = false },
  { path = "/tos/kernel/vault.lua",           critical = false },

  -- ── Networking ───────────────────────────────────────────
  { path = "/tos/kernel/net/init.lua",        critical = false, group = "network" },
  { path = "/tos/kernel/net/protocol.lua",    critical = false, group = "network" },
  { path = "/tos/kernel/net/trust.lua",       critical = false, group = "network" },
  { path = "/tos/kernel/net/transfer.lua",    critical = false, group = "network" },
  { path = "/tos/kernel/net/remote.lua",      critical = false, group = "network" },
  { path = "/tos/kernel/net/parts.lua",       critical = false, group = "network" },
  { path = "/tos/kernel/net/aliases.lua",     critical = false, group = "network" },
  { path = "/tos/kernel/net/chatpair.lua",    critical = false, group = "network" },
  { path = "/tos/kernel/net/mesh.lua",        critical = false, group = "network" },
  { path = "/tos/kernel/net/meshctl.lua",     critical = false, group = "network" },

  -- ── Shell ────────────────────────────────────────────────
  { path = "/tos/shell/init.lua",             critical = true, floor = true  },
  -- CRITICAL, like the launcher above it and unlike the panels tree: the
  -- CLI is the interface a seat falls back to when the TUI will not
  -- load, and `ui=cli` boots straight into it. A machine that has lost
  -- this has lost both of its shells and is down to the emergency
  -- terminal.
  { path = "/tos/shell/cli.lua",              critical = true, floor = true  },
  { path = "/tos/shell/quitkey.lua",          critical = true, floor = true  },
  -- The sandbox-environment builder both shells hand to every program
  -- they run. Not critical to REACH a prompt, but a shell that cannot
  -- build a program env cannot run anything from it.
  { path = "/tos/shell/progenv.lua",          critical = false, floor = true },
  -- The shared keybind table. Not critical to reach a prompt, but a
  -- machine that lost it falls back to the coded defaults rather than
  -- to no keys at all — see the module.
  { path = "/tos/shell/keys.lua",             critical = false },
  { path = "/tos/shell/open.lua",             critical = false, floor = true },
  { path = "/tos/shell/filemove.lua",         critical = false, floor = true },
  { path = "/tos/shell/ext.lua",              critical = false },
  { path = "/tos/shell/login.lua",            critical = false, floor = true },
  { path = "/tos/shell/colophon.lua",         critical = false },
  { path = "/tos/shell/syntax.lua",           critical = false },
  { path = "/tos/shell/chat.lua",             critical = false, group = "network" },
  { path = "/tos/shell/clustersetup.lua",     critical = false, group = "cluster" },
  { path = "/tos/shell/pkgpicker.lua",        critical = false },
  { path = "/tos/shell/tutorial.lua",         critical = false },
  { path = "/tos/shell/kiosk.lua",            critical = false },
  { path = "/tos/shell/launcher.lua",         critical = false },

  -- ── Panels (Norton Commander UI) ─────────────────────────
  { path = "/tos/shell/panels.lua",           critical = false },
  { path = "/tos/shell/panels/init.lua",      critical = false },
  { path = "/tos/shell/panels/commands.lua",  critical = false, floor = true },
  { path = "/tos/shell/panels/context.lua",   critical = false },
  { path = "/tos/shell/panels/dialogs.lua",   critical = false },
  { path = "/tos/shell/panels/draw.lua",      critical = false },
  { path = "/tos/shell/panels/apps.lua",      critical = false },
  { path = "/tos/shell/panels/takeover.lua",  critical = false },
  { path = "/tos/shell/panels/editor.lua",    critical = false },
  { path = "/tos/shell/panels/events.lua",    critical = false },
  { path = "/tos/shell/panels/executor.lua",  critical = false, floor = true },
  { path = "/tos/shell/panels/filebrowser.lua", critical = false },
  { path = "/tos/shell/panels/helpers.lua",   critical = false, floor = true },
  { path = "/tos/shell/panels/keymap.lua",    critical = false, floor = true },
  { path = "/tos/shell/panels/menus.lua",     critical = false },
  { path = "/tos/shell/panels/menudefs.lua",  critical = false },
  { path = "/tos/shell/panels/menubar.lua",   critical = false },
  { path = "/tos/shell/panels/menucmd.lua",   critical = false },
  { path = "/tos/shell/panels/keyscmd.lua",   critical = false },
  { path = "/tos/shell/panels/screendumpcmd.lua", critical = false },
  { path = "/tos/shell/panels/profilecmd.lua", critical = false },
  { path = "/tos/shell/panels/vaultcmd.lua", critical = false },
  { path = "/tos/shell/panels/mouse.lua",     critical = false },
  { path = "/tos/shell/panels/state.lua",     critical = false },
  { path = "/tos/shell/panels/tabs.lua",      critical = false },
  { path = "/tos/shell/panels/widgets.lua",   critical = false },
  { path = "/tos/shell/panels/ui.lua",        critical = false },
  { path = "/tos/shell/panels/desktop.lua",   critical = false },
  { path = "/tos/shell/panels/desktiles.lua", critical = false },
  { path = "/tos/shell/panels/deskmodel.lua", critical = false },
  { path = "/tos/shell/panels/deskedit.lua",  critical = false },
  { path = "/tos/shell/panels/desktopcmd.lua", critical = false },
  { path = "/tos/shell/panels/form.lua",      critical = false },
  { path = "/tos/shell/panels/home.lua",      critical = false },
  { path = "/tos/shell/panels/selection.lua", critical = false },
  { path = "/tos/shell/panels/textcol.lua",   critical = false },
  { path = "/tos/shell/panels/diskprobe.lua", critical = false },
  { path = "/tos/shell/panels/settingsapp.lua", critical = false },
  { path = "/tos/shell/panels/actions.lua",    critical = false },
  { path = "/tos/shell/panels/actionsapp.lua", critical = false },
  { path = "/tos/shell/panels/actionscmd.lua", critical = false },
  { path = "/tos/shell/panels/monitorapp.lua", critical = false },
  { path = "/tos/shell/panels/chatapp.lua",   critical = false, group = "network" },
  -- (mailapp.lua left with the mail package — stage 5. The app registry
  -- pcall-requires "mailapp" from /usr/lib when the add-on is installed.)

  -- Command-table subfiles (v1.3 split — see panels/commands.lua header)
  { path = "/tos/shell/panels/commands/core.lua",   critical = false, floor = true },
  { path = "/tos/shell/panels/commands/admin.lua",  critical = false, floor = true },
  { path = "/tos/shell/panels/commands/pkg.lua",    critical = false },
  { path = "/tos/shell/panels/commands/extras.lua", critical = false },

  -- ── Compat layer (OpenOS-compatible APIs) ────────────────
  { path = "/tos/compat/init.lua",            critical = false },
  { path = "/tos/compat/buffer.lua",          critical = false },
  { path = "/tos/compat/colors.lua",          critical = false },
  { path = "/tos/compat/event.lua",           critical = false },
  { path = "/tos/compat/filesystem.lua",      critical = false },
  { path = "/tos/compat/internet.lua",        critical = false, group = "internet" },
  { path = "/tos/compat/io.lua",              critical = false },
  { path = "/tos/compat/keyboard.lua",        critical = false },
  { path = "/tos/compat/note.lua",            critical = false },
  { path = "/tos/compat/process.lua",         critical = false },
  { path = "/tos/compat/robot.lua",           critical = false },
  { path = "/tos/compat/serialization.lua",   critical = false },
  { path = "/tos/compat/shell_api.lua",       critical = false },
  { path = "/tos/compat/sides.lua",           critical = false },
  { path = "/tos/compat/term.lua",            critical = false },
  { path = "/tos/compat/text.lua",            critical = false },

  -- ── Peripheral helpers ───────────────────────────────────
  { path = "/tos/peripheral/inventory.lua",   critical = false },
  { path = "/tos/peripheral/redstone.lua",    critical = false },
  { path = "/tos/peripheral/robot.lua",       critical = false },

  -- ── Boot services (rc.d) ─────────────────────────────────
  { path = "/etc/rc.d/10-discoveryd.lua",     critical = false, group = "network" },
  { path = "/etc/rc.d/20-chatrelay.lua",      critical = false, group = "network" },
  { path = "/etc/rc.d/20-fileshare.lua",      critical = false, group = "network" },
  { path = "/etc/rc.d/20-netfsd.lua",         critical = false, group = "network" },
  { path = "/etc/rc.d/20-rshd.lua",           critical = false, group = "network" },
  -- Ships DISABLED by default (security): rshd registers but doesn't
  -- auto-start unless an admin runs `service start 20-rshd`. This marker
  -- must ship so fresh installs stay opt-in.
  { path = "/etc/rc.d/20-rshd.disabled",      critical = false, group = "network" },

  -- ── /usr/bin tools ───────────────────────────────────────

  -- (Bundled modules moved to the optional cluster/Optional-Utilities
  --  packages in v1.3.1 — they are no longer part of the base image and
  --  install via `pkg`. See TOS-Extras/.)

  -- ── /usr/man manual pages (read by the `man` command) ────
  { path = "/usr/man/boot.man",               critical = false },
  { path = "/usr/man/actions.man",            critical = false },
  { path = "/usr/man/bootsettings.man",       critical = false },
  { path = "/usr/man/compress.man",           critical = false },
  { path = "/usr/man/decompress.man",         critical = false },
  { path = "/usr/man/desktop.man",            critical = false },
  { path = "/usr/man/edit.man",               critical = false },
  { path = "/usr/man/open.man",               critical = false },
  { path = "/usr/man/filesystem.man",         critical = false },
  { path = "/usr/man/intercom.man",           critical = false },
  { path = "/usr/man/jbod.man",               critical = false, group = "jbod" },
  { path = "/usr/man/overlay.man",            critical = false },
  { path = "/usr/man/netfs.man",              critical = false, group = "network" },
  { path = "/usr/man/man.man",                critical = false },
  { path = "/usr/man/memory.man",             critical = false },
  { path = "/usr/man/net.man",                critical = false, group = "network" },
  { path = "/usr/man/networking.man",         critical = false, group = "network" },
  { path = "/usr/man/notify.man",             critical = false },
  { path = "/usr/man/packages.man",           critical = false },
  { path = "/usr/man/pkg.man",                critical = false },
  { path = "/usr/man/screen.man",             critical = false },
  { path = "/usr/man/srm.man",                critical = false },
  { path = "/usr/man/strip.man",              critical = false },
  { path = "/usr/man/swap.man",               critical = false },
  { path = "/usr/man/vault.man",              critical = false },

  -- ── Language catalogs (kernel.i18n DATA files) ───────────
  -- Common languages ship in the base image; rarer ones install as
  -- ordinary packages that drop a file here.
  { path = "/usr/lang/ru/actions.lang",       critical = false, group = "i18n" },
  { path = "/usr/lang/ru.lang",               critical = false, group = "i18n" },

  -- ── Self-reference ───────────────────────────────────────
  { path = "/tos/system_manifest.lua",        critical = false, floor = true },
}
