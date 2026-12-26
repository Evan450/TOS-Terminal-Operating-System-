-- Optional Utilities — Mail (mesh mailbox on the integrated network).
--
-- Stage 5 of the app/network split: the MESH TRANSPORT is part of the base
-- OS now (kernel/net/meshctl.lua — flood + dedup + TTL, store-and-forward
-- retry, end-to-end sealing, TRUSTED-only blind relays), multiplexed by a
-- service name so any service can ride it. Chat rides it in the base image;
-- MAIL is this package: mailbox storage (/var/mail/<user>/inbox.dat),
-- subject/body semantics, the inbox/compose UIs, and the rc.d service that
-- registers the delivery handler at boot.
--
-- Install this on the machines that should HAVE a mailbox. A TOS box
-- without it still relays mail for its trusted neighbours (relaying is the
-- transport's job, and relays can't read the sealed payload anyway) — it
-- just has no inbox of its own.
--
-- FULL-PRIV package (blockfs/cluster precedent): the libraries live in
-- /usr/lib and are loaded by the base shell + rc via the real require, so
-- they may use kernel.net / kernel.fs. The base image keeps only a thin
-- `mail` command stub that pcall-requires this package and prints an
-- install hint when it's absent — exactly how `drive` relates to blockfs.
return {
  -- 1.0.2 — a mailbox over 256 KB came back as "no mail", and the next message
  -- replaced everything in it; on a full disk a delivery emptied the box and
  -- was still acknowledged. What cannot be stored is refused now, so the
  -- sender keeps trying. A box is read and written one mail at a time, so a
  -- 2 MB machine opens any size: with a 292 KB box on the screen, a new mail
  -- stopped the machine. The screens keep the list, 24 KB for that box, and
  -- read a mail's text when it is opened. A box is kept to the newest 200
  -- messages or a sixteenth of the memory (at most 200 KB). A mail that cannot
  -- be deleted says why, where the inbox used to look empty. A mail offered
  -- again after a power cut is acknowledged: it is in the box already.
  -- Marking a mail read no longer drops what arrived since the screen opened
  -- the box, and a trusted machine's hostname is a recipient, as the README
  -- says. (test_mail_box_limits.lua) A reply is addressed to the writer's
  -- machine as well as their name, which on its own was refused every time,
  -- and mail for a name with no account goes to the machine's box, where an
  -- admin finds it, not to a box nobody can open. (test_mail_reply.lua)
  -- Ctrl+C leaves the mailbox, or gives up the message being written; twice,
  -- it ended the session, message and all. A power cut in the first save of a
  -- mailbox left half a mail, which came back as a damaged box.
  -- The tab has a menu of its own, and says on its bottom row how many mails
  -- are unread and being sent, on a TOS whose tabs can. What became of a mail
  -- stands in the tab until the next key, where "Send failed" was gone at once
  -- and the text with it: it is kept, and Write offers it again. A mail can be
  -- written in Russian, or any language, and is folded between its letters.
  --
  name        = "mail",
  version     = "1.0.2",
  kind        = "service",
  category    = "network",
  description = "Mesh email: store-and-forward mailbox, end-to-end sealed, with an inbox tab + CLI TUI.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/mail.lua",      -- service lib: mailbox, send, delivery handler
    "/usr/lib/mailui.lua",    -- CLI-shell full-screen TUI
    "/usr/lib/mailapp.lua",   -- panels tab (the app registry picks it up)
    "/etc/rc.d/mail.lua",     -- boot service: register the mesh handler
  },
  -- No sandboxed command entrypoints: the base `mail` command stub drives
  -- these libraries with the shell's own display + session context.
  commands     = {},
  capabilities = {},
  requires    = {},
  -- The inbox tab is clickable (mailapp handles mouse events) when the
  -- driver is installed; it works fine on the keyboard without it.
  recommends  = { "mouse" },
  -- Receiving mail means accepting flooded envelopes from trusted peers
  -- and writing them to disk — an operator decision, so it starts OFF.
  -- `service start mail` enables it and persists the enable.
  service      = { defaultState = "disabled" },
}
