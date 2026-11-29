# Quality Assurance

**Version:** v1.11.0

## Purpose

This is the **repo-specific** QA doc for the dotfiles repository: the concrete
tools, commands, and a **per-dimension status** for every dimension in the
global QA pipeline (the dotagents repo's `summoned/qa.md`). `qa.md` owns
the dimensions, their ordering, and the fix/check discipline (generic); this
file records what each dimension *is* here. The **qa-check** skill reads this
doc for the commands.

**Precedence:** `WORKFLOW.md` > `CONVENTIONS.md` > `TESTS.md` > this file >
`CLAUDE.md`. Testing specifics live in `TESTS.md`; pre-commit policy in the
dotagents repo's `rules/pre-commit.md`; this file is the QA map that ties
them to the global dimensions.

## How QA runs here

Two pre-commit configs (see the dotagents repo's `rules/pre-commit.md`):

- **Fix** — `.pre-commit-config-fix.yaml` (auto-fixers; run once as prep):

  ```bash
  pre-commit run --all-files --config .pre-commit-config-fix.yaml
  ```

- **Check** — `.pre-commit-config.yaml` (read-only gate; commit + CI):

  ```bash
  pre-commit run --all-files
  ```

CI (`.github/workflows/tests.yml`) runs on push to `master`, on PRs, and on
manual dispatch: jobs **bats**, **meta**, **perl**, **perl-compile**,
**python**, **pester**, **pre-commit** (plus `tool-images.yml`, which calls
the reusable `publish-tool-images.yml` to build and publish the tool images).
The `master` ruleset requires **bats + meta + perl + perl-compile +
pre-commit** green to merge (squash-only); **pester** is not required.

## Dimension status

Every dimension from `qa.md`, with its status (**Active** / **Planned** +link
/ **Off** +reason / **N/A**):

| # | Dimension | Status | This repo |
|---|-----------|--------|-----------|
| 1 | Format | **Active** | `shfmt`, `yapf`, `isort`, `prettier`, `markdownlint-fix`, trailing-whitespace, end-of-file-fixer, mixed-line-ending `--fix=lf` (fix config). **Line endings** are gated by `forbid-crlf`, a check-only pygrep hook that fails on any CRLF line (mixed-line-ending's own `--fix=no` misses a file that is CRLF throughout). The vendored xdg-ninja mirror (`config/xdg-audit/{programs,json-schema}/`) is exempt and marked `-text` in `.gitattributes`, because it stays byte-identical to upstream — `programs/mintty.json` is CRLF there (#604). |
| 2 | Lint | **Active** | `shellcheck`, `yamllint` (docker-image hook on the pinned public `ghcr.io/harleypig/python-tools` image, which also backs `bin/ansible-lint` — #370), `markdownlint`, `flake8` (with mccabe `C901` at `max-complexity = 10`, `config/flake8` — #496); **Perl** `perltidy` + `perlcritic` (severity 1, set in the curated core-only `config/perl/perlcriticrc`) via pinned public ghcr **docker-image** pre-commit hooks on the combined `ghcr.io/harleypig/perl-tools` image, over `bin/` and over `tests/perl/` `*.t` / `*.pm` (separate `-tests` hooks; the test code is linted against `config/perl/perlcriticrc-tests` — see *Notes*, #647) |
| 3 | Type-check | **Off** | No type checker. `pyright` was removed when `config/claude/hooks` (its only typed surface) was extracted to the dotagents repo; the small remaining first-party Python (`tests/lint/prose_wrap.py`, `tests/python/test_prose_wrap.py`) is not type-checked. Revisit if a substantial typed Python surface returns. |
| 4 | Code smell / complexity | **Active (partial)** | Python: flake8's mccabe `C901` gates cyclomatic complexity above 10 (see Lint). Bash: `shellcheck` catches some; no dedicated bash complexity tool. Acknowledged gap, no tracked owner yet. |
| 5 | Security | **Active (partial)** | Secrets: `gitleaks` + `detect-private-key` (commit-time check) **plus `trufflehog`** — PR-time *verified* scan in CI (`secret-scan.yml`, non-required for now). SCA / supply-chain: Dependabot alerts + version updates (`.github/dependabot.yml`). SAST: `semgrep` via the `security-scan` skill; **Checkmarx evaluated & declined** (commercial, no free tier — disproportionate). **`Snyk` & `CodeFactor` evaluated (2026-06-19) & not formalized** — both are hosted SaaS App checks that fail this repo's *worthwhile-results* bar (`security-scan` §4 escape hatch): no real dependency tree, so Snyk is a near-noise advisory check, and CodeFactor only re-runs ShellCheck/yamllint already gated locally. **Snyk dropped (uninstall the App); CodeFactor kept as a passive, non-required badge.** Supply-chain posture: **OpenSSF Scorecard** (`scorecard.yml`, weekly + on push to `master`), its standing decisions in *Scorecard decisions* below. DAST: **N/A** (no running service). Deeper triage → `security-scan` skill. |
| 6 | Tests | **Active** | `bats tests/shell/test_*.bats` (gate), `prove tests/perl/` (incl. `pod-syntax.t` — Test::Pod), `pytest tests/python` (self-activating), Pester over `tests/powershell/` in the pinned pwsh image (the `pester` CI job, **not** a required check — #590); its Pester version (`PESTER_VERSION` in that job) is **bumped by hand**, because Dependabot has no PowerShell Gallery ecosystem — the job's comment gives the command that lists the newest 5.x, and moving to Pester 6 is a separate decision (#605). **Perl coverage** (Devel::Cover) is a non-gating on-demand report (`TESTS.md`), read rather than gated on — no threshold, by policy. Layout/policy in `TESTS.md`. Suite *quality/coverage* → the **test-review** skill (qa.md dim 6), which `qa-check` composes. |
| 7 | UI/UX & accessibility | **N/A** | Headless dotfiles / CLI — no UI. |
| 8 | End-to-end | **N/A** | No application. Docker integration tests that bring up a real login shell / pwsh profile live under Tests (`TESTS.md`). |
| 9 | Compatibility | **N/A** | No external API / data-format contracts. Cross-shell (bash + PowerShell) and the docker context matrix are exercised under Tests. |
| 10 | Performance & load | **Off** | Not a service. Login-shell startup perf is handled ad hoc, measure-first (resolved — see git log, PRs #59/#60). |
| 11 | Reliability & observability | **N/A** | Not a deployed service. |
| 12 | Build | **N/A** | Nothing compiles / bundles. The test docker harness image is test infra, not a product artifact. |
| 13 | Documentation | **Active** | `markdownlint` (Markdown structure); **`vale`** (prose) — a check-only pre-commit hook running the code-tools image against the repo-local `.vale.ini`: the `proselint` style, baked into the image (no `vale sync`), with `Annotations` / `Typography` / `Needless` off so technical docs stay quiet (#385). Inline-first doc philosophy (`WORKFLOW.md`); no changelog is kept — `CHANGELOG.md` is frozen, git log + PR bodies are the record. **`lychee`** (links) — a check-only pre-commit hook running the code-tools image against the repo-local `lychee.toml`, which sets `offline = true`: relative/internal links and their `#anchor` fragments are checked, external links are reported as Excluded, so a flaky site can never block a commit (#452). The hook reads staged Markdown only; a full pass is `bin/lychee $(git ls-files '*.md')`. In CI, the required `pre-commit` job runs that same offline hook over all files. External links are checked by `.github/workflows/docs-links.yml` (#350): an online lychee pass over every tracked Markdown file, run weekly and on `workflow_dispatch` (and on a PR that edits the workflow itself). It is advisory, not a required check, so a flaky site never reddens a PR; a broken link shows up as a failed scheduled run. A manual external pass is `bin/lychee --offline=false <files>`. |
| 14 | Code review | **Active (solo)** | `master` ruleset requires a PR (no bypass) with review-thread resolution; **0 required approvals** (solo repo) — review is self-review. |
| 15 | CI | **Active** | `tests.yml` jobs bats / meta / perl / perl-compile / python / pester / pre-commit (+ `tool-images.yml` → `publish-tool-images.yml`: PR runs build with `packages: read` only, master runs publish with `packages: write` — #482); required checks **bats + meta + perl + perl-compile + pre-commit** gate merges; `pester` is advisory, since making it required means editing the ruleset, the operator's call (#590). **Workflow lint** — two check-only pre-commit hooks on the code-tools image, gated in CI through the pre-commit job (#482): **`actionlint`** (workflow syntax, expressions, types; runs the image's shellcheck over `run:` scripts) over `.github/workflows/*.y*ml`, and **`zizmor --offline`** (template injection, persisted credentials, excessive permissions, unpinned actions, Dependabot cooldown) over the workflows and `.github/dependabot.yml`. A deliberate finding is suppressed inline with a reason (`# zizmor: ignore[<audit>]`). **`docs/CI.md` freshness** — `ci-doc-fresh`, a check-only local pre-commit hook over `.github/workflows/*.y*ml` and `docs/CI.md`, runs `ci-describe --check` with this repo's customer-store record through `.github/scripts/ci-doc-check` (#746). Both live outside this repository, so the hook **fails** rather than passes where either is missing (`SKIP=ci-doc-fresh` is the explicit bypass), and the CI pre-commit job skips it by id, since CI can reach neither; on a stale file it prints the `--write` command that regenerates it. `perl-compile` builds a real pinned Perl only when a PR touches the perl toolchain (else early-green). Watch via the `push-pr` skill's `ci-watch`. |

## Scorecard decisions

OpenSSF Scorecard (`scorecard.yml`) reports into code scanning. Each class of
finding below is decided, so a re-raised alert of the same class is dismissed
with a pointer here rather than re-argued (#637). A class not listed here is
undecided: triage it, then add it.

**Fixed:**

- **Test-harness base images** (`tests/docker/*/Dockerfile`) pin `debian` by
  tag and digest. Dependabot's docker entry lists every harness directory and
  groups a base refresh into one PR.
- **CI pip installs** (`tests.yml`) install from the hash-pinned pip-compile
  files in `.github/requirements/` with `--require-hashes`, kept current by
  Dependabot's pip entry for that directory.
- **Security policy** — `.github/SECURITY.md` points at GitHub private
  vulnerability reporting.

**Dismissed — won't fix**, with the reason Scorecard cannot see:

- **Tool-image Dockerfiles** (`config/docker/*`: `FROM` lines, and the
  `pip` / `npm` installs) are pinned by version, not digest or hash. Each
  image is published under an **immutable** tag that consumers pin by
  tag@digest, so the published image is the reproducible unit. Any change
  to a build input publishes the next patch tag on its own (#737), so
  digest-pinning the bases would turn every upstream base refresh into a
  new tag plus a re-pin SYNC (`WORKFLOW.md` *Perl QA toolchain*) without
  changing what a consumer runs. Hash-pinning the pip / npm installs would
  need a lockfile inside each image for the same result.
- **`vmgr` installers** (`lib/version-managers/*`) pin each tool by version
  in `config/vmgr/<lang>`. They install onto a workstation (CI runs them
  only inside the throwaway vmgr harness container), and hash-pinning every
  installer script and wheel would double the work of each pin bump for a
  tool whose fallback chain exists to get past firewalled hosts.
- **TokenPermissions** — `tool-images.yml`'s `publish` job holds
  `packages: write` because it pushes to ghcr; the grant is job-scoped and
  that job runs only on `master` (#482). `publish-tool-images.yml` has no
  top-level `permissions:` on purpose: a reusable workflow can only narrow
  its caller's grant, and its two callers differ in exactly that scope.
- **BranchProtection / CodeReview** — one maintainer and no bypass actors:
  required approvals, code-owner review and last-push approval cannot be
  met by a solo repo. The ruleset is the operator's to change.
- **SAST** — Scorecard counts only the SAST tools it recognises on each
  commit. Here `shellcheck`, `perlcritic` and `zizmor` gate every commit
  through pre-commit, and `semgrep` runs on demand (dim 5); adding a
  recognised tool such as CodeQL just for the score is not planned.
- **Fuzzing** — no parser or service surface that fuzzing would exercise;
  the code is shell start-up and small CLIs.
- **CII Best Practices** — a badge programme for distributed projects; a
  personal dotfiles repo has no consumers to signal to.

## Optimization stance

Measure first (`qa.md`): no optimization without a baseline; premature
optimization is itself a smell. The login-shell perf work is the worked
example — each suspect module was profiled directly (non-DEBUG) before any
code changed (see `CHANGELOG.md`).

## Notes

- **Generated changelog: N/A.** This repo keeps no changelog going
  forward — `CHANGELOG.md` is frozen (2026-09-16) and git log + PR bodies
  are the record — so there is no regenerate-and-commit prep action in the
  QA pipeline.
- **Perl QA is Active** — `perltidy` + `perlcritic` gate via pinned public
  ghcr docker-image pre-commit hooks (dim 2), `Test::Pod` + non-gating
  Devel::Cover coverage in the suite (dim 6). Tooling *scope* decisions (what
  was skipped/declined/deferred: Test::Perl::Critic, Test::Pod::Coverage, perl
  SAST, B::Lint, B::Deparse, Perl::Analyzer, a perl-QA skill) are recorded in
  [ADR-0002](../docs/adr/0002-perl-qa-tooling-scope.md). The remaining perl
  work is #362 - combined tool image.
- **Perl test code is linted with recorded relaxations** (#647). The
  `perltidy-check-tests` / `perlcritic-check-tests` hooks (and the
  `perltidy-tests` fixer) cover `tests/perl/*.t` and `tests/perl/lib/*.pm`,
  selected by file name because `identify` does not tag a `.t` file as perl.
  perltidy uses the same `.perltidyrc` as `bin/`. perlcritic uses
  `config/perl/perlcriticrc-tests`: the repo profile at the same severity 1,
  with these policies off or narrowed for test code, each reason written in
  that file:
  - **Asserting on literal output** — the `/x` `/m` `/s` requirements
    (adding `/m` or `/s` by rote changes what an assertion matches),
    escaped metacharacters and complex regexes, empty / noisy quotes,
    interpolation of literals, magic numbers.
  - **Inspecting what a test inspects** — punctuation vars (`$?` `$@` `$!`
    `$/`), backtick capture of CLI output, unchecked eval return
    (`eval { … }; like( $@, … )`), `die` over `croak` in helpers.
  - **Pipe-opened children expected to fail** — `close` is excluded from
    checked syscalls and `RequireCheckedClose` is off: such a close returns
    false exactly when the child exits non-zero, which the tests then read
    from `$?`.
  - **Test structure** — auto-export from test-helper modules, main-body
    complexity, and `skip … if` / `plan skip_all … if` allowed as
    postfix guards.

  Policies that only asked for a tidier spelling were satisfied in the code
  instead. The profile repeats the repo profile's settings (no include in
  Perl::Critic), so a change there is mirrored there.
- This doc must give **every** dimension a status; when a new dimension
  becomes relevant (e.g. a UI is added), update its row rather than leaving
  it silent.
