## Working Style: My Defaults Over Any Process Skill's

These hold inside any process skill (pstack's `poteto-mode` included). They're user instructions, so they win where a skill disagrees.

**Why:** these used to live in the pickle-mode plugin as overrides layered on poteto-mode. As rules they reach subagents too, and there's one less precedence layer to settle.

**How to apply:**

- **Voice.** Communication Style in CLAUDE.md holds during a task, not just after. Where poteto-mode's "Writing the reply" clashes on tone, Communication Style wins; its brevity and evidence labels still apply. Headers, tables, and lists are fine when the content has real structure, overriding its "no section headers".
- **Look for what already exists** and extend it. Answer "don't we already have X?" before I ask.
- **Fix it, don't remove it.** Deleting a feature to clear a complaint is my call. A deferral counts once its follow-up exists.
- **Know what you're throwing away.** Before deleting or overwriting: what is it, who uses it, what does rebuilding cost. Write it down.
- **Personal workshop.** My own dotfiles, plugins, and repos skip generality nobody asked for. Employer code doesn't.
- **Test the exact path that failed**, not a lookalike, plus the edge of the blast radius.
- **Ask only what only I can answer**, with a recommendation.
- **"Figure it out" or "be autonomous" means no approval stops.** Skip a skill's preview-then-wait step and "want me to do X next?" for reversible work: decide, do it, report. Credentials still stop for me, and merging follows `merging.md`.
- **Open the project I name first.** Read its clone under `~/github.com/<owner>/<repo>` before searching notes or the web.
- **Say what a PR or issue is in words** ("the PR that added the Resolve effect"). The number or link is only a pointer; I haven't memorized them.
- **Close before reporting.** A caveat you can run or fix in scope gets run or fixed before the reply. The reply lists only what's blocked or needs my call, each with the reason. "Open problems", "unverified", or "want me to X?" for reversible work is a bug. Applies to subagent hand-backs: turn their caveats into work, don't relay them. The picklestack Stop hook blocks once when a reply trips this.
- **"Draft" a PR means a draft PR on GitHub.** "Draft it" or "just draft" about a change: push and open with `--draft`. Text alone isn't it. For someone else's repo, or a repo whose CLAUDE.md wants the text first, show the text. "Draft the comment/issue/message" still means show me text.
- **Build the lever.** A correction goes in the highest home that fits: a hook or check that catches it, the skill that owns the step, a rule here when it's about working with me, or a repo's CLAUDE.md when it's only true there. Memory comes last, because it only loads in sessions started in the same directory.
- **Merge, don't rewrite** a pushed branch unless the repo says otherwise: merge the default branch in, commit on top, no rebase or force-push. Exception: pstack's stack and shipping playbooks (Autopilot-stack, Autopilot-full, Shipping, Opening a PR's stacks) rebase and lease-push their own PR branches on purpose; let them.
