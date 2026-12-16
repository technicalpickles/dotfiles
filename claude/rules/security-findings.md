## Security Findings: Threat Model First, Then Say It Plainly

Before calling something a vulnerability, or briefing an agent about one, read what the project says it defends against (`SECURITY.md`, ADRs on sandboxing or trust) and quote that line. If the project says nothing, say that.

**Why:** on mill (2026-12-15) a subagent reported a real git bug calmly. The orchestrator's brief relabeled it a possibly undisclosed vulnerability, and each handoff added to it until the release notes told users to rotate their keys. The project's own ADR said it wasn't built for untrusted workloads yet.

**How to apply:**

- Report who can do what, under which precondition, and how you proved it. Then say whether that attacker is in the threat model.
- A brief that mentions a finding carries the threat model line with it, so the next agent inherits the scope along with the bug.
- Secrecy, private advisories and "rotate your credentials" are for an attacker the project means to stop, and they're the user's decision. Recommend one if you think it fits; keep it out of briefs, commit messages and release notes until the user picks it.
- This is about tone and scope. Fix the bug either way, and still flag a leaked real credential right away.
