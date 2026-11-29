#!/usr/bin/env bats

# Tests for bin/docker_wrapper dispatch. Tool runs are exercised against a
# `docker` PATH-stub, so no docker daemon is required.

load ../helpers/common

# --separate-stderr (the #512 TF_* warning tests) needs bats 1.5.
bats_require_minimum_version 1.5.0

setup() {
  load_bats_libs
  ROOT="$(dotfiles_root)"
  STUB="$(make_stub_dir)"
  # The wrappers mount the enclosing git checkout; keep any repository above
  # the bats temp dir from becoming that checkout.
  export GIT_CEILING_DIRECTORIES
  GIT_CEILING_DIRECTORIES=$(dirname "$(realpath "$BATS_TEST_TMPDIR")")
}

teardown() {
  rm -rf "$STUB"
}

@test "an unregistered tool name is rejected with exit 2" {
  ln -s "$ROOT/bin/docker_wrapper" "$STUB/bogustool"
  run "$STUB/bogustool"
  assert_failure 2
  assert_output --partial "unknown tool 'bogustool'"
}

@test "running docker_wrapper directly (not via a tool symlink) is rejected" {
  run "$ROOT/bin/docker_wrapper"
  assert_failure 2
  assert_output --partial "unknown tool 'docker_wrapper'"
}

@test "a host-gated tool refuses on a non-beaker host" {
  [[ "$(hostname -s)" == beaker ]] && skip "on beaker, the gate would pass"
  run "$ROOT/bin/ollama"
  assert_failure 1
  assert_output --partial "refusing to run"
}

@test "shfmt dispatch assembles the expected docker run command" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '#!/usr/bin/env bash\necho hi\n' > script.sh

  run env "PATH=$STUB:$PATH" "$ROOT/bin/shfmt" -d script.sh
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run"
  assert_output --partial "--rm"
  assert_output --partial "--workdir /mnt"
  # code-tools has no ENTRYPOINT, so the tool is named after the image.
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "shfmt -d script.sh"
}

# Version-sync: after ADR-0006 shfmt/shellcheck run from the code-tools image
# (the wrapper AND the pre-commit hooks reference the SAME image, so they can't
# drift), and the tool VERSION lives in ONE place — the code-tools Dockerfile
# FROM tag. The CI meta suite still installs a pinned binary, so its
# SHFMT_VER/SC_VER must stay in step with the Dockerfile.
@test "the shfmt version matches across the code-tools Dockerfile and the CI meta gate" {
  local df ci
  df=$(grep -oE 'FROM mvdan/shfmt:v[0-9.]+' \
    "$ROOT/config/docker/code-tools/Dockerfile" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+')
  ci=$(grep -oE 'SHFMT_VER=v[0-9]+\.[0-9]+\.[0-9]+' \
    "$ROOT/.github/workflows/tests.yml" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+')

  [ -n "$df" ] && [ -n "$ci" ]
  assert_equal "$df" "$ci"
}

@test "the shellcheck version matches across the code-tools Dockerfile and the CI meta gate" {
  local df ci
  df=$(grep -oE 'FROM koalaman/shellcheck:v[0-9.]+' \
    "$ROOT/config/docker/code-tools/Dockerfile" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+')
  ci=$(grep -oE 'SC_VER=v[0-9]+\.[0-9]+\.[0-9]+' \
    "$ROOT/.github/workflows/tests.yml" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+')

  [ -n "$df" ] && [ -n "$ci" ]
  assert_equal "$df" "$ci"
}

@test "every code-tools consumer references one identical image ref" {
  # The consolidation invariant (ADR-0006): the docker_wrapper image[] entries
  # and the pre-commit hook entries all name the SAME code-tools image, so a
  # digest bump can't leave one behind. Collect every code-tools ref across the
  # three files; there must be exactly one distinct value.
  local -a refs
  mapfile -t refs < <(
    grep -hoE 'ghcr.io/harleypig/code-tools:[^" ]+' \
      "$ROOT/bin/docker_wrapper" \
      "$ROOT/.pre-commit-config.yaml" \
      "$ROOT/.pre-commit-config-fix.yaml" | sort -u
  )
  assert_equal "${#refs[@]}" 1
}

@test "markdownlint dispatch assembles the expected docker run command" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '# Title\n' > doc.md

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" doc.md
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run"
  assert_output --partial "--workdir /mnt"
  # code-tools has no ENTRYPOINT, so the tool is named after the image.
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "markdownlint doc.md"
}

@test "markdownlint mounts an outside file's directory read-only and rewrites it" {
  make_stub "$STUB" docker
  mkdir "$BATS_TEST_TMPDIR/cwd" "$BATS_TEST_TMPDIR/ext"
  printf '# Title\n' > "$BATS_TEST_TMPDIR/ext/outside.md"
  ext=$(realpath "$BATS_TEST_TMPDIR/ext")
  cd "$BATS_TEST_TMPDIR/cwd"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" "$ext/outside.md"
  assert_success

  run cat "$STUB/docker.args"
  # $PWD stays the workdir, so config discovery is unchanged.
  assert_output --partial "--volume $PWD:/mnt --workdir /mnt"
  assert_output --partial "--volume $ext:/host$ext:ro"
  assert_output --partial "markdownlint /host$ext/outside.md"
}

@test "markdownlint follows a symlink to the target's directory" {
  make_stub "$STUB" docker
  mkdir "$BATS_TEST_TMPDIR/cwd" "$BATS_TEST_TMPDIR/ext"
  printf '# Title\n' > "$BATS_TEST_TMPDIR/ext/outside.md"
  ext=$(realpath "$BATS_TEST_TMPDIR/ext")
  cd "$BATS_TEST_TMPDIR/cwd"
  ln -s "$ext/outside.md" link.md

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" link.md
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $ext:/host$ext:ro"
  assert_output --partial "markdownlint /host$ext/outside.md"
}

@test "markdownlint --fix mounts an outside directory writable" {
  make_stub "$STUB" docker
  mkdir "$BATS_TEST_TMPDIR/cwd" "$BATS_TEST_TMPDIR/ext"
  printf '# Title\n' > "$BATS_TEST_TMPDIR/ext/outside.md"
  ext=$(realpath "$BATS_TEST_TMPDIR/ext")
  cd "$BATS_TEST_TMPDIR/cwd"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" --fix "$ext/outside.md"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $ext:/host$ext:rw"
  assert_output --partial "markdownlint --fix /host$ext/outside.md"
}

@test "markdownlint maps an absolute path under PWD into /mnt" {
  make_stub "$STUB" docker
  mkdir "$BATS_TEST_TMPDIR/cwd"
  cd "$BATS_TEST_TMPDIR/cwd"
  printf '# Title\n' > doc.md

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" "$(realpath doc.md)"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "markdownlint /mnt/doc.md"
  refute_output --partial "/host"
}

@test "vale dispatch assembles the expected docker run command" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '# Title\n' > doc.md

  run env "PATH=$STUB:$PATH" "$ROOT/bin/vale" doc.md
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run"
  assert_output --partial "--workdir /mnt"
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "vale doc.md"
}

@test "vale refuses a path outside the mounted working directory" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/vale" /etc/hostname
  assert_failure
  refute [ -e "$STUB/docker.args" ]
}

@test "lychee dispatch assembles the expected docker run command" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '# Title\n' > doc.md

  run env "PATH=$STUB:$PATH" "$ROOT/bin/lychee" doc.md
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run"
  assert_output --partial "--workdir /mnt"
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "lychee doc.md"
}

