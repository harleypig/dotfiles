#!/usr/bin/env bats

# Tests for config/completions/proj — the _proj bash-completion function for the
# proj() wrapper. It completes directory names under $PROJECTS_DIR (with a
# trailing slash and nospace), including nested subdirectories, and yields
# nothing when $PROJECTS_DIR is unset or missing. A word with no '/' also
# matches project roots at any depth by the prefix of their last component,
# from `proj --list-roots`.
#
# The completion file is sourceable on its own (just defines _proj and registers
# it), so the tests source it directly and drive _proj by setting the bash
# completion variables (COMP_WORDS / COMP_CWORD), then assert on COMPREPLY.

load ../helpers/common

setup() {
  load_bats_libs
  source "$(dotfiles_root)/config/completions/proj"

  PROJECTS_DIR="$BATS_TEST_TMPDIR/projects"
  mkdir -p "$PROJECTS_DIR/alpha/sub1" "$PROJECTS_DIR/beta" "$PROJECTS_DIR/gamma"
  export PROJECTS_DIR

  # _proj reads the roots from `command proj --list-roots`.
  PATH="$(dotfiles_root)/bin:$PATH"
}

# Run _proj for a given current word and leave the result in COMPREPLY. _proj's
# return code is not its contract (COMPREPLY is) — it returns non-zero on its
# `[[ ... ]] || return` early-out — so tolerate it and assert on COMPREPLY.
complete_proj() {
  COMP_WORDS=(proj "$1")
  COMP_CWORD=1
  COMPREPLY=()
  _proj || true
}

# Paths under $PROJECTS_DIR. Reading it only in these functions, defined
# before any test repoints it, keeps shellcheck's SC2031 quiet.
proj_path() {
  printf '%s\n' "$PROJECTS_DIR/$1"
}

mkp() {
  local d
  for d in "$@"; do
    mkdir -p "$PROJECTS_DIR/$d"
  done
}

# Stand in for readline's completion-ignore-case; bind is not usable outside
# an interactive shell.
ignore_case() {
  eval "bind() { [[ \$1 == -v ]] && echo 'set completion-ignore-case $1'; }"
}

@test "_proj completes all top-level projects for an empty word" {
  complete_proj ''
  # order is filesystem-dependent, so assert membership
  [[ " ${COMPREPLY[*]} " == *" alpha/ "* ]]
  [[ " ${COMPREPLY[*]} " == *" beta/ "* ]]
  [[ " ${COMPREPLY[*]} " == *" gamma/ "* ]]
}

@test "_proj completes a single project by prefix" {
  complete_proj 'al'
  assert_equal "${#COMPREPLY[@]}" 1
  assert_equal "${COMPREPLY[0]}" 'alpha/'
}

@test "_proj completes nested subdirectories" {
  complete_proj 'alpha/'
  assert_equal "${#COMPREPLY[@]}" 1
  assert_equal "${COMPREPLY[0]}" 'alpha/sub1/'
}

@test "_proj yields nothing when PROJECTS_DIR is unset" {
  unset PROJECTS_DIR
  complete_proj ''
  assert_equal "${#COMPREPLY[@]}" 0
}

@test "_proj yields nothing when PROJECTS_DIR points nowhere" {
  PROJECTS_DIR="$BATS_TEST_TMPDIR/does-not-exist"
  complete_proj ''
  assert_equal "${#COMPREPLY[@]}" 0
}

@test "_proj completes a nested project by its basename prefix" {
  mkp grp/spotlight/.git
  complete_proj 'spot'
  assert_equal "${#COMPREPLY[@]}" 1
  assert_equal "${COMPREPLY[0]}" 'grp/spotlight/'
}

@test "_proj offers every nested project matching the prefix" {
  mkp a/spotless/.git b/spotlight/.git
  complete_proj 'spot'
  assert_equal "${#COMPREPLY[@]}" 2
  [[ " ${COMPREPLY[*]} " == *" a/spotless/ "* ]]
  [[ " ${COMPREPLY[*]} " == *" b/spotlight/ "* ]]
}

@test "_proj does not list a top-level project twice" {
  mkp alpha/.git
  complete_proj 'al'
  assert_equal "${#COMPREPLY[@]}" 1
  assert_equal "${COMPREPLY[0]}" 'alpha/'
}

@test "_proj does not match groups or worktrees by basename" {
  mkp grp/spotwt grp/spotgroup/x
  printf 'gitdir: /elsewhere\n' > "$(proj_path grp/spotwt)/.git"
  complete_proj 'spot'
  assert_equal "${#COMPREPLY[@]}" 0
}

@test "_proj keeps an empty word to top-level directories" {
  mkp grp/nested/.git
  complete_proj ''
  [[ " ${COMPREPLY[*]} " != *" grp/nested/ "* ]]
}

@test "_proj basename matching honours completion-ignore-case on" {
  mkp grp/spotlight/.git
  ignore_case on
  complete_proj 'SPOT'
  assert_equal "${COMPREPLY[*]}" 'grp/spotlight/'
}

@test "_proj basename matching is case-sensitive with it off" {
  mkp grp/spotlight/.git
  ignore_case off
  complete_proj 'SPOT'
  assert_equal "${#COMPREPLY[@]}" 0
}

@test "_proj does not offer .git inside a project" {
  mkp alpha/.git
  complete_proj 'alpha/'
  assert_equal "${#COMPREPLY[@]}" 1
  assert_equal "${COMPREPLY[0]}" 'alpha/sub1/'
}
