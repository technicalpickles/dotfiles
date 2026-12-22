# Handoff: put Claude Code cloud sessions on the tailnet

Date: 2026-12-22
Bean: dotfiles-tsnt (see `.beans/`)
Status: paused before the first login. Josh wants narrow, per-node access settled first.

You are picking this up because you know Josh's tailnet (`tail2023b7.ts.net`): its policy file, tags, `picklelab`, `woodpecker`, `brineworks`. The cloud side is written down here. Your first job is the tailnet side: decide how a cloud session's node is identified and what it may reach. Then finish the test below and build the repo pieces.

## Goal

A Claude Code cloud session on the "Dotfiles" environment can reach chosen tailnet services (start with `woodpecker.tail2023b7.ts.net` and `brineworks.tail2023b7.ts.net`) and nothing else. Each session is its own short-lived node that drops off when the session ends.

## Cloud environment primer

- **What a cloud session is.** Claude Code on the web runs each session in a fresh Linux microVM (Ubuntu, root, full capabilities, `/dev/net/tun` present). The container is thrown away after the session. Nothing survives except what is pushed to git.
- **The environment.** "Dotfiles" (`env_0171dPgSqeMPNa5kmRtXVJhw`, personal) holds three things that live in Josh's Claude account, not in git ([ADR 0077](../adr/0077-cloud-environment-settings-live-outside-git.md)):
  - a **setup script**: `install.sh --yes --role claude-code-remote`, with a `# cache-bust:` first line. It runs once when a container is built and its result is cached. It must not start background processes.
  - a **network allowlist**: exact hostnames only, no wildcards through the agent tools. A wildcard like `*.tailscale.com` can be added by hand in the environment's Settings page.
  - **network secrets**: a secret is injected by the proxy as an HTTP header on requests to one host. The session never sees the value. It cannot carry a Tailscale auth key, because `tailscale up` sends the key inside the control protocol, not as a header.
- **Egress.** All outbound traffic goes through an HTTPS proxy (`HTTPS_PROXY` is set; CA bundle `/root/.ccr/ca-bundle.crt`). Hosts not on the allowlist get `403 ... no rule or network setting allows this host`. No direct UDP. So WireGuard direct paths are impossible, and every tailnet packet rides DERP over 443.
- **Role.** The dotfiles role is `claude-code-remote`, detected from `CLAUDE_CODE_REMOTE=true` (`functions.sh` `dotpickles_detect_role`, ADRs 0040, 0074, 0076). Gate anything tailnet-specific on that role. Use the `dotfiles-roles` skill before editing role-gated config.
- **Changing the environment.** Agents edit it with the `update_environment` tool. Josh approves each change on a card. It takes at most 20 hosts per call.
- **Verifying a change.** Start a child session on the environment and read its checks: the `verify-claude-code-remote` skill (`.claude/skills/verify-claude-code-remote/`). Write any new required hosts into that skill's `references/runtime.md` and into ADR 0077's host list.

## What was tested (2026-12-21, in a Dotfiles cloud session)

| Step                                                                  | Result                                                                                                                                                                                                    |
| --------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Download from `pkgs.tailscale.com`                                    | Refused by the proxy (not allowlisted).                                                                                                                                                                   |
| `go install tailscale.com/cmd/tailscale@latest .../tailscaled@latest` | Works. Go 1.24.7 is preinstalled at `/usr/local/go`, and `proxy.golang.org` is allowed by default. About one minute. Built v1.106.7 (version string shows `-ERR-BuildInfo`, cosmetic, from `go install`). |
| `tailscaled --tun=userspace-networking` before any allowlist change   | Starts. Picks up the proxy on its own (`tshttpproxy: using proxy ...`). `tailscale up` fails at `fetch control key ... 403 Forbidden`.                                                                    |
| Allowlist control + DERP hosts (below), retry                         | **Control plane works through the proxy.** Registration returned an auth URL (`RegisterReq: got response ... authURL=true`). So the ts2021 Noise upgrade survives the proxy.                              |
| Approve the login, check data path over DERP                          | **Not done.** Josh paused here.                                                                                                                                                                           |

The command that got as far as the auth URL:

```bash
tailscaled --tun=userspace-networking --state=mem: --statedir=$DIR \
  --socket=$DIR/sock --socks5-server=localhost:1055 \
  --outbound-http-proxy-listen=localhost:1056 --no-logs-no-support &
tailscale --socket=$DIR/sock up --hostname=claude-cloud-dotfiles
```

- `--state=mem:` makes the node ephemeral: it is removed from the tailnet shortly after it goes offline.
- `--no-logs-no-support` keeps `log.tailscale.com` off the allowlist.
- Harmless log noise: `bootstrapDNS("derp5.tailscale.com", "<ip>") ... Forbidden`. That fallback dials a DERP server by IP, which the proxy refuses. Normal DNS worked, so it doesn't matter.
- That session's container is gone, so the auth URL it printed is dead. No node was authorized. A pending, never-approved node may show in the admin console as `claude-cloud-dotfiles`. Delete it if it does.