@test "lychee refuses a path outside the mounted working directory" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/lychee" /etc/hostname
  assert_failure
  refute [ -e "$STUB/docker.args" ]
}

@test "lychee.toml keeps the link check offline" {
  # The commit gate must never depend on an external site (#452).
  run grep -E '^offline = true$' "$ROOT/lychee.toml"
  assert_success
}

@test "documented online lychee check uses the attached --offline=false form" {
  # lychee 0.24's --offline takes an optional value, so a detached `false`
  # is read as an input path and the run aborts (#481).
  run git -C "$ROOT" grep -n -e '--offline[ ]false'
  assert_failure
  refute_output
}

@test "ansible-lint dispatch assembles the expected docker run command" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf -- '---\n- hosts: all\n' > playbook.yml

  run env "PATH=$STUB:$PATH" "$ROOT/bin/ansible-lint" playbook.yml
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run"
  assert_output --partial "--workdir /mnt"
  assert_output --partial "--env HOME=/tmp"
  # python-tools has no ENTRYPOINT, so the binary is named after the image.
  assert_output --regexp "ghcr.io/harleypig/python-tools:[^ ]+@sha256:[0-9a-f]{64} ansible-lint "
  assert_output --partial "playbook.yml"
  # ansible-lint operates on paths, not stdin — no --interactive.
  refute_output --partial "--interactive"
}

@test "yamllint dispatch names the tool on the python-tools image" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf -- '---\nkey: value\n' > doc.yml

  run env "PATH=$STUB:$PATH" "$ROOT/bin/yamllint" doc.yml
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--workdir /mnt"
  # python-tools has no ENTRYPOINT, so the binary is named after the image.
  assert_output --regexp "ghcr.io/harleypig/python-tools:[^ ]+@sha256:[0-9a-f]{64} yamllint doc.yml"
}

