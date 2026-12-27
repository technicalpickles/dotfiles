---
# dotfiles-083x
title: Agent sessions can't push or sign commits via the automic-vault ssh agent
status: todo
type: bug
priority: normal
created_at: 2026-10-04T21:19:39Z
updated_at: 2026-10-07T00:43:59Z
---

2026-10-04: from a Claude Code session (home role), \`git push origin hardened-brew\` failed twice with:

    sign_and_send_pubkey: signing failed for ED25519 "~/.ssh/agents/home/id_ed25519" from agent: agent refused operation
    git@github.com: Permission denied (publickey).

The same push from the user's interactive shell succeeded immediately. This started after main 75f640d ("note automic-vault now serves the ssh agent"). Earlier sessions pushed fine through the agent-ssh-relay (ADR 0055).

Unknown: is the refusal deliberate vault policy for agent callers (then document it in CLAUDE.md / ssh/CLAUDE.md and the worktrees rule), or a missing approval/policy for the relay path (then fix it)? No approval prompt was noticed either time.

2026-10-06: commit **signing** (gpg.format=ssh, same `~/.ssh/agents/home/id_ed25519` key) also fails from the agent session, twice in a row: `Couldn't sign message (signer): agent refused operation?` / `fatal: failed to write commit object`. Signing worked from the same session on 2026-10-04 (commit 05dad01), so it's intermittent or policy-dependent rather than a hard block. Interactive shell commits/pushes work.

## Checklist

- [ ] Check automic-vault's ssh-agent policy / logs for the refused requests
- [ ] Decide: allow agent signing (with approval) or document that agents can't push
- [ ] Update CLAUDE.md "sandbox denies outbound SSH" section to match
