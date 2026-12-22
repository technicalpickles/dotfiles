---
# dotfiles-tsnt
title: Put cloud sessions on the tailnet
status: draft
type: feature
priority: normal
created_at: 2026-12-22T00:00:00Z
updated_at: 2026-12-22T00:00:00Z
---

Let Claude Code cloud sessions on the Dotfiles environment join the tailnet as ephemeral, tagged nodes with narrow per-node access. Paused before the first login so the tailnet policy can be settled first. Full handoff: doc/plans/2026-12-22-tailscale-cloud-sessions-handoff.md.

## Checklist

- [x] Build tailscale/tailscaled in a cloud session (go install via proxy.golang.org)
- [x] Allowlist control and DERP hosts on the Dotfiles environment
- [x] Control plane registration works through the agent proxy
- [ ] Tag and grants in the tailnet policy (tag:cloud-claude)
- [ ] Choose auth path (interactive login vs API-minted ephemeral key)
- [ ] Choose DERP approach (wildcard in Settings vs pinned derpMap)
- [ ] Prove the data path over DERP (woodpecker reachable, picklelab not)
- [ ] bin/tailnet-up and role-gated install
- [ ] ADR and verify skill runtime.md hosts