@test "every python-tools consumer references one identical image ref" {
  # Same invariant as code-tools: the wrapper's yamllint and ansible-lint
  # entries and the yamllint pre-commit hook name the SAME python-tools image,
  # so a digest bump can't leave one behind (#370).
  local -a refs
  mapfile -t refs < <(
    grep -hoE 'ghcr.io/harleypig/python-tools:[^" ]+' \
      "$ROOT/bin/docker_wrapper" \
      "$ROOT/.pre-commit-config.yaml" | sort -u
  )
  assert_equal "${#refs[@]}" 1

  # Guard against a vacuous pass: both wrapper entries and the hook must have
  # been found.
  run grep -cE 'ghcr.io/harleypig/python-tools:' \
    "$ROOT/bin/docker_wrapper" "$ROOT/.pre-commit-config.yaml"
  assert_line "$ROOT/bin/docker_wrapper:2"
  assert_line "$ROOT/.pre-commit-config.yaml:1"
}

@test "the code-tools image carries no Python runtime" {
  # ADR-0005: a tool that needs a Python runtime joins python-tools, never
  # code-tools (#370). Installing python3 or building a venv there is the
  # regression this catches.
  run grep -nE 'python3|venv|pip install' \
    "$ROOT/config/docker/code-tools/Dockerfile"
  assert_failure
}

@test "ruff dispatch assembles the expected docker run command" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf 'import os\n' > mod.py

  run env "PATH=$STUB:$PATH" "$ROOT/bin/ruff" check mod.py
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run"
  assert_output --partial "--workdir /mnt"
  # Cache is kept out of the mounted repo.
  assert_output --partial "--env RUFF_CACHE_DIR=/tmp/ruff-cache"
  # The combined code-tools image has no ENTRYPOINT, so the tool is named after
  # it (like ansible-lint / perltidy).
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "ruff check mod.py"
}

@test "hadolint dispatch names the tool on the combined code-tools image" {
  # Re-pointed (ADR-0005 Phase 2) off the standalone hadolint image onto
  # code-tools; the image has no ENTRYPOINT, so the binary is named after it.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf 'FROM alpine:3.19\n' > Dockerfile

  run env "PATH=$STUB:$PATH" "$ROOT/bin/hadolint" Dockerfile
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--workdir /mnt"
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "hadolint Dockerfile"
}

@test "prettier dispatch names the tool on the combined code-tools image" {
  # Re-pointed (ADR-0005 Phase 2) off the unpinned prettier:latest onto
  # code-tools; no ENTRYPOINT, so the binary is named after it.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf 'const x = 1\n' > f.js

  run env "PATH=$STUB:$PATH" "$ROOT/bin/prettier" --check f.js
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--workdir /mnt"
  assert_output --partial "ghcr.io/harleypig/code-tools"
  assert_output --partial "prettier --check f.js"
}

# --- stdin-safety (the piped-stdin gap) ---------------------------------------

@test "stdin-accepting wrappers keep stdin open (--interactive) when piped" {
  # Each tool has a real stdin/`-` filter mode, so the wrapper must forward
  # stdin (via dw_stdin_if_piped). `run` gives a non-tty stdin, so the -t 0
  # guard is false and --interactive must be added. Tools without a stdin mode
  # (trivy, dive, tflint, terraform-docs) deliberately omit it — see below.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '#!/usr/bin/env bash\necho hi\n' > f.sh

  local t
  for t in shellcheck shfmt yamllint prettier hadolint markdownlint \
    perltidy perlcritic packer ruff; do
    rm -f "$STUB/docker.args"
    run env "PATH=$STUB:$PATH" "$ROOT/bin/$t" f.sh
    assert_success
    run cat "$STUB/docker.args"
    assert_output --partial "--interactive"
  done
}

@test "a non-stdin wrapper does not add --interactive when piped" {
  # tflint operates on a directory, not stdin, so it must NOT forward stdin.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/tflint" --version
  assert_success

  run cat "$STUB/docker.args"
  refute_output --partial "--interactive"
}

@test "a stdin wrapper omits --interactive when stdin is a terminal" {
  command -v script > /dev/null || skip "no script(1) to allocate a pty"
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '#!/usr/bin/env bash\necho hi\n' > f.sh

  # script(1) gives the wrapper a pty on stdin, so the -t 0 guard is true and
  # dw_stdin_if_piped is a no-op — an interactive run must not be turned
  # non-interactive. Skip where a pty can't be allocated (sandbox/CI).
  script -qec "env PATH=$STUB:$PATH $ROOT/bin/shellcheck f.sh" /dev/null \
    > /dev/null 2>&1 || true
  [[ -f "$STUB/docker.args" ]] || skip "pty allocation unavailable here"

  run cat "$STUB/docker.args"
  refute_output --partial "--interactive"
}

@test "a pwd-mounted tool mounts the git checkout's top level from a subdir" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/sub"
  git init -q "$repo"
  printf '#!/bin/sh\n' > "$repo/top.sh"
  cd "$repo/sub"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/shellcheck" ../top.sh
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $repo:/mnt --workdir /mnt/sub"
  assert_output --partial "shellcheck ../top.sh"
}

@test "an IaC tool mounts the git checkout's top level from a subdir" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/env/prod"
  git init -q "$repo"
  cd "$repo/env/prod"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/tflint"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $repo:/mnt --workdir /mnt/env/prod"
}

