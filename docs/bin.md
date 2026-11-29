# Bin Scripts

**Note:** According to the repository's documentation philosophy (see
`WORKFLOW.md`), scripts should contain inline documentation (usage information,
help text, comments). This file provides a quick reference and categorization.
For detailed usage, run scripts with `--help` or read their inline
documentation.

## Categories

### Core Utilities (Used by Other Scripts)

**ansi**
ANSI color code utilities for terminal output formatting.

**anykey**
Wait for user to press any key to continue. Useful in interactive scripts.

**check-dotfiles**
Verify dotfiles setup and configuration integrity.

**check-dotvim**
Verify the companion dotvim repo is present at `$XDG_DOTVIM`
(default `$PROJECTS_DIR/dotvim`) and that the `~/.vim` / `~/.vimrc` symlinks
point at it; warns/links at login via `config/shell-startup/zzz-check-dotvim`.
`--setup` clones dotvim (with submodules) and creates the links for a fresh
machine.

**cleanpath**
Clean and deduplicate PATH variable entries. Removes duplicate directories
from colon-separated paths.
*Note: Needs work - see TODO comments in file*

**CleanPath.tmp**
Alternative/temporary version of cleanpath. May be obsolete.
*Note: Needs documentation or removal*

**dir-readable**
Check if a directory exists and is readable. Returns appropriate exit codes.

**duration**
Calculate and display time duration between two timestamps or events.

**envsubstitute**
Substitute environment variables into a template given as arguments, or read
from stdin when there are none. Supports `$WORD` / `${WORD}`, and `%WORD%`
with `SUBST_DELIM=%`. It does not open files; redirect one into stdin.

**hr**
Horizontal rule - prints a separator line across the terminal width.

**loadavg**
Display or parse system load average information.

**yesno**
Interactive yes/no prompt utility. Returns 0 for yes, 1 for no.
Handles various input formats (y/n, yes/no, etc.)

### System and Information Utilities

**bash-colors**
Display available bash color codes and formatting options. Useful reference
for terminal color scripting.

**dateh**
Human-readable date formatting utility. Converts or displays dates in friendly
formats.

**findword**
Wordle solver/cheat. Builds a per-position character-class regex from
constraints (`--length`, `--exclude`, `--include`, `--posN`, `--not-posN`),
searches the system dictionary, and ranks matches by vowel richness. Run
`findword --help` for the full flag list.

**lwhich**
Enhanced 'which' that follows symbolic links and shows the actual executable
path.

**show-unicode**
Display Unicode character information and code points. Useful for debugging
character encoding issues.

**showvars**
Display environment variables with formatting. Useful for debugging
environment setup.

**vimwhich**
Open the script found by 'which' command in Vim. Combines `which` + `vim`.

**where**
Locate and display all instances of a command in PATH (like `which -a`).

### Git Utilities

**creds-helper**
Git credentials helper for secure credential management. Used by git
configuration. Reads `~/.netrc` first, then falls back to the personal PAT in
`private_dotfiles/github/tokens/harleypig`.

**ghx**
Run `gh` under a per-scope GitHub credential. `ghx <scope> pr list` uses
`private_dotfiles/github/tokens/<scope>`; `ghx pr list` — a gh command in
first position — passes straight through to plain `gh`. `ghx --list` shows
the configured scopes and `ghx --expiry` reports when each one's token runs
out, flagging any that are close or past. `ghx --rotate <scope>` reads a
replacement from stdin (hidden, never in shell history) and stores it `0600`,
creating the scope if it is new. That directory's `README.md` covers minting
the tokens themselves, which GitHub offers no API for. A scope file holding
only `app:<slug>` is GitHub-App-backed instead of a plain PAT — `ghx`
dispatches those through **gh-app-token**; see
[`docs/github-app-auth.md`](github-app-auth.md).

**gh-app-token**
Mint and cache a GitHub App installation access token. `gh-app-token <slug>`
prints a currently-valid token, minting a fresh one (via a short-lived,
openssl-signed JWT traded for a 1-hour installation token) only when the
cache is empty, corrupt, or within 5 minutes of expiry; otherwise nothing
touches the network. `gh-app-token <slug> --status` reports the cached
token's remaining validity without ever printing the token itself. Reads its
credential inputs from `private_dotfiles/github/apps/<slug>/` — see
[`docs/github-app-auth.md`](github-app-auth.md) for the App
registration walkthrough and the threat model.

**git-all**
Execute git commands across multiple repositories.
*Note: TODO comments indicate this needs updating or refactoring*

**git-branch-clean**
Clean up merged or stale git branches. Interactive cleanup utility.

**git-status**
Enhanced git status with additional information (dirty files, ahead/behind,
etc.).
*Note: TODO indicates adding STASH information*

**migrate-repo**
Copy (`--copy`) or migrate (`--migrate`) a repo under `$PROJECTS_DIR` to
another host over ssh, mirroring its relative path (flat or `customer/repo`)
and its extra remotes. With neither flag it is a dry run: it reports the
preflight checks, remotes, and worktree state and changes nothing. Refuses
to proceed while any worktree is dirty, unpushed, detached, or locked, and
refuses `--migrate` while any local file is not owned by you; `--migrate`
removes the local repo and worktrees only after the remote sync succeeds.

### Formatting and Development Tools

**prettier** *(wrapper)*
Wrapper for prettier code formatter. May set environment or provide defaults.

**shellcheck** *(wrapper)*
Wrapper for shellcheck shell script linter. May provide project-specific
configuration.

