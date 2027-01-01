# 82. Shared av-load-from-op tool instead of per-repo load-secrets scripts

Date: 2026-12-31

## Status

Proposed

## Context

Plaintext `.env` secrets are moving into Automic Vault (`av`), which hands them to a command with `av inject`. Each repo needs its values copied in from 1Password once, and again when they rotate.

The first repos to try this each grew their own `scripts/load-secrets`, on pilot branches that haven't merged. They all do the same thing, `op read -n "$ref" | av save --stdin --project-directory=. KEY`, and drift in the parts around it: one hardcodes a map, another derives references from `.env.template` and takes `KEY...` subset args, a third has its own TODO handling. Every new repo copies one and tweaks it, and a fix in one (say, remembering `-n`, because `--stdin` saves exactly what it reads, trailing newline included) doesn't reach the others.

That pipeline also has a bug worth fixing once. Both sides run together, so if `op` fails after printing part of a value, `av` sees a normal end of input and can replace a good secret with half of a new one.

The per-repo part is small: which keys and which references. Everything else is the same.

## Decision

Add one tool, `bin/av-load-from-op`, and have repos hand it their key list instead of carrying a script.

- **Input** is either a map file of `KEY=<op reference>` lines (`--map FILE`, comments allowed) or an existing `.env.template` with `KEY={{ <op reference> }}` lines (`--template FILE`). Repos with a template point at it, so references stay in one place. Plain values in a template are ignored, but a line with an op reference in any other shape (quoted, `export`, two on a line) is an error, because skipping it would look like success.
- **Run from the repo**, or pass `-C DIR`. `av save --project-directory=.` binds a key to the cwd, so this is not optional.
- **Positional `KEY...`** loads a subset. Unknown keys fail before anything loads.
- **`TODO` references** are refused when a key is named, and skipped with a note when loading everything.
- **`--dry-run`** lists what would happen without calling `op` or `av`.
- **Read first, then save.** The whole value is read from `op read -n`, and `av save --stdin` only runs if `op` succeeded and printed something. A failed read leaves what `av` already has alone.
- **Values** sit base64-encoded in an unexported shell variable, so NUL bytes and trailing newlines survive, and reach `av` over a pipe. They never touch disk, arguments, the environment or the terminal. Output is one status line per key.
- **Failures** mean a nonzero exit, though remaining keys still get tried. Keys that saved stay saved, and rerunning with the failed `KEY...` finishes the job. Ctrl-C stops the run.
- **Tests** are `scripts/test-av-load-from-op.sh`, with stub `op` and `av` on PATH. The real tools are never called.

`--missing` (skip keys `av` already has) is left out. Plain `av list` prints Secret Names only, so it can't say whether a name has a value for this project. `av list --json` shows the selected source, but its fields aren't documented. Until someone needs it, name the keys to load.

### Alternatives Considered

1. **Keep per-repo scripts**
   - Pros: each repo is self-contained and works without dotfiles installed.
   - Cons: the drift described above, and every repo re-solves template parsing and TODO handling.
2. **A mise task or shared library each repo sources**
   - Pros: still one implementation.
   - Cons: repos need to know where dotfiles lives. A PATH tool is already how the other helpers in `bin/` are used.

## Consequences

- A repo's secret setup shrinks to a map file or its existing template, plus one command.
- Repos that clone to a machine without dotfiles (CI, containers) can't use it. They weren't going to reach `op` and `av` there either.
- Saving needs an Approval in Automic Vault for each key, so loading a long template means a lot of prompts unless the app is set to do otherwise. The `KEY...` subset is there for that.
- It hasn't been run against the real `op` and `av` yet. The stubs follow `av` 5.2.0 and `op` 2.41.1's help text.
- The per-repo scripts keep working until each repo moves over. Migrating them is separate work.

## Open question

Does `av` replace fnox ([ADR 0032](0032-use-fnox-for-secrets.md)) or sit beside it? This ADR doesn't answer that. It only makes loading into `av` cheap. If `av` replaces fnox for project secrets, 0032 gets superseded for that scope. If they coexist, something should say which kind of secret goes where. Undecided.