@test "DW_MOUNT=pwd keeps the old current-directory mount" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/sub"
  git init -q "$repo"
  printf '#!/bin/sh\n' > "$repo/top.sh"
  cd "$repo/sub"

  run env "PATH=$STUB:$PATH" DW_MOUNT=pwd "$ROOT/bin/shellcheck" ../top.sh
  assert_failure
  assert_output --partial "not under the mounted directory"
  assert_file_not_exist "$STUB/docker.args"
}

@test "markdownlint from a checkout subdir still mounts an outside file" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/sub" "$BATS_TEST_TMPDIR/ext"
  git init -q "$repo"
  printf '# Title\n' > "$BATS_TEST_TMPDIR/ext/outside.md"
  ext=$(realpath "$BATS_TEST_TMPDIR/ext")
  cd "$repo/sub"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" "$ext/outside.md" "$repo/README.md"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $repo:/mnt --workdir /mnt/sub"
  assert_output --partial "--volume $ext:/host$ext:ro"
  assert_output --partial "markdownlint /host$ext/outside.md $repo/README.md"
}

@test "the path guard blocks a file outside PWD before docker runs" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/shellcheck" /etc/passwd
  assert_failure
  assert_output --partial "not under the mounted directory"
  # docker must not have been invoked
  assert_file_not_exist "$STUB/docker.args"
}

@test "an absolute in-repo path reaches the container as its /mnt path" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/sub"
  git init -q "$repo"
  printf '#!/bin/sh\n' > "$repo/top.sh"
  cd "$repo/sub"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/shellcheck" "$repo/top.sh"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "shellcheck /mnt/top.sh"
  refute_output --partial "$repo/top.sh"
}

@test "an absolute path to an in-repo symlink keeps the link's name" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/sub"
  git init -q "$repo"
  printf '#!/bin/sh\n' > "$repo/real.sh"
  ln -s real.sh "$repo/link.sh"
  cd "$repo/sub"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/shellcheck" "$repo/link.sh"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "shellcheck /mnt/link.sh"
  refute_output --partial "real.sh"
}

@test "markdownlint keeps an in-repo symlink's name for an absolute path" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/docs"
  git init -q "$repo"
  printf '# Title\n' > "$repo/docs/guide.md"
  ln -s guide.md "$repo/docs/README.md"
  cd "$repo"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" "$repo/docs/README.md"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "markdownlint /mnt/docs/README.md"
  refute_output --partial "guide.md"
  refute_output --partial "/host"
}

@test "markdownlint still resolves an in-repo symlink pointing outside" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo" "$BATS_TEST_TMPDIR/ext"
  git init -q "$repo"
  printf '# Title\n' > "$BATS_TEST_TMPDIR/ext/outside.md"
  ext=$(realpath "$BATS_TEST_TMPDIR/ext")
  ln -s ../ext/outside.md "$repo/link.md"
  cd "$repo"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/markdownlint" "$repo/link.md"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $ext:/host$ext:ro"
  assert_output --partial "markdownlint /host$ext/outside.md"
}

@test "an IaC tool maps an absolute in-repo path to /mnt" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/env"
  git init -q "$repo"
  touch "$repo/main.tf"
  cd "$repo/env"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/terraform" fmt "$repo/main.tf"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--workdir /mnt/env"
  assert_output --partial "fmt /mnt/main.tf"
}

@test "trivy from a subdir accepts a path elsewhere in the checkout" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo/sub" "$repo/other"
  git init -q "$repo"
  cd "$repo/sub"

  run env "PATH=$STUB:$PATH" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache" \
    "$ROOT/bin/trivy" fs ../other "$repo/other"
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $repo:/mnt --workdir /mnt/sub"
  assert_output --partial "TRIVY_CACHE_DIR=/cache"
  assert_output --partial "fs ../other /mnt/other"
}

@test "trivy refuses a path outside the mounted root before docker runs" {
  make_stub "$STUB" docker
  repo=$(realpath "$BATS_TEST_TMPDIR")/repo
  mkdir -p "$repo"
  git init -q "$repo"
  cd "$repo"

  run env "PATH=$STUB:$PATH" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache" \
    "$ROOT/bin/trivy" fs /etc
  assert_failure
  assert_output --partial "not under the mounted directory"
  assert_file_not_exist "$STUB/docker.args"
}

@test "trivy still mounts the docker socket" {
  # A real socket under $BATS_TEST_TMPDIR, named through DOCKER_HOST, so the
  # test runs on any host whether or not a docker daemon is there. Bound from
  # its own directory: sun_path caps a socket path at 107 bytes.
  local sock="$BATS_TEST_TMPDIR/docker.sock"
  (cd "$BATS_TEST_TMPDIR" && python3 -c \
    'import socket; socket.socket(socket.AF_UNIX).bind("docker.sock")')

  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache" \
    DOCKER_HOST="unix://$sock" "$ROOT/bin/trivy" image alpine:3.20
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $sock:/var/run/docker.sock"
  assert_output --partial "image alpine:3.20"
}

