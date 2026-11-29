#!/usr/bin/env bats

# config/shell-startup/zzz-check-dotfiles-remote warns on stderr while the
# dotfiles checkout's origin still names harleypig/dotfiles, which moved to
# Harleypig-LLC/dotfiles (dotagents#296 - move dotfiles to Harleypig-LLC).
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

# Source the module with DOTFILES=$1; print "rc=<status>" on stdout after it,
# so a test can tell the module returned normally. bats `run` merges stderr
# into $output, so stdout-only checks use --separate-stderr.
run_module() {
  # shellcheck disable=SC2016  # expanded by the inner bash -c, not here
  run --separate-stderr bash --norc -c '
    root=$1
    DOTFILES=$2
    havecmd() { command -v "$1" > /dev/null; }

    source "$root/config/shell-startup/zzz-check-dotfiles-remote"
    echo "rc=$?"
  ' _ "$ROOT" "$1"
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

  # shellcheck disable=SC2016  # expanded by the inner bash -c, not here
  run --separate-stderr bash --norc -c '
    DOTFILES=$2
    havecmd() { false; }

    source "$1/config/shell-startup/zzz-check-dotfiles-remote"
    echo "rc=$?"
  ' _ "$ROOT" "$REPO"

  assert_output 'rc=0'
  assert_equal "$stderr" ''
}
