# Repository Workflow

**Version:** v1.23.1

## Purpose

This document defines repository-specific workflow rules, development
guidelines, and tool setup procedures. It provides concrete operational
guidance that extends and, where necessary, overrides `CLAUDE.md`.

For testing procedures and framework details, see `TESTS.md`.

**Precedence:** `WORKFLOW.md` > `CONVENTIONS.md` > `TESTS.md` > `CLAUDE.md`

Repository-specific rules in this document override general principles in
`CLAUDE.md`, and outrank `CONVENTIONS.md` and `TESTS.md` where they conflict.

## Repository Structure

### Core Directories

* **`bin/`** - Executable scripts and utilities
* **`lib/`** - Shared shell libraries (sourced, not executed)
* **`snippets/`** - Reusable code fragments for copy-paste reference (not
  loaded); organized by type (`bash/`, `pre-commit/`). See
  `snippets/README.md`
* **`config/`** - Configuration files organized by tool/application
* **`config/shell-startup/`** - Modular shell initialization files
* **`tests/`** - Test files using BATS framework
* **`docs/`** - Supplementary documentation (minimal, prefer inline)
* **`.github/`** - GitHub Actions workflows and templates

### Special Files

* **`shell-startup`** - Main shell initialization orchestrator
* **`shell-startup.md5`** - Blessed checksum of `shell-startup`, used by the
  `shell-startup-guard` skill to detect out-of-band changes (see
  *Shell-startup integrity guard*)
* **`ps-startup.ps1`** - PowerShell initialization for Windows
* **`CLAUDE.md`** - AI agent behavior specification
* **`WORKFLOW.md`** - This file
* **`TESTS.md`** - Testing framework and strategy

## Development Workflow

### Documentation Philosophy

**Principle:** Documentation lives WITH code

1. **Individual files document themselves**
   * Scripts in `bin/`: Usage documentation in comments or `--help` output
   * Modular configs in `config/shell-startup/`: Inline comments
   * Configuration directories: `README.md` or inline documentation
   * Libraries in `lib/`: Docstrings and inline comments

2. **`README.md` (root): Minimal setup + navigation only**
   * How to set up new instance
   * Where to find specific documentation
   * High-level overview
   * Navigation pointers

3. **`docs/` directory: Minimize or eliminate**
   * Move documentation inline when possible
   * Keep only overviews or cross-cutting concerns
   * Avoid duplicating information available elsewhere

### XDG Base Directory Compliance

This repository follows XDG Base Directory specifications:

* **`$XDG_CONFIG_HOME`** (default: `~/.config`) - Configuration files
* **`$XDG_DATA_HOME`** (default: `~/.local/share`) - Data files
* **`$XDG_CACHE_HOME`** (default: `~/.cache`) - Cache files
* **`$XDG_STATE_HOME`** (default: `~/.local/state`) - State files

When creating new configurations or modifying existing ones, agents MUST:

* Use XDG variables when supported by the tool
* Document XDG paths in tool-specific READMEs
* Provide fallbacks for tools that don't support XDG

### Pre-commit Workflow

**Policy:** See the dotagents repo's `rules/pre-commit.md` for complete
rules.

**Quick reference:**

* **Default mode: Check-only** (`.pre-commit-config.yaml`)
  * Runs on git commit
  * Blocks commit on failures
  * Read-only checks, no modifications

* **Fix mode: Auto-fix** (`.pre-commit-config-fix.yaml`)
  * Run manually: `pre-commit run --config .pre-commit-config-fix.yaml --all-files`
  * Modifies files to fix issues
  * Use before committing or to clean up repository

**Phased implementation:**