@test "trivy mounts no socket when DOCKER_HOST names a missing one" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache" \
    DOCKER_HOST="unix://$BATS_TEST_TMPDIR/missing.sock" \
    "$ROOT/bin/trivy" image alpine:3.20
  assert_success

  run cat "$STUB/docker.args"
  refute_output --partial "docker.sock"
  refute_output --partial "--group-add"
  assert_output --partial "image alpine:3.20"
}

@test "trivy refuses an unwritable cache before docker runs" {
  # A root-owned db/ (left by a trivy run as root on the same cache, #737)
  # made trivy die mid-download with a bare "permission denied". Root
  # ignores file modes, so the unwritable directory cannot be made there.
  ((EUID != 0)) || skip "root ignores file permissions"

  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  mkdir -p cache/trivy/db
  chmod 555 cache/trivy/db

  run env "PATH=$STUB:$PATH" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache" \
    "$ROOT/bin/trivy" image alpine:3.20
  chmod 755 cache/trivy/db

  assert_failure
  assert_output --partial "$BATS_TEST_TMPDIR/cache/trivy/db"
  assert_output --partial "chown"
  refute [ -e "$STUB/docker.args" ]
}

@test "trivy runs with a writable cache" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  mkdir -p cache/trivy/db

  run env "PATH=$STUB:$PATH" XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache" \
    "$ROOT/bin/trivy" image alpine:3.20
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--volume $BATS_TEST_TMPDIR/cache/trivy:/cache"
  assert_output --partial "--user $(id -u):$(id -g)"
}

@test "terraform plan forwards set cloud credentials by name" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  # Credential VALUES use distinctive canaries, not short strings. The wrapper
  # mounts $PWD into docker.args (--volume <PWD>:/mnt), and under bats $PWD is a
  # random tmpdir (e.g. .../bats-run-a9tokQ3/...). A short sentinel like "tok"
  # can appear by chance in that path, so refute_output --partial would match
  # the mount path instead of a real leak — a rare CI flake. A canary can't
  # collide with a 6-char random path component. See the regression test below.
  run env "PATH=$STUB:$PATH" \
    AWS_ACCESS_KEY_ID=canary_aws_access_key AWS_SECRET_ACCESS_KEY=canary_aws_secret \
    AWS_ENDPOINT_URL_S3=https://example.com LINODE_TOKEN=canary_linode_token \
    "$ROOT/bin/terraform" plan
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "hashicorp/terraform:1.15"
  # Forwarded by name only — the value never reaches the command line.
  assert_output --partial "--env AWS_ACCESS_KEY_ID"
  assert_output --partial "--env AWS_SECRET_ACCESS_KEY"
  assert_output --partial "--env AWS_ENDPOINT_URL_S3"
  assert_output --partial "--env LINODE_TOKEN"
  refute_output --partial "canary_aws_access_key"
  refute_output --partial "canary_aws_secret"
  refute_output --partial "canary_linode_token"
}

@test "terraform credential-leak check is not fooled by the mount path" {
  # Regression for the flake above: the mount path (--volume <PWD>:/mnt) lands
  # in docker.args, so a short credential sentinel could collide with $PWD and
  # make the leak check false-positive. Force $PWD to contain the very
  # substrings a naive check would use ("tok", "akid"); the credential value
  # must still be absent while the path (with those substrings) is present.
  make_stub "$STUB" docker
  local workdir="$BATS_TEST_TMPDIR/tok-akid-secret"
  mkdir -p "$workdir"
  cd "$workdir"

  run env "PATH=$STUB:$PATH" LINODE_TOKEN=canary_linode_token \
    "$ROOT/bin/terraform" plan
  assert_success

  run cat "$STUB/docker.args"
  # The mount path — which contains "tok"/"akid" — IS in the args, proving the
  # collision surface a short sentinel would trip on.
  assert_output --partial "tok-akid-secret"
  # The credential is forwarded by name only; its value never leaks.
  assert_output --partial "--env LINODE_TOKEN"
  refute_output --partial "canary_linode_token"
}

@test "terraform plan does not forward credentials that are unset" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  # Clear any creds inherited from the test environment, then set just one.
  # The -u flags must precede the first NAME=VALUE, or env treats them as args.
  run env -u AWS_SECRET_ACCESS_KEY -u AWS_ENDPOINT_URL_S3 \
    -u AWS_REQUEST_CHECKSUM_CALCULATION -u AWS_RESPONSE_CHECKSUM_VALIDATION \
    -u LINODE_TOKEN \
    "PATH=$STUB:$PATH" AWS_ACCESS_KEY_ID=akid \
    "$ROOT/bin/terraform" plan
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--env AWS_ACCESS_KEY_ID"
  # The Linode token wasn't set, so it must not be forwarded.
  refute_output --partial "--env LINODE_TOKEN"
}