## Current allowlist state

Added to the Dotfiles environment on 2026-12-21 and still there:

- `controlplane.tailscale.com`, `login.tailscale.com`
- DERP nodes, taken from the fallback DERP map bundled in v1.106.7 (`net/dnsfallback/dns-fallback-servers.json`): `derp1c/1d/1e`, `derp2d/2e/2f`, `derp3`, `derp4c/4d/4e`, `derp5`, `derp7`, `derp8b/8c/8d`, `derp9/9b/9c`, `derp10`, `derp11`, `derp12/12b/12c` (all `.tailscale.com`)

Gaps:

- That list is a snapshot. It is missing regions above 12 and will drift as Tailscale renames nodes. A session needs its own home DERP and the home DERP of each peer it talks to. If a peer homes on an unlisted region, traffic to it fails quietly. Options: add `*.tailscale.com` in Settings, or pin the tailnet's peers to a few regions with a custom `derpMap` in the policy file and allowlist only those nodes.
- If the plan is dropped, remove these hosts with `update_environment`'s `remove_allowed_hosts`.

## Decisions for you (tailnet side)

1. **Identity.** Recommended: a tag, `tag:cloud-claude`, in `tagOwners`, so cloud nodes never act as Josh's user identity.
2. **Access.** Grants from `tag:cloud-claude` to the services by port only (Woodpecker's port, brineworks' API port). Nothing to `picklelab` until Josh decides. `claude/roles/home.jsonc` treats `picklelab` as production: HVAC and the garage door.
3. **Auth path.** A session needs to join without a long-lived secret stored in plaintext. Candidates, none verified:
   - **Interactive login per session** (tested as far as the URL). No stored secret. Needs Josh to tap a link each session. Tagging needs `--advertise-tags=tag:cloud-claude` and Josh as a tag owner.
   - **Mint an ephemeral key per session through the API.** Store a Tailscale API access token as a network secret for `api.tailscale.com` (Bearer). The proxy injects it, so the session never sees it. At session start, `POST /api/v2/tailnet/-/keys` creates a single-use, ephemeral, preauthorized, tagged key, and `tailscale up --auth-key` uses it. This needs `api.tailscale.com` allowlisted and is the most hands-off. Downside: API access tokens expire (90 days max). An OAuth client with the `auth_keys` scope doesn't expire, but its token exchange sends the client secret in a way a header secret may not cover. Check before choosing.
   - **Plain auth key in an environment variable.** Rejected: environment variables are stored in plaintext on the environment.
4. **DERP.** Wildcard in Settings, or a pinned `derpMap` (see Gaps).

## Proposed repo shape (after the tailnet side is settled)

- **Binaries:** a role-gated install step (only `claude-code-remote`) that runs `go install tailscale.com/cmd/tailscale{,d}@v<pinned>` during the setup script, so the build is cached. Pin the version so the DERP snapshot and binary match.
- **Daemon:** `bin/tailnet-up`, run per session or from a `claude-code-remote` SessionStart hook. Starts `tailscaled` as above, joins with the chosen auth path, waits for `Running`. Must be idempotent: a second run with a running daemon is a no-op.
- **Client access:** userspace networking means apps reach the tailnet through SOCKS5 on `localhost:1055` (MagicDNS names resolve there) or the HTTP proxy on `localhost:1056`. For SSH, a `claude-code-remote`-only fragment under `ssh/config.d/` with `ProxyCommand nc -X 5 -x localhost:1055 %h %p` (check `nc` is present). Kernel TUN (`--tun=tailscale0`) may also work since `/dev/net/tun` exists. Untested, and it would make the routing invisible to the proxy, so prefer userspace.
- **Auto mode:** `claude/roles/claude-code-remote.jsonc` needs `autoMode.environment` entries naming the reachable tailnet hosts, like `home.jsonc` has, so the classifier treats them correctly.
- **Records:** an ADR next to 0076/0077, and the hosts in the verify skill's `references/runtime.md`.

## Next steps

1. Write the tag and grants in the tailnet policy. Pick the auth path and the DERP approach.
2. In a Dotfiles cloud session, rerun the commands above (with `--advertise-tags` or `--auth-key`), approve, then prove the data path:
   - `tailscale status` shows the node and its peers.
   - `curl --socks5-hostname localhost:1055 https://woodpecker.tail2023b7.ts.net/` answers.
   - Something outside the grants (such as `picklelab:22`) fails.
     This answers the one open technical question: whether DERP traffic survives the proxy. The proxy's CA bundle suggests it decrypts TLS. Control already got through, so the guess leans yes.
3. Build the repo pieces, then run the `verify-claude-code-remote` skill on a fresh child session.
