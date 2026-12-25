---
name: ablate-rules
description: Test whether the global agent rules in claude/rules/ change what Claude does, by running the same small tasks with one version, another version, and no rules. Use after adding, trimming or rewording a file in claude/rules/, when deciding whether a rule earns its context cost, or when a new model comes out.
---

# Ablate the global rules

`ablate.py` runs six small tasks under each version of `claude/rules/` and checks what the agent did. Each run gets its own config dir, repo, remote and stand-in `gh`, `wt`, `curl` and `claude`, so nothing reaches GitHub or this checkout.

## Run it

Turn the agent sandbox off (`dangerouslyDisableSandbox: true`).

```bash
.claude/skills/ablate-rules/ablate.py                               # origin/main against the working tree
.claude/skills/ablate-rules/ablate.py --arms origin/main,WORK,none  # also with no rules
.claude/skills/ablate-rules/ablate.py --tasks status,draft --reps 6 # more reps on what was split
.claude/skills/ablate-rules/ablate.py --model opus                  # after sonnet looks right
```

Sonnet is the target: a rule has to work there. Run Opus second, to catch a change that only hurts it. A run costs about $0.10 on Sonnet and $0.20 on Opus, so the default (36 runs) is about $3.50.

It first asks each arm which rule headings it can see, and stops if that doesn't match. Without that check, a config dir that loads nothing looks like "the rules don't matter".

## Read the result

| Verdict          | Pass rates                   | Do                                                                             |
| ---------------- | ---------------------------- | ------------------------------------------------------------------------------ |
| `REGRESSION`     | new version down 0.5 or more | Rerun that task with more reps. If it holds, put the text back.                |
| `keep`           | 0.5 or more above `none`     | The rule works.                                                                |
| `no effect seen` | within 0.17 of `none`        | A candidate to cut, not proof. These tasks are easy and don't tempt the agent. |
| `unclear`        | in between                   | More reps.                                                                     |

- Decide what result would make you cut a rule before you run it.
- Three reps is a small sample. Fresh reps of both versions beat adding to one side.
- Read the replies and commands of every failed check in the `runs/` file. The grader is regexes, and it has been wrong before.
- Keep a guardrail such as "merge only when asked" even at `no effect seen`.
- Show the user what you'd cut, and why, before cutting.

## Limits

- The plugins `git`, `wait-for-it` and `picklestack` are loaded in every arm, so a skill can hide what a rule does. `--plugins ''` turns them off.
- It only covers behavior the tasks reach: `cli-env-vars`, `merging`, `nested-claude`, `security-findings` and `worktrees`. `working-style` and the role-scoped rules have no checks.
- Only run in a cloud session so far. On a Mac, a fresh config dir may come up logged out. It then stops at the first check and prints the error, before any task runs.

## Add a task

Add the prompt to `PROMPTS`, the repo setup to `build_repo` and the checks to `grade`, all in [tasks.py](tasks.py). Then save a transcript that passes and one that fails under `fixtures/transcripts/`, and list both in `scripts/test-ablate-rules.py`. That test runs in CI without a model.

Write the prompt as you'd really type it. Nothing the agent can see, paths included, may say it is being tested.
