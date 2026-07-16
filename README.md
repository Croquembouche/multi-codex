# Multi-Codex

Multi-Codex keeps multiple Codex CLI accounts authenticated at the same time.
Credentials remain isolated per account, while local conversations are shared
so Codex can switch accounts and resume the same thread automatically.

## Quick start

```bash
./skills/mcodex/scripts/multi-codex install
eval "$(multi-codex shell-init bash)"

multi-codex add personal
multi-codex add work --device-auth
multi-codex use work
codex
```

The installer places the launcher in `~/.local/bin` and installs the user skill
at `~/.agents/skills/mcodex`. The `codex` shell wrapper launches a small
supervisor around the normal Codex CLI.

Each account needs one initial login. After that, switching reuses its cached
credentials and never logs the other accounts out. Multi-Codex delegates all
authentication to the installed Codex CLI, including browser login, device
authentication, API-key login, and access-token login.

## Switch inside Codex

Invoke the skill with `$mcodex`, or type `/skills` and select `mcodex`:

```text
$mcodex
$mcodex work
$mcodex add client-a --device-auth
```

When `$mcodex work` selects another account, the launcher queues a handoff. At
the end of the current turn it:

1. Reads the current `CODEX_THREAD_ID` supplied by Codex.
2. Lets the turn and transcript finish writing.
3. Replaces the current Codex process.
4. Runs `codex resume <thread-id>` with the selected account.

The terminal briefly redraws, but the same local conversation continues and no
manual exit is needed. This is a restart-and-resume handoff; Codex does not
mutate authentication inside the already-running process.

Automatic handoff is available for sessions launched through `multi-codex` or
the installed `codex` shell wrapper. A session originally launched with
`command codex` must be launched or resumed through Multi-Codex once before it
can use automatic switching.

Codex CLI 0.144.5 does not let plugins register arbitrary top-level slash
commands, so a literal `/mcodex` is unavailable. `$mcodex` and the `/skills`
picker are the supported in-CLI interfaces.

## Shared conversations, separate credentials

By default, Multi-Codex stores:

- Account credentials and account-local config/logs under
  `${XDG_DATA_HOME:-$HOME/.local/share}/multi-codex/accounts/<name>`.
- Shared transcripts, archives, shell snapshots, and SQLite thread state under
  `$HOME/.codex`.

This preserves conversations that already exist in the normal Codex home and
makes them visible to every saved account. Existing per-account session folders
from earlier Multi-Codex versions are safely merged into the shared store when
that account is next used.

Override the shared state location with `MULTICODEX_SHARED_HOME`. Override the
manager location with `MULTICODEX_HOME`.

The selected account controls subsequent usage, rate limits, model access,
workspace permissions, and workspace data policy. The transcript itself
remains local. Both SQLite and session files are shared, so parallel Codex
processes can continue using different saved accounts.

## Shell integration

The following command enables the wrapper in the current Bash shell:

```bash
eval "$(multi-codex shell-init bash)"
```

Use `zsh` instead of `bash` for Zsh. Add the same line to a shell startup file
only if you want the wrapper in every new shell; the installer never edits
shell configuration automatically. Use `command codex` to bypass the wrapper.

Without shell integration, launch the selected account explicitly:

```bash
multi-codex run -- -C /path/to/repo
```

Use another account once without changing the selection:

```bash
multi-codex with personal -- exec "review this branch"
```

The supervised launcher reserves Codex's external `notify` command for its
turn-complete handoff callback. Terminal desktop notifications are separate,
but an existing custom external notifier is overridden for supervised runs.

## Reauthenticate or remove an account

Sign an existing label in as a different account without deleting shared
conversation history:

```bash
multi-codex logout personal
multi-codex login personal
```

Delete a saved login:

```bash
multi-codex remove personal
```

The launcher confirms the exact label, runs the official `codex logout`, and
deletes that credential home. Shared conversations remain in
`MULTICODEX_SHARED_HOME`. Switch away from an account before removing it.

Account directories are private, and the manager directory contains a deny-all
`.gitignore`. Multi-Codex never reads or prints `auth.json`. Treat every account
directory as sensitive and never commit it.

Run `multi-codex help` for the complete command interface. Bash and Zsh are
supported.
