## Security Findings: Work in the Open

Apply picklestack's `principle-work-in-the-open` to security bugs in my projects: size it, then fix it in the open like any other bug. Private reports, advisories, embargoes and "rotate your credentials" are my decision.

**Why:** agents hid or inflated small bugs on mill (2026-12-15) and almanac (2026-12-23). Both projects are small and early.

**How to apply:**

- Quote the project's threat model on a line starting `Threat model:`, in briefs too. If it doesn't state one, say so.
- Someone else's project: follow its reporting policy.
- A leaked real credential: tell me right away.
- The `calm-security-findings` hook catches replies and briefs without that line. Commit messages, PR bodies and release notes rely on this rule.
