-- ai-exec — the operator agent's gate on the cluster Master
-- (cluster/ai-operator-spec-draft.md, built 2026-11-22).
--
-- A language model, reached through the uplink box (ai-uplink), proposes
-- at most one verb per turn from a fixed list; this service decides
-- whether it runs, rate-limits what changes the cluster, holds forget,
-- submit and scram for a person's `ai confirm`, and writes every proposal
-- to `cluster log` with actor=ai. The model never sends code.
--
-- 1.2.0: a service on the Master may ask for a person it knows, as the
-- Foreman (package `foreman`) does: their name goes into the records beside
-- the TOS account, a change needs what that person may do, and a proposal
-- made to them is theirs to allow. `ai` itself works as before.
--
-- 1.1.0: with `guard` set in /etc/ai-exec.cfg the agent may also ask one
-- reactor for a rod level, inside limits written at that reactor
-- (rbmk-control's reactor-guard service). This service renews the level
-- for as long as the agent is on, and says so when the guard goes quiet.
-- A level that puts rods in waits for no rate limit and no open question,
-- and a proposed SCRAM takes the place of another waiting proposal.
-- `ai` stopped with Ctrl+C while it waited left the agent "busy" until the
-- service was started again; the next turn may ask now.
--
-- 1.0.1 — a `jobs` or `managers` listing gives the agent the newest 15 and
--   how many there are, and a turn that does not fit one message leaves
--   something out and says so. A list of 40 jobs stopped every later turn.
--
-- On the Master only, beside cluster-master: the service shares
-- cluster.api with clusterd. It holds NO internet card and needs none.
-- Ships DISABLED: set `uplink` in /etc/ai-exec.cfg, `net trust` the
-- uplink box both ways, then `service start ai-exec`.
return {
  name        = "ai-exec",
  version     = "1.2.0",
  kind        = "service",
  category    = "network",
  description = "Operator agent for the cluster Master: runs a language model's proposals through a fixed verb list, rate limits and a human confirm gate.",
  author      = "Strata Systems",
  files       = {
    "/usr/lib/ai/exec.lua",
    "/usr/lib/ai/guard.lua",                 -- the line to a reactor-guard
    "/usr/bin/ai.lua",
    "/usr/share/ai-templates/sum-squares.lua",
    "/etc/rc.d/ai-exec.lua",
    "/etc/ai-exec.cfg",
  },
  -- The COMMAND's capabilities: everything `ai` does goes through the
  -- service's endpoint, which checks the caller's tier. The service runs
  -- through rc.d with its own authority.
  capabilities = { "ipc:ai-exec" },
  service      = { defaultState = "disabled" },
  requires     = { "cluster-master" },
  conflicts    = { "ai-uplink" },
}