@test "terraform validate stays credential-free even when creds are set" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" \
    AWS_ACCESS_KEY_ID=akid AWS_SECRET_ACCESS_KEY=secret LINODE_TOKEN=tok \
    "$ROOT/bin/terraform" validate
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "hashicorp/terraform:1.15"
  # validate is run with dummy creds on purpose (rules/terraform.md), so the
  # wrapper must never leak real ones into it.
  refute_output --partial "--env AWS_ACCESS_KEY_ID"
  refute_output --partial "--env LINODE_TOKEN"
}

@test "terraform forwards credentials past a -chdir global flag" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" LINODE_TOKEN=tok \
    "$ROOT/bin/terraform" -chdir=infra plan
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--env LINODE_TOKEN"
}

@test "terraform keeps stdin open (-i) and adds no TTY without a terminal" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  # `run` captures stdout (not a tty), so the -t branch must stay off while
  # -i is unconditional. (The tty-present path is covered below via script.)
  run env "PATH=$STUB:$PATH" "$ROOT/bin/terraform" plan
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial " -i "
  refute_output --partial " -t "
}

@test "terraform adds a TTY (-t) when run under a terminal" {
  command -v script > /dev/null || skip "no script(1) to allocate a pty"
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  # script(1) gives the wrapper a pseudo-terminal on stdin+stdout so the -t
  # branch fires; the docker stub only records args, no daemon needed. A
  # sandboxed environment that can't allocate a pty leaves no args file --
  # skip there rather than fail.
  script -qec "env PATH=$STUB:$PATH $ROOT/bin/terraform plan" /dev/null \
    > /dev/null 2>&1 || true
  [[ -f "$STUB/docker.args" ]] || skip "pty allocation unavailable here"

  run cat "$STUB/docker.args"
  assert_output --partial " -t "
  assert_output --partial " -i "
}

@test "terraform forwards TF_CLI_CONFIG_FILE for every subcommand, incl. validate" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  # validate does NOT forward cloud credentials (credential-free), so it is the
  # case that proves TF_CLI_CONFIG_FILE is forwarded regardless of subcommand.
  # Forwarded by name; a repo points it at, e.g., a credential helper or a
  # provider_installation (filesystem_mirror / network_mirror) block.
  run env "PATH=$STUB:$PATH" \
    TF_CLI_CONFIG_FILE=/mnt/some/provider.tfrc AWS_ACCESS_KEY_ID=akid \
    "$ROOT/bin/terraform" validate
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--env TF_CLI_CONFIG_FILE"
  # ...while staying credential-free (creds are still gated to state subcommands).
  refute_output --partial "--env AWS_ACCESS_KEY_ID"
}

@test "terraform does not forward TF_CLI_CONFIG_FILE when it is unset" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env -u TF_CLI_CONFIG_FILE "PATH=$STUB:$PATH" "$ROOT/bin/terraform" validate
  assert_success

  run cat "$STUB/docker.args"
  refute_output --partial "TF_CLI_CONFIG_FILE"
}

@test "terraform plan forwards every TF_VAR_* by pattern, unlike the fixed credential list" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" \
    TF_VAR_region=canary_region TF_VAR_instance_type=canary_type \
    "$ROOT/bin/terraform" plan
  assert_success

  run cat "$STUB/docker.args"
  # Forwarded by name only — the value never reaches the command line.
  assert_output --partial "--env TF_VAR_region"
  assert_output --partial "--env TF_VAR_instance_type"
  refute_output --partial "canary_region"
  refute_output --partial "canary_type"
}

@test "terraform validate does not forward TF_VAR_* even when set" {
  # validate is credential-free on purpose (rules/terraform.md runs it with
  # dummy AWS creds), so a repo's real TF_VAR_* values must not leak into it
  # either — same gate as the six-name credential list.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" TF_VAR_region=canary_region \
    "$ROOT/bin/terraform" validate
  assert_success

  run cat "$STUB/docker.args"
  refute_output --partial "--env TF_VAR_region"
  refute_output --partial "canary_region"
}

# #512: terraform-behaviour TF_* vars (TF_CLI_ARGS*, TF_LOG*, TF_WORKSPACE)
# always cross, and any other set TF_* that does not is named on stderr. These
# run under `env -i` so a TF_* the host happens to export cannot add or mask a
# warning.