1. **Phase 1 (Core):** shellcheck, yamllint, markdownlint, trailing-whitespace
2. **Phase 2 (Security):** gitleaks, detect-private-key
3. **Phase 3 (Language):** Python, Perl, Rust hooks
4. **Phase 4 (Docs):** Vale (prose; chosen over proselint — see
   #385 - Pre-commit Phase 4), additional documentation linting

Agents MUST complete each phase before implementing the next. GitHub Actions
CI workflows MUST NOT include hooks from a phase until that phase is complete
in the pre-commit configuration.

### Testing Workflow

**Framework:** BATS (Bash Automated Testing System)

**See `TESTS.md` for this repo's testing strategy, and the global
the dotagents repo's `rules/bats.md` for bats conventions.**

**Quick reference:**

* Run the gating suite: `bats tests/shell/test_*.bats`
* Run everything present: `bats tests/shell/`
* Run a specific file: `bats tests/shell/test_<name>.bats`
* Regenerate meta tests: `tests/scaffold/build-meta-tests`
* Tests MUST pass before merging to master
* New functionality MUST include tests

### Shell-startup integrity guard

`shell-startup` is what `~/.bash_profile` and `~/.bashrc` symlink to, so any
tool installer that "adds itself to your shell profile" writes **into
`shell-startup`** without going through git or the agent. The grok (xAI) CLI
installer is the known case — its target file is hardcoded to `~/.bashrc` (no
override), so it re-adds its `>>> grok installer >>>` block whenever the
marker is absent. Its PATH + completion lines now live in
`config/shell-startup/grok` instead, but the installer will still
re-pollute `shell-startup` on reinstall.

A committed **`shell-startup.md5`** at the repo root records the blessed
checksum, and the **`shell-startup-guard`** skill
(`.claude/skills/shell-startup-guard/`) detects drift against it. Wiring:

* **Run the guard during push-pr's first half** (Step 1, before commit) and
  again at **merge-finalization** (Step 4.5) — invoke the
  `shell-startup-guard` skill, which on drift shows the diff since the last
  blessed state and offers approve / restore / relocate / defer.
* **The agent's own edits stay blessed automatically.** The global
  `md5-guard.py` `PostToolUse` hook regenerates `shell-startup.md5`
  whenever the agent edits `shell-startup` through Edit/Write — so only
  *un-managed* changes leave the checksum stale. **Always stage
  `shell-startup` and `shell-startup.md5` together** in the same commit;
  if you ever edit `shell-startup` outside the tools, run the skill's
  `bless` step.

### Git Workflow

**Branch strategy:**

* **`master`** - Main branch, stable code
* Feature branches: `feature/<name>`
* Bugfix branches: `bugfix/<name>`
* Documentation: `docs/<name>`

**Pull requests:**

* Must pass all CI checks
* Pre-commit hooks must pass
* Tests must pass
* At least one review for significant changes

**Enforced branch protection (`master`):**

`master` is protected by a GitHub ruleset (`protect-master-solo.json` in
`../private_dotfiles/github-rulesets/`, enforcement active). It is **not**
advisory — the remote enforces it:

* **Direct pushes to `master` are rejected** — all changes land via PR.
* **Squash is the only allowed merge method.**
* **`bats`, `meta`, `perl`, `perl-compile`, and `pre-commit` must be green**
  to merge (required status checks). `perl-compile` builds a real pinned Perl
  in CI, but only when a PR touches the perl toolchain — it exits early-green
  otherwise (see `.github/workflows/tests.yml`).
* Deletion and force-push of `master` are blocked; unresolved review threads
  block merge; stale reviews are dismissed on push.
* No bypass actors — even the owner goes through a PR.
* A local `no-commit-to-branch` pre-commit hook also blocks a direct commit
  to `master` at commit time (early guard; the server ruleset is what
  actually enforces it). See the dotagents repo's `summoned/git.md`.
* The global `branch-protection.py` `PreToolUse` hook blocks an agent
  `Edit`/`Write`/`MultiEdit` while `master` is checked out — the earliest
  guard, at edit time (it allows plan files and gitignored, untracked files —
  local-only state that can't be committed). It derives the protected branch
  from the `no-commit-to-branch` args above, so this repo activates it
  automatically. See the dotagents repo's `summoned/git.md` *Protecting the
  Default Branch*.

To change the ruleset, edit the JSON and re-apply. A plain `gh` uses the
stored OAuth credential, which has the admin rights this needs — the old
`GH_TOKEN= GITHUB_TOKEN=` prefix is gone because nothing exports those any
more (see *GitHub credentials* below):

```bash
gh api repos/harleypig/dotfiles/rulesets/17364459 \
  --method PUT --input ../private_dotfiles/github-rulesets/protect-master-solo.json
```

**GitHub credentials:**

A single ambient PAT could not reach an org that owns its own resources, so
`GH_TOKEN` is no longer exported. Instead:

* **`gh …`** uses gh's own stored OAuth credential
  (`config/gh/hosts.yml`) — the broadest reach on the personal account.
* **`ghx <scope> …`** (`bin/ghx`) runs the same command under that scope's
  token from `../private_dotfiles/github/tokens/<scope>`. The token directory
  *is* the registry: a scope exists when its file does, a symlink is a short
  alias, and an empty file declares a scope that defers to the stored
  credential. `ghx --list` shows what is configured.
* The first non-dash argument decides: a gh command (or none) passes
  straight through untouched; anything else is the scope.

See `../private_dotfiles/github/README.md` for minting each token — in
particular that an org scope needs a **fine-grained PAT with the org as
resource owner**, which may require org-owner approval.

**Linode credentials:**

`bin/linx` is the same wrapper for `linode-cli`, reading
`../private_dotfiles/linode/tokens/<scope>` and running the command with that
token in `LINODE_CLI_TOKEN`. Same registry-is-the-directory rule, same
dispatch (a linode-cli command passes through; anything else is the scope),
same `--list` / `--expiry` / `--rotate` / `--refresh`.

Three differences follow from what the Linode side offers, all handled inside
`linx` — see its header comment:

* linode-cli names its commands only via `linode-cli commands`, not on an
  unknown command, so the keyword probe reads that table.
* linode-cli **does** have global options that take a value (`--format`,
  `--as-user`, …), which `gh` does not, so `linx` learns them from
  linode-cli's own usage line and skips their values when looking for the
  scope.
* The Linode API cannot say which token authenticated a request, so
  `--expiry` matches the stored token against the leading characters
  `/profile/tokens` returns for each. That needs `profile:read_only` on the
  token; one without it is reported as unreadable, not as an error.

An empty scope file means "use whatever user `linode-cli` itself is
configured with" — and clears any ambient `LINODE_CLI_TOKEN`, which would
otherwise override that config.

**`config/linode-cli` holds no credential.** It is a per-user file (not on the
`config/` allowlist, so it is never committed), reduced to a `default-user`
line and an empty section. That is deliberate: linode-cli runs its
**interactive setup wizard** whenever it finds neither a configured user nor a
token, which hangs any non-interactive call — so the file exists purely to
suppress that. Every credential comes from a `linx` scope instead.
Consequently `linx <command>` with **no** scope gets a clean `401` on an
authenticated call rather than a wizard, while unauthenticated calls
(`regions list`) just work. Name a scope whenever the call must reach an
account.

**`LINODE_TOKEN` is a separate variable, loaded per repo — not ambient.**
It is what the **Terraform** Linode provider reads (forwarded into the
container by `bin/docker_wrapper`), where `LINODE_CLI_TOKEN` is what
`linode-cli` reads. They are not interchangeable.

It is no longer exported at login. Its value selects an entire Linode
**account**, so an ambient one meant terraform in a customer's repo
authenticated as the *personal* account — the same class of problem that
retired `GH_TOKEN`. Each terraform repo instead loads it in its own sourced
`bin/set_env`, binding that repo to the right scope under
`private_dotfiles/linode/tokens/`:

```bash
. bin/set_env        # from the repo root, before any terraform/packer work
```

The infrastructure code stays agnostic — it only knows the variable. CI and
other developers supply the same variable their own way; `set_env` is just the
workstation's way. `bin/docker_wrapper` forwards `LINODE_TOKEN` only when it
is set, so a shell that never sourced `set_env` simply has no Linode
credential, which is the intent.

Standardising `set_env` across terraform repos is
[dotagents#229](https://github.com/harleypig/dotagents/issues/229).

**Auto-merge (`auto-merge: enabled`):**

Because the guardrails above are strong — the server-side ruleset requires a
PR with `bats` / `meta` / `perl` / `pre-commit` green, blocks direct pushes
and force-push, and admits no bypass actors — a manual "ask before merge" gate
adds no safety here. This repo therefore opts in: the `auto-merge: enabled`
sentinel in the heading above tells the **push-pr** skill (Step 5) that
invoking it is consent through the **whole** flow. Once CI is green and the
merge-time finalization below (Step 4.5) is done, push-pr merges on its own —
no separate "merge it" needed. push-pr reads this sentinel **from `master`**
(the policy already in effect), not the working tree, so the PR that
*introduces* the sentinel still merges manually — auto-merge applies from the
**next** PR. The merge still goes through `gh pr merge --squash`, which the
ruleset gates (squash-only, required checks); the opt-in skips the prompt,
**never** the checks. To revert to a manual merge gate, delete this
sentinel. See the dotagents repo's `skills/push-pr/SKILL.md` Step 5 and
`summoned/gh.md`.

**Merge-time finalization (`merge-finalization: enforce`):**

This repo opts in to the merge-time documentation finalization (push-pr
Step 4.5). The `merge-finalization: enforce` sentinel in the heading above
activates the `PreToolUse` hook (`~/.claude/hooks/merge-finalization.py`),
which **blocks** a `gh pr merge` while any completed
`- [x]` items remain in the repo's planning docs. Work is tracked as GitHub
issues (*TODO Routing*), so this repo carries no planning doc: the hook skips
a missing one, finds nothing to prune, and does not block.
See the dotagents repo's `skills/push-pr/SKILL.md` and `summoned/git.md`.

The agent-config planning backlog now lives in the **dotagents** repo (it was
extracted there with `config/claude`), so no extra `merge-finalization-docs`
are declared here.

**Team-managed (`team-managed: enabled`):**

This repo is run under the team-of-roles model: the main-thread session is the
**Project-Manager seat** and dispatches substantive edits — `bin/`, `lib/`,
`config/`, `shell-startup`, tests, docs — to the owning role-subagent rather
than authoring them directly. The `team-managed-delegation.py` `PreToolUse`
hook (the dotagents repo's `rules/team-managed-delegation.md`) backstops this
as a **nudge**: an advisory reminder that still allows the edit. Subagents
edit freely; config / CI / lockfiles, plan files, agent memory, and untracked
scratch are exempt.

Unlike `auto-merge`, this sentinel is read from the **working tree** (a nudge
is neither outward nor irreversible), so it takes effect as soon as it lands
on `master` and the checkout is updated.

Two things to know about how it behaves in practice:

* **It is advisory, and an explicit session instruction outranks it.** A
  session told not to spawn subagents will author directly and the nudge will
  fire on every substantive edit without changing the outcome. That is the
  hook working as designed, not a fault — but it means enabling the sentinel
  does not by itself guarantee delegation.
* **The shell is this machine's live environment.** A broken `shell-startup`
  or `bin/` script is felt immediately, so a dispatched subagent's work still
  wants the same review a direct edit would get. The sentinel changes who
  writes, not whether it is checked.

**Autonomous task resolution (`resolve-task: autonomous`):**

The **resolve-task** skill may skip its present-and-ask gate before applying
edits. It does **not** skip any guardrail: it auto-proceeds only when the
disposition is *do-now*, the task-type is *trivial or small*, a bug was
reproduced (or a feature's approach is clear) with no dead end or clarifying
question, `qa-check` passes, and CI is green (`ci-watch` exit **0** — never on
1, and it stops on 2 or warnings). Any failure, non-trivial verdict, or
ambiguity falls back to the gated path: stop and ask. There is no
queue-draining loop.

**Batches: one unit of work → one PR.** A PR may close several issues and
still proceed without the ask, but only when every member would have run
autonomously on its own: each is *do-now*, *trivial or small*, a reproduced
bug or a clear approach with no dead end or clarifying question, and touches
nothing in `shell-startup`, `config/shell-startup/` or `lib/`; `qa-check`
passes on each member's change; and CI is green on the PR as above. A member
that fails any of these leaves the batch and is asked about on its own, and
the rest proceed. A batch is still one PR composed up front, not a loop that
drains the queue (operator, 2026-11-14, #700 - batch autonomy).

Merge autonomy remains push-pr's, via `auto-merge: enabled` above; a
zero-touch resolve needs **both** sentinels, and this repo has both. Every
push-pr
guardrail still applies — the ruleset-obeying `gh pr merge --squash`, the five
required checks, and the `merge-finalization.py` hook.

Read from the **default branch**, not the working tree — so the PR that
*introduces* this line cannot autonomize itself, and it takes effect from the
next task onward. That is the opposite of `team-managed` above, deliberately:
skipping an approval gate is consequential in a way a nudge is not.

**Judged trivial by the agent, and that is the residual risk.** The required
checks are strong, but "trivial" is the agent's call and this repo *is* the
live shell environment. Two changes in the session that added this sentinel
looked trivial and were not — removing a stale `config/linode-cli` regressed
the no-scope `linx` path into an interactive wizard, and relocating a token
turned a backup into a phantom credential scope. Both were caught by
verification, not by CI. Prefer the gated path for anything touching
`shell-startup`, `config/shell-startup/`, or `lib/`.

### TODO Routing

**`tracker: github`**

Captured follow-ups are filed as GitHub issues, not appended to a planning
file — the tracker sentinel (the dotagents repo's `rules/todo.md`), read from
the working tree.

This repo tracks its work as **GitHub issues** in
[harleypig/dotfiles](https://github.com/harleypig/dotfiles/issues): `bin/`,
`lib/`, `config/`, shell-startup, tests, CI, packaging, the OS/$HOME setup.
There is no planning file, and none should be created.

When capturing a follow-up, decide where it belongs before filing it:

* **Dotfiles work** → an issue here, reconciled against the open issues and
  labelled per the **github-issues** skill.
* **Claude-agent-config work** (rules, skills, hooks, the agent-config docs,
  plugin/MCP setup) → an issue in the **dotagents** repo, which owns that
  config. From a session here, file it with `~/.claude/bin/dotagents-capture`
  — capture only, left untriaged for dotagents to judge (the dotagents repo's
  `rules/todo.md`).
* **Other cross-repo work** — a follow-up that belongs to a **different repo
  than the one you're in**, such as a global-config change spawning a
  per-repo evaluation for pigify / scripturestudy-app → an issue in the
  **target repo**, filed there directly. It is not parked in this repo.

A deferred "not now" item is not an issue: it is an `ICEBOX:` note at the
nearest code, or an entry in [`audit/ICEBOX.md`](../audit/ICEBOX.md) where
no code anchors it.

### Repo-local labels

The label taxonomy is the dotagents repo's `summoned/labels.md`. This repo
also uses the labels below, which that taxonomy does not declare. Apply them
alongside the taxonomy's labels, never instead of them.

| Label | Meaning |
|-------|---------|
| `configuration` | Tool, shell-startup or machine setup: `config/`, `shell-startup`, provisioning, per-machine migrations |
| `ci` | CI and gating: GitHub Actions workflows, pre-commit phases, the pinned tool images |
| `tests` | The test suite and its support: bats setup, the meta-test builder, the lint helpers under `tests/lint/` |
| `code` | A change to product code in `bin/` or `lib/`, or to the code-quality bar applied to it |
| `option parsing` | Command-line option parsing (so far only the `parse_params` library) |
| `python` | Python code or dependencies; Dependabot applies it to its pip updates under `config/pypoetry` |
| `docker` | Docker images and their pins: `bin/docker_wrapper` and its pinned tool images, `config/docker/`, the test harness images; Dependabot applies it to its docker updates |
| `external agent` | A pull request opened by an external coding agent rather than by a session of this team; applied to the PRs that agent opens from its own branches |
| `patch` | A Dependabot pull request whose version bump is a patch release |

**Keep this section's heading as it is.** The github-issues skill's label
sweep reads this table as the declaration only under a heading named
`Repo-local labels`, so renaming it makes every label above report as
*live, not declared*.

## Tool Setup Procedures

### Prerequisites

Required tools for development:

* `bash` (4.0+)
* `git` (2.0+)
* `bats-core` (for testing)
* `bats-support`, `bats-assert` and `bats-file` (bats helper libraries) —
  separate apt packages from `bats-core`. `load_bats_libs` in
  `tests/helpers/common.bash` expects them under `/usr/lib/bats` (the
  `BATS_LIB_PATH` default), so with `bats-core` alone the suite cannot run
* `pre-commit` (for pre-commit hooks)

Optional but recommended:

* `shellcheck` (shell script linting)
* `shfmt` (shell script formatting)
* `yamllint` (YAML linting)
* `markdownlint-cli` (Markdown linting)

### Initial Setup

1. Clone repository:

   ```bash
   git clone <repo-url> ~/dotfiles
   ```

2. Install pre-commit:

   ```bash
   pip install pre-commit
   # or
   brew install pre-commit
   ```

3. Install pre-commit hooks:

   ```bash
   cd ~/dotfiles
   pre-commit install
   ```

4. Run tests to verify:

   ```bash
   bats tests/shell/
   ```

5. Follow setup instructions in root `README.md`

### Perl QA toolchain (perlbrew via vmgr)

The Perl QA tools that run **locally** — `perltidy` (Perl::Tidy), `perlcritic`
(Perl::Critic), and the coverage/POD test modules — are installed into a
pinned, perlbrew-managed Perl by `bin/vmgr`, so every machine has the same
Perl and module versions. (The commit/CI **gate** does not depend on this — it
runs `perltidy`/`perlcritic` from pinned docker images — so this toolchain is
for local development and running `tests/perl/` under a controlled Perl.)

```bash
vmgr install perl     # install pinned perlbrew, build the pinned Perl, and
                      # cpanm the QA module set into it (compiles Perl from
                      # source — minutes)
vmgr report perl      # show expected (pins) vs. current install + drift
vmgr update perl      # reconcile an existing install after bumping a pin
```

The pins live in [`config/vmgr/perl`](../config/vmgr/perl) (perlbrew release,
Perl version, and the cpanm module list); bump them there. `vmgr install perl`
does **not** touch a pre-existing system-perl + local::lib setup until it
completes — `config/shell-startup/perl` prefers the vmgr-managed perlbrew only
once it is present, and otherwise leaves the existing Perl environment alone.

**The perl gates need a ghcr login.** The pre-commit `perltidy` and
`perlcritic` hooks (and the `bin/perltidy` / `bin/perlcritic` docker wrappers)
pull the one pinned, **private** combined `ghcr.io/harleypig/perl-tools` image
built by
[`publish-tool-images.yml`](../.github/workflows/publish-tool-images.yml). So a
one-time `docker login ghcr.io -u <you>` with a `read:packages` token is
required for those hooks to run locally; CI logs in with the workflow token.
The image is `config/docker/perl-tools/Dockerfile` built with both modules in
its `MODULES` build-arg, and has no entrypoint — each caller names the tool.
Bumping a pinned module version is a SYNC — the module version in the
`perl-tools` entry of the publish-workflow matrix, then, once it publishes,
both `bin/docker_wrapper` `image[perltidy]` and `image[perlcritic]` and the
tag+digest in the pre-commit config(s) (perlcritic has a check hook only;
perltidy has both check and fix). The image tag is not edited by hand: the
publish run picks the next patch tag in the entry's `series` and writes the
new tag@digest to its job summary, which is what you re-pin to (#737).

## Agent-Specific Overrides

### Pre-commit

* MUST follow phased implementation strategy.
* MUST ensure CI workflows match pre-commit configuration.
* MUST NOT advance to next phase until current phase is complete.
* MUST document each new hook with a comment at its entry in the pre-commit
  config(s), and in `.claude/QA.md`.

## Integration Points

### External Services

Currently integrated:

* **GitHub Actions:** CI/CD workflows in `.github/workflows/`

### Environment Variables

Key environment variables used:

* `$DOTFILES` - Path to this repository
* `$XDG_CONFIG_HOME` - XDG config directory
* `$XDG_DATA_HOME` - XDG data directory
* `$XDG_CACHE_HOME` - XDG cache directory
* `$XDG_STATE_HOME` - XDG state directory

See individual tool configurations for additional variables.

## Maintenance

### Regular Tasks

* Review open issues and close them as tasks are completed
* Update documentation when code changes
* Run `pre-commit run --all-files` periodically
* Review and address TODO/FIXME/XXX comments in code
* Keep git completion files updated (check upstream)

### Versioning

Each of these carries its own `**Version:**` line near the top:

* `WORKFLOW.md` (this file), `CONVENTIONS.md`, `TESTS.md` and `QA.md`
* The repo-local skill, `.claude/skills/shell-startup-guard/SKILL.md`

`.claude/CLAUDE.md` is unversioned: it only `@`-imports `WORKFLOW.md`,
`CONVENTIONS.md` and `TESTS.md`.

Update version numbers when making significant changes to these files.

## Questions and Issues

* For general usage questions, see root `README.md`
* For agent behavior questions, see `CLAUDE.md`
* For testing questions, see `TESTS.md`
* For bug reports or feature requests, open a GitHub issue
