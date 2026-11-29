#!/usr/bin/env bats

# Guards .github/scripts/ci-doc-check, the ci-doc-fresh pre-commit hook. It
# must pass only when ci-describe ran and said docs/CI.md is current: a
# missing program or record, a stale file, or any other ci-describe failure
# must fail the hook rather than let it pass unchecked (#746). ci-describe is
# stubbed; its exit status is $DESCRIBE_RC.

load ../helpers/common

setup() {
  load_bats_libs
  CHECK="$(dotfiles_root)/.github/scripts/ci-doc-check"

  STUB="$BATS_TEST_TMPDIR/stub"
  mkdir -p "$STUB"

  # shellcheck disable=SC2016 # expanded when the stub runs, not here
  make_script_stub "$STUB" ci-describe '
    printf "%s\n" "$*" >> "'"$STUB"'/ci-describe.args"
    exit "${DESCRIBE_RC-0}"
  '

  RECORD="$BATS_TEST_TMPDIR/repo.md"
  : > "$RECORD"
}

#----------------------------------------------------------------------------
check() {
  run env "CI_DESCRIBE=$STUB/ci-describe" "CI_RECORD=$RECORD" "$CHECK"
}

@test "passes when ci-describe reports docs/CI.md current" {
  check
  assert_success
  run cat "$STUB/ci-describe.args"
  assert_output ". --record $RECORD --output docs/CI.md --check"
}

@test "fails with the regenerate command when docs/CI.md is stale" {
  DESCRIBE_RC=1 check
  assert_failure 1
  assert_output --partial 'regenerate docs/CI.md'
  assert_output --partial -- '--write'
}

@test "fails with ci-describe's own status on any other failure" {
  DESCRIBE_RC=2 check
  assert_failure 2
  refute_output --partial 'regenerate'
}

@test "fails, never passes, when ci-describe is missing" {
  run env "CI_DESCRIBE=$BATS_TEST_TMPDIR/absent" "CI_RECORD=$RECORD" "$CHECK"
  assert_failure
  assert_output --partial 'no ci-describe'
  assert_output --partial 'SKIP=ci-doc-fresh'
}

@test "fails, never passes, when the record is missing" {
  run env "CI_DESCRIBE=$STUB/ci-describe" "CI_RECORD=$BATS_TEST_TMPDIR/absent" \
    "$CHECK"
  assert_failure
  assert_output --partial 'no record'
}

@test "fails when neither PROJECTS_DIR nor CI_RECORD locates the record" {
  run env -u PROJECTS_DIR -u CI_RECORD "CI_DESCRIBE=$STUB/ci-describe" "$CHECK"
  assert_failure
  assert_output --partial 'PROJECTS_DIR and CI_RECORD are unset'
  assert [ ! -e "$STUB/ci-describe.args" ]
}
