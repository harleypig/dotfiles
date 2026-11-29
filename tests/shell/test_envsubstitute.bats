#!/usr/bin/env bats

# Tests for bin/envsubstitute — a custom envsubst supporting $WORD / ${WORD}
# and %WORD% (via SUBST_DELIM), backslash escaping, and NO_WARN handling.
# Replaces the old manual demo tests/test_envsubstitute (archived).

# shellcheck disable=SC2016  # tests deliberately pass/expect literal $WORD text
load ../helpers/common

bats_require_minimum_version 1.5.0

setup() {
  load_bats_libs
  cd "$(dotfiles_root)" || return 1
}

@test "envsubstitute expands \$NAME" {
  NAME=John run bin/envsubstitute '$NAME'
  assert_success
  assert_output 'John'
}

@test "envsubstitute expands \${NAME} in context" {
  NAME=John run bin/envsubstitute 'a ${NAME} b'
  assert_success
  assert_output 'a John b'
}

@test "envsubstitute expands %NAME% with SUBST_DELIM=%" {
  SUBST_DELIM='%' NAME=John run bin/envsubstitute '%NAME%'
  assert_success
  assert_output 'John'
}

@test "envsubstitute keeps a backslash-escaped \$NAME literal" {
  NAME=John run bin/envsubstitute '\$NAME'
  assert_success
  assert_output '\$NAME'
}

@test "envsubstitute keeps a backslash-escaped \${NAME} literal" {
  NAME=John run bin/envsubstitute '\${NAME}'
  assert_success
  assert_output '\${NAME}'
}

@test "envsubstitute reads from stdin" {
  NAME=Jane run bash -c 'echo "p \$NAME" | bin/envsubstitute'
  assert_success
  assert_output 'p Jane'
}

@test "envsubstitute with NO_WARN preserves unknown variables silently" {
  NO_WARN=1 run bin/envsubstitute 'x $BADVAR y'
  assert_success
  assert_output 'x $BADVAR y'
}

@test "envsubstitute marks an unknown variable NOT FOUND and warns" {
  run bin/envsubstitute '$BADVAR'
  assert_success
  assert_output --partial '${BADVAR: NOT FOUND}'
  assert_output --partial 'does not exist'
}

@test "envsubstitute -h prints usage" {
  run bin/envsubstitute -h
  assert_success
  assert_output --partial 'Usage:'
}

# Regression (#691 - substituted values were rescanned): each value below
# contains placeholder text, which must come out verbatim.

@test "envsubstitute does not rescan a %NAME% value that references itself" {
  SUBST_DELIM='%' FOO='%FOO%' run bin/envsubstitute 'x%FOO%y'
  assert_success
  assert_output 'x%FOO%y'
}

@test "envsubstitute does not expand a %WORD% inside a substituted value" {
  SUBST_DELIM='%' FOO='%BAR%' BAR=b run bin/envsubstitute 'x%FOO%y'
  assert_success
  assert_output 'x%BAR%y'
}

@test "envsubstitute does not expand a \$WORD inside a substituted value" {
  FOO='$BAR' BAR=b run bin/envsubstitute 'x${FOO}y'
  assert_success
  assert_output 'x$BARy'
}

@test "envsubstitute keeps an escaped \$NAME literal beside an expanded one" {
  NO_WARN=1 FOO=1 run bin/envsubstitute '$NOPE $FOO \$FOO'
  assert_success
  assert_output '$NOPE 1 \$FOO'
}

# Regression (#705 - no-placeholder input): the warning printed a literal
# '%s' instead of the input, and the run exited 1 though it printed the
# input unchanged, as envsubst does with nothing to substitute.

@test "envsubstitute passes input with no placeholder through and succeeds" {
  run --separate-stderr bin/envsubstitute 'plain text'
  assert_success
  assert_output 'plain text'
}

@test "envsubstitute names the input in the no-placeholder warning" {
  run --separate-stderr bin/envsubstitute 'plain text'
  # shellcheck disable=SC2154  # $stderr is set by run --separate-stderr
  [[ $stderr == *"found in string 'plain text'."* ]]
}

@test "envsubstitute with NO_WARN passes no-placeholder input silently" {
  NO_WARN=1 run --separate-stderr bin/envsubstitute 'plain text'
  assert_success
  assert_output 'plain text'
  [[ -z $stderr ]]
}

# Regression (#737 - an empty argument read stdin): '' is an argument, so it
# is processed as an empty template. stdin is a FIFO this test holds open for
# writing, so a read of it never sees EOF and hangs until timeout ends the
# run with 124.

@test "envsubstitute treats an explicit empty argument as an empty template" {
  local fifo="$BATS_TEST_TMPDIR/stdin" hold

  mkfifo "$fifo"
  exec {hold}<> "$fifo"

  run --separate-stderr timeout 5 bin/envsubstitute '' <&"$hold"

  exec {hold}<&-

  assert_success
  assert_output ''
}

# Regression (#746 - an empty template drew the no-placeholder warning): ''
# is asked for deliberately, so there is nothing to warn about.

@test "envsubstitute is quiet for an empty template" {
  run --separate-stderr bin/envsubstitute ''
  assert_success
  assert_output ''
  # shellcheck disable=SC2154  # $stderr is set by run --separate-stderr
  [[ -z $stderr ]]
}
