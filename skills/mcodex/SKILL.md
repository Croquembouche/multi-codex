---
name: mcodex
description: Manage multiple persistent Codex CLI accounts and switch the active account while automatically resuming the same local conversation. Use when the user explicitly invokes $mcodex, selects mcodex through /skills, or asks to add, log in, log out, reauthenticate, list, inspect, select, switch, remove, or run commands with multiple Codex or ChatGPT accounts.
---

# mcodex

Use `scripts/multi-codex` relative to this file. Keep credentials isolated in
one private `CODEX_HOME` per account. Share session transcripts, archives,
shell snapshots, and SQLite thread state through `MULTICODEX_SHARED_HOME`,
which defaults to the user's existing `~/.codex` directory.

Delegate authentication to the installed Codex CLI. Run the official
`codex login`, `codex login status`, and `codex logout` commands inside the
selected credential home. Pass supported login options such as
`--device-auth`, `--with-api-key`, and `--with-access-token` through unchanged.

## Invoke inside Codex

Use `$mcodex` for explicit invocation, or run `/skills` and select `mcodex`.
Codex does not support plugin-defined top-level slash commands, so never claim
that `/mcodex` is registered.

- Treat `add`, `login`, `logout`, `remove`, `use`, `list`, `current`, `status`,
  `run`, `with`, and `home` as subcommands. If the first token is not a
  subcommand, treat `$mcodex NAME` as shorthand for `use NAME`.
- If the user supplies no account name, run `list`. Present the available
  labels and ask which one to select; do not guess.
- If no accounts exist, explain the one-time login requirement and offer
  `add NAME` or `add NAME --device-auth`.
- When `use NAME` reports that a handoff is queued, state that the conversation
  will resume under `NAME`, then end the turn promptly. Do not start more work
  or launch a nested Codex TUI.
- The supervised launcher waits for the current turn to finish, replaces the
  Codex process, and runs `codex resume CODEX_THREAD_ID` with the new account.
  This is an automatic restart-and-resume, not an in-process auth mutation.
- If `use NAME` reports that supervision is not active, explain the one-time
  activation step: launch or resume through `multi-codex` (or the installed
  shell wrapper). Later switches from supervised sessions require no manual
  exit.

## Workflow

1. Inspect without changing state with `list`, `current`, or `status --all`.
2. Add an account with `add NAME`. Explain that each account requires one
   initial browser login; later switching reuses its cached credentials.
3. Select an existing account with `use NAME`. Never use `codex logout` merely
   to switch accounts.
4. Reassign a label with `logout NAME`, then `login NAME`. Keep the shared
   conversation history and the account home's local configuration.
5. Permanently delete a saved login only with `remove NAME`. Confirm the exact
   label and explain that credentials and account-local configuration/logs are
   deleted while shared conversations remain. After confirmation, run
   `remove NAME --yes`.
6. Launch the selected account with `run -- [CODEX_ARGS...]`, or use another
   account once with `with NAME -- [CODEX_ARGS...]`.
7. For normal `codex` syntax outside the TUI, offer the opt-in output from
   `shell-init bash` or `shell-init zsh`. Do not edit shell startup files unless
   the user explicitly asks.

Examples:

```bash
scripts/multi-codex add personal
scripts/multi-codex add work --device-auth
scripts/multi-codex use work
scripts/multi-codex logout personal
scripts/multi-codex remove client-a
scripts/multi-codex run -- -C /path/to/repo
scripts/multi-codex with personal -- exec "review this branch"
scripts/multi-codex status --all
```

Inside Codex, use prompts such as:

```text
$mcodex
$mcodex work
$mcodex add client-a --device-auth
$mcodex remove client-a
```

## Safety

- Never read, print, copy, commit, or transmit an account's `auth.json`.
- Never accept an API key or access token in a command argument. Preserve stdin
  so supported token login flows can consume secrets without echoing them.
- Treat account names as labels, not email addresses. Prefer names such as
  `personal`, `work`, or `client-a`.
- Never invoke the private `_notify` command directly. The supervised launcher
  uses it at the completed-turn boundary.
- Never run `remove` speculatively. Require explicit confirmation of the label
  and deletion, then pass `--yes`; otherwise let the launcher prompt in an
  interactive terminal.
- Tell the user to switch away from an account before removing it. The launcher
  refuses to remove the credential home used by its own parent Codex process,
  but cannot detect every Codex process on the machine.
- Explain that new requests, including resumed context, use the selected
  account's usage limits, permissions, and workspace data policies.
- Ask before running `install`, because its default destinations are
  `~/.local/bin` and `~/.agents/skills`, outside most workspaces.
- Mention that supervised launches reserve Codex's external `notify` command
  for the handoff callback if the user already configured a custom notifier.

## Commands

Run `scripts/multi-codex help` for the complete interface. The main commands
are `add`, `login`, `logout`, `remove`, `use`, `current`, `list`, `status`,
`run`, `with`, `home`, `shell-init`, `install`, and `install-skill`. Use
`MULTICODEX_HOME` only when the user requests a non-default manager location.
Use `MULTICODEX_SHARED_HOME` to override the shared conversation/SQLite home.
Use `MULTICODEX_CODEX_BIN` when Codex cannot be found on `PATH` or a specific
CLI binary is requested.
