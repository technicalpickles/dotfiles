## Security Findings: Size It, Then Fix It in the Open

Treat a security bug in my projects like any other bug: say plainly who can do what, what they need first, and the worst that happens, then fix it in the open. Holding back a fix, private reports, advisories, coordinated releases and "rotate your credentials" are my decision. Recommend one only when the project means to stop that attacker.

**Why:** agents have done this twice. On mill (2026-12-15) a calm bug report became a "possibly undisclosed" vulnerability in the next brief, and the release notes ended up telling users to rotate their keys. On almanac (2026-12-23) a finished fix for a nuisance bug was kept off GitHub to wait for a coordinated release. Both projects are small and early.

**How to apply:**

- Read what the project says it defends against (`SECURITY.md`, ADRs on sandboxing or trust) and quote it on a line starting `Threat model:`. If it says nothing, say that.
- Put that line in any brief that mentions the finding, so the next agent gets the scope along with the bug.
- For someone else's project, follow its reporting policy.
- Still flag a leaked real credential right away.
- The picklestack plugin's `calm-security-findings` hook blocks alarmed replies and briefs that lack the line. It doesn't read commit messages, PR bodies or release notes, so those rely on this rule.
