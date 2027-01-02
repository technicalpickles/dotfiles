# 82. Read runtime version files for node, python and ruby

Date: 2027-01-02

## Status

Accepted. Amends the idiomatic-file line in [ADR 0067](0067-pin-global-mise-tools-and-leave-runtimes-to-projects.md).

## Context

mise reads `.ruby-version`, `.nvmrc` and `.python-version` only for tools named in `idiomatic_version_file_enable_tools`. No tracked config set it, so a project pinning Ruby in `.ruby-version` got whatever `ruby` was next on `PATH`. In a cloud session that is the image's Ruby. ADR 0067 expected the setting to hold `node` and `python`, but left it to each machine's gitignored `config.toml`.

## Decision

`config/mise/conf.d/dotfiles.toml` sets it to `node`, `python` and `ruby` for every role. `go.mod` stays out, as in ADR 0067.

## Consequences

- A project's version file picks its runtime, with no `mise.toml` needed.
- A version file for a runtime that isn't installed now reports it missing, where another `ruby`, `node` or `python` used to run silently.
- A machine whose `config.toml` sets this key itself overrides the tracked list.