@test "terraform always forwards TF_CLI_ARGS*, TF_LOG* and TF_WORKSPACE" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  # version is outside the state-touching set, so it proves these cross for
  # every subcommand rather than riding the credential gate.
  run env -i "PATH=$STUB:$PATH" \
    TF_CLI_ARGS=-no-color TF_CLI_ARGS_init=canary_backend_key \
    TF_LOG=DEBUG TF_LOG_CORE=TRACE TF_LOG_PROVIDER=INFO TF_WORKSPACE=dev \
    "$ROOT/bin/terraform" version
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--env TF_CLI_ARGS "
  assert_output --partial "--env TF_CLI_ARGS_init"
  assert_output --partial "--env TF_LOG "
  assert_output --partial "--env TF_LOG_CORE"
  assert_output --partial "--env TF_LOG_PROVIDER"
  assert_output --partial "--env TF_WORKSPACE"
  # Forwarded by name only — the value never reaches the command line.
  refute_output --partial "canary_backend_key"
}

@test "terraform warns on stderr, by name, about a set TF_* it drops" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run --separate-stderr env -i "PATH=$STUB:$PATH" TF_FOO=canary_foo \
    "$ROOT/bin/terraform" version
  assert_success
  assert_output ""

  [[ $stderr == *"TF_FOO"* ]]
  [[ $stderr == *"-e TF_FOO"* ]]
  [[ $stderr != *canary_foo* ]]
  (($(wc -l <<< "$stderr") == 1))

  run cat "$STUB/docker.args"
  refute_output --partial "TF_FOO"
}

@test "terraform does not warn about a TF_* passed with a leading -e" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run --separate-stderr env -i "PATH=$STUB:$PATH" TF_FOO=canary_foo \
    "$ROOT/bin/terraform" -e TF_FOO version
  assert_success
  assert_equal "$stderr" ""

  run cat "$STUB/docker.args"
  assert_output --partial "--env TF_FOO"
}

@test "terraform does not warn about an always-forwarded TF_*" {
  # Falsifier named in #512: the warning firing for TF_CLI_CONFIG_FILE.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run --separate-stderr env -i "PATH=$STUB:$PATH" \
    TF_CLI_CONFIG_FILE=/mnt/x.tfrc TF_LOG=DEBUG TF_CLI_ARGS_init=-upgrade \
    "$ROOT/bin/terraform" version
  assert_success
  assert_equal "$stderr" ""
}

@test "terraform does not warn about TF_VAR_* withheld from fmt/validate/version" {
  # Withholding them there is the credential-free gate working, not a drop.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  local sub
  for sub in fmt validate version; do
    run --separate-stderr env -i "PATH=$STUB:$PATH" TF_VAR_region=r \
      "$ROOT/bin/terraform" "$sub"
    assert_success
    assert_equal "$stderr" ""
  done
}

@test "terraform does not warn about TF_VAR_* on a state subcommand" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run --separate-stderr env -i "PATH=$STUB:$PATH" TF_VAR_region=r \
    "$ROOT/bin/terraform" plan
  assert_success
  assert_equal "$stderr" ""
}

@test "terraform warns about TF_VAR_* dropped on an unlisted subcommand" {
  # `terraform test` reads variables but sits outside the state set, so the
  # fail-closed gate drops them — exactly the silent loss #512 surfaces.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run --separate-stderr env -i "PATH=$STUB:$PATH" TF_VAR_region=r \
    "$ROOT/bin/terraform" test
  assert_success
  [[ $stderr == *"-e TF_VAR_region"* ]]
}

@test "terraform does not warn about a TF_* set to the empty string" {
  # An empty value is skipped by -e too (dw_env), so there is nothing lost.
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run --separate-stderr env -i "PATH=$STUB:$PATH" TF_FOO= \
    "$ROOT/bin/terraform" version
  assert_success
  assert_equal "$stderr" ""
}

# Leading -e/--env NAME wrapper flags forward named host vars into the container
# (by name, never the value) and are stripped from the tool's own argv.

@test "-e/--env forwards named host vars by name and strips the flags from argv" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" \
    MXROUTE_API_KEY=canary_mxroute_key MXROUTE_SERVER=heracles.example \
    "$ROOT/bin/terraform" -e MXROUTE_API_KEY --env MXROUTE_SERVER -chdir=infra plan
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--env MXROUTE_API_KEY"
  assert_output --partial "--env MXROUTE_SERVER"
  # Forwarded by name only — the secret value never reaches the command line.
  refute_output --partial "canary_mxroute_key"
  # The tool's own argv is preserved (the -e/--env flags were consumed, not
  # passed through to terraform).
  assert_output --partial "-chdir=infra plan"
}

@test "-e skips a host var that is unset" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env -u NOPE_VAR "PATH=$STUB:$PATH" "$ROOT/bin/terraform" -e NOPE_VAR plan
  assert_success

  run cat "$STUB/docker.args"
  refute_output --partial "--env NOPE_VAR"
}

@test "-e/--env works for any pwd-mounted tool, not just terraform" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '# Title\n' > doc.md

  run env "PATH=$STUB:$PATH" MY_TOKEN=canary_tok \
    "$ROOT/bin/markdownlint" -e MY_TOKEN doc.md
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "--env MY_TOKEN"
  assert_output --partial "doc.md"
  refute_output --partial "canary_tok"
}