**shfmt** *(wrapper)*
Wrapper for shfmt shell script formatter. May provide consistent formatting
options.

**yamllint** *(wrapper)*
Wrapper for yamllint YAML linter. May provide project-specific linting rules.

**perltidyrc-clean**
Clean or validate perltidyrc configuration files.

**gen-package-doc**
Render [`docs/packages.md`](packages.md) from `config/packages/manifest.json`,
the source-of-truth catalog of the standard package set installed *through*
the version managers (pipx/uv). Run with no argument to regenerate the doc in
place, or `--check` to fail (non-zero) when the committed doc has drifted from
the manifest — the latter is wired into the test suite as a sync guard. Edit
the manifest, never the generated doc.

### Application-Specific Utilities

**run-help**
Help system integration, used with readline. Provides context-sensitive help.

**tmux_edit_buffer**
Edit tmux buffer contents in an editor. Used with tmux key bindings.

**tmux_mode_indicator**
Display current tmux mode (copy mode, etc.) in status line or prompt.

### Version / Toolchain Management

**vmgr**
Polyglot version-manager orchestrator. Accepts the standard verbs
`install` / `update` / `remove` / `report` plus **one** language and
(optionally) its managers (e.g. `vmgr install node`, `vmgr install python uv`,
`vmgr install python pipx uv`), or lists what's available (`vmgr list`, or any
action with no language). `report` shows expected
(what vmgr would install / where) vs. current state and flags drift —
suggesting migration but leaving the *how* to you. `vmgr help <language>`
(e.g. `vmgr help node`) prints that language's own help — its verbs, pin
semantics, and install location — while a bare `vmgr help` is the general
usage. Wraps each language's *native* manager (nvm, perlbrew, pipx, uv, …) —
defined as a sourced module in `lib/version-managers/<language>` that
implements one function per standard
verb and manager (`<manager>_install`, `…_update`, `…_remove`, `…_report`) —
rather than adopting an off-the-shelf unified tool; see
[docs/adr/0001-custom-polyglot-version-manager.md](adr/0001-custom-polyglot-version-manager.md)
for the rationale. **One language per invocation;** a multi-manager language
(e.g. python → pipx, uv) lists its managers when named alone so you can pick,
or you select them positionally (`vmgr install python pipx uv`) — `report`/
`help` instead act on all. A language whose managers are mutually exclusive
enforces that within its own module, not the dispatcher. Pinned versions live
in `config/vmgr/<language>`
(e.g. `config/vmgr/node` sets `NVM_PIN` / `NODE_PIN`) — in config, not code —
so they are set in one place and sourceable by anything that needs them. The
pins govern *only* what vmgr installs and sets as the default; the native
manager stays usable directly. `install` and `update` both reconcile the
toolchain to the pins (`install` also clones the manager on a fresh machine;
`update` requires it present) — re-asserting the pinned default, resetting it
even if newer versions were installed through the manager (intentional, so the
default is deterministic). Owns the install/update/remove lifecycle; runtime
lazy-load stays in `config/shell-startup/<language>`. Run `vmgr help` for usage.

### MCP and Integration

**mymcp**
Launcher for local stdio MCP (Model Context Protocol) servers.
`mymcp <server>` starts the named server in the foreground, through `npx`,
`docker run` or a local executable, after reading any API token it needs
from the private api-key store, so the token is never exported into every
shell. Each run logs to `$DOTFILES/.mymcp/`. A disabled or unknown server
exits 2 with a message on stderr. To use a server, register it with the MCP
client once, at the scope its header comment in the script names:
`claude mcp add <name> -- mymcp <server>`. With no argument it exits 2 and
writes a usage line naming the servers it knows to stderr and its log.

## Wrapper Scripts

The following scripts are **wrappers** that provide project-specific
configuration or environment setup for external tools:

- **prettier** - Code formatter
- **shellcheck** - Shell script linter
- **shfmt** - Shell script formatter
- **yamllint** - YAML linter

These wrappers ensure consistent tool behavior across the repository and may:

- Set environment variables
- Provide default configuration
- Integrate with project-specific settings
- Ensure proper tool versions are used

## Usage Patterns

### Common Usage

```bash
# Interactive prompts
yesno "Proceed with operation?"

# Path cleaning
echo "$PATH" | cleanpath

# Finding executables
lwhich python        # Follow symlinks
where python         # Show all instances

# Git operations
git-status           # Enhanced status
git-branch-clean     # Interactive branch cleanup

# Information display
bash-colors          # Show available colors
show-unicode "é"     # Display character info
```

### In Scripts

```bash
#!/usr/bin/env bash
source "$(dirname "$0")/ansi"  # Load color utilities
source "$(dirname "$0")/yesno"  # Load prompt utility

# Use colors
echo "${GREEN}Success${RESET}"

# Use prompts
if yesno "Continue?"; then
  # proceed
fi
```

## Notes

- Scripts with TODO comments may need refactoring or completion
- Wrapper scripts depend on their underlying tools being installed
- Check individual scripts for `--help` options or usage information
- Most scripts return 0 on success, non-zero on failure
- Scripts in `lib/` are for sourcing; scripts in `bin/` are for executing

## Related Documentation

- **[WORKFLOW.md](../.claude/WORKFLOW.md)**: Development guidelines and conventions
- **[TESTS.md](../.claude/TESTS.md)**: How to test scripts
- **Script source**: `bin/` directory

For inline documentation and usage details, read the script source files
directly or run them with `--help` when supported.
