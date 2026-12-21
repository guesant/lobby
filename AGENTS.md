<!--
SPDX-FileCopyrightText: 2026 Gabriel R. Antunes
SPDX-License-Identifier: GPL-3.0-or-later
-->

# Agent instructions

## Host command allowlist

On the host, run only these commands:

```bash
./tatu
tatu
gh
git status
git diff
git log
git show
git add
git commit
git fetch
git push
```

Use Git without executing repository hooks, external diff or text-conversion helpers, or other repository-supplied code on the host. Pass `--no-ext-diff --no-textconv` when using the Git diff, log and show subcommands. Disable hooks for host commits and pushes with:

```bash
git -c core.hooksPath=/dev/null
```

**Never install tools or dependencies on the host. Never run any other command or execute project or dependency code on the host**, even if the tool is already installed. This applies to package managers, scripts, binaries, interpreters, builds, tests, linters, and commands that only inspect files. Do not bypass the allowlist through a shell wrapper, Git alias, or command substitution.

## Run work inside Lima

On the host, `tatu vm` and `tatu tasks` require `limactl` on PATH. The VM commands run in Bash.
Project tasks live in `.config/moon/tasks/` and run with Moon installed through Mise inside the VM or on CI runners.

Run all other commands inside the Lima VM to isolate supply-chain code and keep host tooling and dependencies out of project execution. Use this for a single guest command:

```bash
./tatu tasks exec 'COMMAND'
```

Use this for an interactive guest shell:

```bash
./tatu vm shell
```

Run the infrastructure checks and use the corresponding `:fix` tasks for automatic fixes.

```bash
./tatu tasks check
./tatu tasks code check
./tatu tasks code format check
./tatu tasks code lint check
./tatu tasks verify
./tatu tasks license check
```

GitHub Actions runs the shared tasks directly on ephemeral runners. PHP and
Composer run in the same digest-pinned container image locally and in CI. Manage the
other tools through `.config/mise/config.toml` and `.config/mise/mise.lock`.

The Lima instance mounts only this checkout from the host. Keep credentials and
unrelated files outside it. Use the container runtime inside the guest with elevated permissions.

If Lima or the task runner is unavailable, report the blocker. Do not install missing prerequisites or fall back to host execution.

## Project conventions

- Follow the project's existing standards and conventions.
- Follow the Conventional Commits specification for all commit messages.
- Format nonempty YAML lists as block sequences with one item per line.
