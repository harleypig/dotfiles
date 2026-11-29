<!-- BEGIN GENERATED CI DESCRIPTION -->

This section is generated from the workflow files in `.github/workflows/`. Do not edit between the two marker lines: a change here is refused the next time it is regenerated. Anything outside the markers is kept as written.

## What CI does

- On a schedule, every Monday, at 14:40 UTC (`40 14 * * 1`) →
  - the "docs-links / links" check runs
  - the "docs-links / track" check runs (after "links" finishes; only when its condition holds)
- When someone starts the `docs-links` workflow by hand →
  - the "docs-links / links" check runs
  - the "docs-links / track" check runs (after "links" finishes; only when its condition holds)
- When a pull request is opened, updated with new commits or reopened, and it changes files matching `.github/workflows/docs-links.yml` →
  - the "docs-links / links" check runs
  - the "docs-links / track" check runs (after "links" finishes; only when its condition holds)
- When another workflow calls `publish-tool-images` →
  - the "publish-tool-images / publish" check runs
- When a `branch_protection_rule` event happens →
  - the "scorecard / Scorecard analysis" check runs
- On a schedule, every Monday, at 14:20 UTC (`20 14 * * 1`) →
  - the "scorecard / Scorecard analysis" check runs
- When commits are pushed to `master` →
  - the "scorecard / Scorecard analysis" check runs
  - the "tests / bats" check runs
  - the "tests / meta" check runs
  - the "tests / perl" check runs
  - the "tests / perl-compile" check runs
  - the "tests / python" check runs
  - the "tests / pester" check runs
  - the "tests / pre-commit" check runs
  - the "tests / json-schema" check runs
- When a pull request is opened, updated with new commits or reopened →
  - the "secret-scan / trufflehog" check runs
  - the "tests / bats" check runs
  - the "tests / meta" check runs
  - the "tests / perl" check runs
  - the "tests / perl-compile" check runs
  - the "tests / python" check runs
  - the "tests / pester" check runs
  - the "tests / pre-commit" check runs
  - the "tests / json-schema" check runs
- When someone starts the `tests` workflow by hand →
  - the "tests / bats" check runs
  - the "tests / meta" check runs
  - the "tests / perl" check runs
  - the "tests / perl-compile" check runs
  - the "tests / python" check runs
  - the "tests / pester" check runs
  - the "tests / pre-commit" check runs
  - the "tests / json-schema" check runs
- When commits that change files matching `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` or `.github/workflows/tool-images.yml` are pushed to `master` →
  - the "tool-images / verify" check runs (only when its condition holds)
  - the "tool-images / publish" check runs (only when its condition holds)
- When a pull request is opened, updated with new commits or reopened, and it changes files matching `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` or `.github/workflows/tool-images.yml` →
  - the "tool-images / verify" check runs (only when its condition holds)
  - the "tool-images / publish" check runs (only when its condition holds)
- When someone starts the `tool-images` workflow by hand →
  - the "tool-images / verify" check runs (only when its condition holds)
  - the "tool-images / publish" check runs (only when its condition holds)
- On a schedule, every Monday, at 14:50 UTC (`50 14 * * 1`) →
  - the "vendored-check / selftest" check runs (only when its condition holds)
  - the "vendored-check / check" check runs (only when its condition holds)
- When someone starts the `vendored-check` workflow by hand →
  - the "vendored-check / selftest" check runs (only when its condition holds)
  - the "vendored-check / check" check runs (only when its condition holds)
- When a pull request is opened, updated with new commits or reopened, and it changes files matching `.github/workflows/vendored-check.yml` →
  - the "vendored-check / selftest" check runs (only when its condition holds)
  - the "vendored-check / check" check runs (only when its condition holds)

## Details

### docs-links (`docs-links.yml`)

Runs on:

- `schedule`
  - every Monday, at 14:40 UTC (`40 14 * * 1`)
- `workflow_dispatch` — started by hand
- `pull_request`
  - Paths: `.github/workflows/docs-links.yml`

#### links (`links`)

- What it does: links

#### track (`track`)

- What it does: track
- Waits on: `links`
- Runs only when: `always() && github.event_name != 'pull_request' && needs.links.outputs.rc != ''`

### publish-tool-images (`publish-tool-images.yml`)

Runs on:

- `workflow_call`
  - Inputs: `push`

#### publish (`publish`)

- What it does: publish
- Matrix:
  - include: `tool=perl-tools, context=config/docker/perl-tools, modules=Perl::Tidy@20250912 Perl::Critic@1.156, series=1.0`
  - include: `tool=code-tools, context=config/docker/code-tools, modules=, series=0.6`
  - include: `tool=python-tools, context=config/docker/python-tools, modules=, series=1.0`

### scorecard (`scorecard.yml`)

Runs on:

- `branch_protection_rule`
- `schedule`
  - every Monday, at 14:20 UTC (`20 14 * * 1`)
- `push`
  - Branches: `master`

#### Scorecard analysis (`analysis`)

- What it does: Scorecard analysis

### secret-scan (`secret-scan.yml`)

Runs on:

- `pull_request`

#### trufflehog (`trufflehog`)

- What it does: trufflehog

### tests (`tests.yml`)

Runs on:

- `push`
  - Branches: `master`
- `pull_request`
- `workflow_dispatch` — started by hand

#### bats (`bats`)

- What it does: bats

#### meta (`meta`)

- What it does: meta

#### perl (`perl`)

- What it does: perl

#### perl-compile (`perl-compile`)

- What it does: perl-compile

#### python (`python`)

- What it does: python

#### pester (`pester`)

- What it does: pester

#### pre-commit (`pre-commit`)

- What it does: pre-commit

#### json-schema (`json-schema`)

- What it does: json-schema

### tool-images (`tool-images.yml`)

Runs on:

- `push`
  - Branches: `master`
  - Paths: `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` and `.github/workflows/tool-images.yml`
- `pull_request`
  - Paths: `.github/scripts/tool-image-plan`, `config/docker/perl-tools/**`, `config/docker/code-tools/**`, `config/docker/python-tools/**`, `.github/workflows/publish-tool-images.yml` and `.github/workflows/tool-images.yml`
- `workflow_dispatch` — started by hand

#### verify (`verify`)

- What it does: verify
- Runs only when: `github.event_name == 'pull_request' || github.ref != 'refs/heads/master'`
- Calls the reusable workflow `./.github/workflows/publish-tool-images.yml`

#### publish (`publish`)

- What it does: publish
- Runs only when: `github.event_name != 'pull_request' && github.ref == 'refs/heads/master'`
- Calls the reusable workflow `./.github/workflows/publish-tool-images.yml`

### vendored-check (`vendored-check.yml`)

Runs on:

- `schedule`
  - every Monday, at 14:50 UTC (`50 14 * * 1`)
- `workflow_dispatch` — started by hand
- `pull_request`
  - Paths: `.github/workflows/vendored-check.yml`

#### selftest (`selftest`)

- What it does: selftest
- Runs only when: `github.event_name == 'pull_request'`

#### check (`check`)

- What it does: check
- Runs only when: `github.event_name != 'pull_request'`

<!-- END GENERATED CI DESCRIPTION sha256:dcae81b38f75211a -->