@test "shellcheck's own -e (exclude) is NOT stolen by the wrapper" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"
  printf '#!/usr/bin/env bash\ntrue\n' > script.sh

  run env "PATH=$STUB:$PATH" "$ROOT/bin/shellcheck" -e SC1090 script.sh
  assert_success

  run cat "$STUB/docker.args"
  # -e SC1090 passes through to shellcheck (its --exclude), NOT forwarded as env.
  assert_output --partial "-e SC1090"
  assert_output --partial "script.sh"
  refute_output --partial "--env SC1090"
}

@test "-e without a NAME is a usage error" {
  make_stub "$STUB" docker
  cd "$BATS_TEST_TMPDIR"

  run env "PATH=$STUB:$PATH" "$ROOT/bin/terraform" -e
  assert_failure 2
  assert_output --partial "requires an ENVVAR name"
}

# --- image pinning policy (#443) ----------------------------------------------

@test "every image[] entry is digest-pinned or declares a deliberate float" {
  # #443: each image is pinned tag + digest, or the line above it says it
  # floats on purpose.
  local prev="" line tool seen=0
  local -a bad=()

  while IFS= read -r line; do
    if [[ $line =~ ^image\[\"?([a-z-]+)\"?\]= ]]; then
      tool=${BASH_REMATCH[1]}
      seen=$((seen + 1))

      if [[ $line != *@sha256:* && $prev != *'Floats on purpose'* ]]; then
        bad+=("$tool")
      fi
    fi

    prev=$line
  done < "$ROOT/bin/docker_wrapper"

  # Guard against a vacuous pass: the walk must have found the registry.
  ((seen > 10))

  if ((${#bad[@]})); then
    echo "unpinned with no float comment: ${bad[*]}"
    return 1
  fi
}

#------------------------------------------------------------------------------
# The daemons (#514): the ansible-stuff openwebui role owns the ollama and
# open-webui containers, so the launchers only `docker start` them and never
# create one. hostname is faked to beaker so dw_require_host passes.

fake_beaker() {
  make_script_stub "$STUB" hostname 'echo beaker'
}

# A docker stub whose `start` fails with docker's real missing-container
# wording for any container whose name matches the glob $1.
docker_missing() {
  # shellcheck disable=SC2016 # $vars expand when the stub runs, not here.
  make_script_stub "$STUB" docker '
printf "%s\n" "$*" >> "$0.args"
[[ $1 == start && $2 == '"$1"' ]] || exit 0
echo "Error response from daemon: No such container: $2" >&2
exit 1'
}

@test "ollama starts the existing container and never runs one" {
  fake_beaker
  make_stub "$STUB" docker

  run env "PATH=$STUB:$PATH" "$ROOT/bin/ollama"
  assert_success

  run cat "$STUB/docker.args"
  assert_output "start ollama"
}

@test "ollama with no container fails and points at the beaker playbook" {
  fake_beaker
  docker_missing '*'

  run env "PATH=$STUB:$PATH" "$ROOT/bin/ollama"
  assert_failure 1
  assert_output --partial "no 'ollama' container"
  assert_output --partial "playbooks/beaker.yaml"

  run cat "$STUB/docker.args"
  refute_output --partial "run"
}

@test "ollama reports docker's own error when start fails for another reason" {
  fake_beaker

  # An unreachable daemon must not be reported as a missing container.
  # shellcheck disable=SC2016 # $vars expand when the stub runs, not here.
  make_script_stub "$STUB" docker '
printf "%s\n" "$*" >> "${0}.args"
echo "failed to connect to the docker API" >&2
exit 1'

  run env "PATH=$STUB:$PATH" "$ROOT/bin/ollama"
  assert_failure 1
  assert_output --partial "could not start 'ollama'"
  assert_output --partial "failed to connect to the docker API"
  refute_output --partial "beaker.yaml"
}

@test "openwebui starts ollama, then open-webui, and never runs one" {
  fake_beaker
  make_stub "$STUB" docker

  run env "PATH=$STUB:$PATH" "$ROOT/bin/openwebui"
  assert_success

  run cat "$STUB/docker.args"
  assert_output "$(printf 'start ollama\nstart open-webui')"
}

@test "openwebui with no containers fails and points at the beaker playbook" {
  fake_beaker
  docker_missing '*'

  run env "PATH=$STUB:$PATH" "$ROOT/bin/openwebui"
  assert_failure 1
  assert_output --partial "playbooks/beaker.yaml"

  run cat "$STUB/docker.args"
  refute_output --partial "run"
}

@test "openwebui with ollama present but no open-webui names open-webui" {
  fake_beaker

  # ollama starts; open-webui is absent.
  docker_missing open-webui

  run env "PATH=$STUB:$PATH" "$ROOT/bin/openwebui"
  assert_failure 1
  assert_output --partial "no 'open-webui' container"

  run cat "$STUB/docker.args"
  refute_output --partial "run"
}
