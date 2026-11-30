#!/usr/bin/env bats

# config/shell-startup/zzz-check-dotfiles-remote warns on stderr, in an
# interactive shell only, while the dotfiles checkout's origin still names
# harleypig/dotfiles, which moved to Harleypig-LLC/dotfiles (dotagents#296 -
# move dotfiles to Harleypig-LLC).
# The module is sourced in a fresh bash child against a throwaway repo, so
# the real checkout's remote is never read or changed.

load ../helpers/common

bats_require_minimum_version 1.5.0

setup() {
  load_bats_libs

  ROOT="$(dotfiles_root)"
  REPO="$BATS_TEST_TMPDIR/dotfiles"
  make_test_repo "$REPO"
}

# Source the module with DOTFILES=$1 in a bash child, interactive unless $2
# is "noninteractive"; print "rc=<status>" on stdout after it, so a test can
# tell the module returned normally. The module only warns in an interactive
# shell, and `set -i` cannot turn one on after start, hence `bash -i`.
# Without a tty, `bash -i` prints job-control notices on stderr at startup,
# so the module's own stderr goes to a file and is read back into $stderr.
run_module() {
  local -a bashflags=(--norc)

  [[ ${2:-} == noninteractive ]] || bashflags+=(-i)

  local errf="$BATS_TEST_TMPDIR/module.err"

  # shellcheck disable=SC2016  # expanded by the inner bash -c, not here
  run --separate-stderr bash "${bashflags[@]}" -c '
    root=$1
    DOTFILES=$2
    havecmd() { command -v "$1" > /dev/null; }

    source "$root/config/shell-startup/zzz-check-dotfiles-remote" 2> "$3"
    echo "rc=$?"
  ' _ "$ROOT" "$1" "$errf"

  stderr=$(< "$errf")
}

set_origin() { git -C "$REPO" remote add origin "$1"; }

# Each old form must name the fix in the same URL form, at the new owner.
assert_warns_with() {
  local new=$1

  run_module "$REPO"

  assert_success
  assert_output 'rc=0'
  [[ $stderr == *"harleypig/dotfiles, which moved."* ]] \
    || fail "no move notice in: $stderr"
  [[ $stderr == *"git -C $REPO remote set-url origin $new" ]] \
    || fail "no fix for $new in: $stderr"
  [[ $stderr != *$'\n'* ]] || fail "more than one line: $stderr"
}

@test "old scp-style ssh URL with .git warns with the ssh fix" {
  set_origin git@github.com:harleypig/dotfiles.git
  assert_warns_with git@github.com:Harleypig-LLC/dotfiles.git
}

@test "old scp-style ssh URL without .git warns with the ssh fix" {
  set_origin git@github.com:harleypig/dotfiles
  assert_warns_with git@github.com:Harleypig-LLC/dotfiles
}

@test "old ssh:// URL warns with the ssh:// fix" {
  set_origin ssh://git@github.com/harleypig/dotfiles.git
  assert_warns_with ssh://git@github.com/Harleypig-LLC/dotfiles.git
}

@test "old https URL with .git warns with the https fix" {
  set_origin https://github.com/harleypig/dotfiles.git
  assert_warns_with https://github.com/Harleypig-LLC/dotfiles.git
}

@test "old https URL without .git warns with the https fix" {
  set_origin https://github.com/harleypig/dotfiles
  assert_warns_with https://github.com/Harleypig-LLC/dotfiles
}

@test "the printed fix repoints origin when run" {
  set_origin git@github.com:harleypig/dotfiles.git
  run_module "$REPO"

  local fix=${stderr#*Fix: }
  eval "$fix"

  run git -C "$REPO" config --get remote.origin.url
  assert_output git@github.com:Harleypig-LLC/dotfiles.git

  run_module "$REPO"
  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "new ssh URL prints nothing" {
  set_origin git@github.com:Harleypig-LLC/dotfiles.git
  run_module "$REPO"

  assert_success
  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "new https URL prints nothing" {
  set_origin https://github.com/Harleypig-LLC/dotfiles.git
  run_module "$REPO"

  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "an unrelated repo under the old owner prints nothing" {
  set_origin git@github.com:harleypig/dotfiles-extra.git
  run_module "$REPO"

  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "a checkout with no origin prints nothing" {
  run_module "$REPO"

  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "a missing checkout prints nothing and returns normally" {
  run_module "$BATS_TEST_TMPDIR/no-such-dir"

  assert_success
  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "a directory that is not a checkout prints nothing" {
  mkdir -p "$BATS_TEST_TMPDIR/plain"
  run_module "$BATS_TEST_TMPDIR/plain"

  assert_output 'rc=0'
  assert_equal "$stderr" ''
}

@test "no git on PATH prints nothing and returns normally" {
  set_origin git@github.com:harleypig/dotfiles.git

  local errf="$BATS_TEST_TMPDIR/module.err"

  # shellcheck disable=SC2016  # expanded by the inner bash -c, not here
  run --separate-stderr bash --norc -i -c '
    DOTFILES=$2
    havecmd() { false; }

    source "$1/config/shell-startup/zzz-check-dotfiles-remote" 2> "$3"
    echo "rc=$?"
  ' _ "$ROOT" "$REPO" "$errf"

  assert_output 'rc=0'
  assert_equal "$(< "$errf")" ''
}

@test "a non-interactive shell prints nothing for an old origin" {
  set_origin git@github.com:harleypig/dotfiles.git
  run_module "$REPO" noninteractive

  assert_success
  assert_output 'rc=0'
  assert_equal "$stderr" ''
}
