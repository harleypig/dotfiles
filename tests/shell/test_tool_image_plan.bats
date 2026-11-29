#!/usr/bin/env bats

# Guards .github/scripts/tool-image-plan, which decides what the tool-images
# workflow publishes. Two things matter: the input hash must ignore edits that
# cannot change the image (Dockerfile comments and blank lines) and catch
# every one that can, and the tag it picks must never be one that already
# exists. The registry is stubbed: curl serves the tag list, docker serves
# the label of the highest tag.

# Each @test runs in its own subshell, so the stub settings a test exports
# are meant to stay local to it; that is what SC2030/SC2031 report.
# shellcheck disable=SC2030,SC2031

load ../helpers/common

setup() {
  load_bats_libs
  ROOT="$(dotfiles_root)"
  PLAN="$ROOT/.github/scripts/tool-image-plan"

  CTX="$BATS_TEST_TMPDIR/ctx"
  mkdir -p "$CTX"
  printf '%s\n' '# syntax=docker/dockerfile:1' '# a header comment' '' \
    'FROM debian:13-slim' 'COPY run-tools /usr/local/bin/' \
    > "$CTX/Dockerfile"
  printf '%s\n' '#!/bin/sh' 'echo hi' > "$CTX/run-tools"
  chmod +x "$CTX/run-tools"

  STUB="$BATS_TEST_TMPDIR/stub"
  mkdir -p "$STUB"
  write_registry_stubs
}

#----------------------------------------------------------------------------
# curl answers the realm (token) request with $REALM_BODY / $REALM_CODE and
# the tag list with $TAGS_BODY / $TAGS_CODE; the script asks for the status
# with -w, so each reply ends with a newline and the code. Whether the
# fixture credential arrived on stdin is recorded by name, never by value.
write_registry_stubs() {
  # shellcheck disable=SC2016 # expanded when the stub runs, not here
  make_script_stub "$STUB" curl '
    printf "%s\n" "$*" >> "$STUB_DIR/curl.args"
    input=$(cat)
    if [[ $input == *fixture-credential* ]]; then
      echo cred-on-stdin >> "$STUB_DIR/curl.cred"
    fi
    if [[ $* == */token\?* ]]; then
      printf "%s\n%s" "${REALM_BODY-{\"token\":\"t\"\}}" "${REALM_CODE-200}"
    else
      printf "%s\n%s" "${TAGS_BODY-{\"tags\":[]\}}" "${TAGS_CODE-200}"
    fi
  '

  # shellcheck disable=SC2016 # expanded when the stub runs, not here
  make_script_stub "$STUB" docker '
    printf "%s\n" "$*" >> "$STUB_DIR/docker.args"
    if [[ -n ${INSPECT_ERR-} ]]; then
      echo "$INSPECT_ERR" >&2
      exit 1
    fi
    printf "%s\n" "${LABEL_JSON-{\"config\":{\"Labels\":null\}\}}"
  '
}

#----------------------------------------------------------------------------
# Run the script with the stubs first on PATH.
plan() {
  run env "PATH=$STUB:$PATH" "STUB_DIR=$STUB" "$PLAN" "$@"
}

#----------------------------------------------------------------------------
hash_of() {
  "$PLAN" hash "$CTX" "${1-}"
}

#----------------------------------------------------------------------------
# The JSON docker would print for an image carrying label value $1.
label_json() {
  printf '{"config":{"Labels":{"org.harleypig.inputs-sha256":"%s"}}}' "$1"
}

#----------------------------------------------------------------------------
tags_json() {
  local IFS=,
  local -a quoted=()
  local t

  for t in "$@"; do
    quoted+=("\"$t\"")
  done

  printf '{"name":"o/x","tags":[%s]}' "${quoted[*]}"
}

###############################################################################
# The input hash

@test "hash prints a sha256 hex digest" {
  run "$PLAN" hash "$CTX" ''
  assert_success
  assert_output --regexp '^[0-9a-f]{64}$'
}

@test "hash is unchanged by a comment-only Dockerfile edit" {
  before=$(hash_of)

  sed -i 's/a header comment/a reworded header comment/' "$CTX/Dockerfile"
  printf '%s\n' '   # an indented trailing comment' >> "$CTX/Dockerfile"

  assert_equal "$(hash_of)" "$before"
}

@test "hash is unchanged by adding or removing blank lines" {
  before=$(hash_of)

  sed -i 's/^FROM/\n\nFROM/' "$CTX/Dockerfile"
  printf '\n   \n' >> "$CTX/Dockerfile"

  assert_equal "$(hash_of)" "$before"
}

@test "hash changes when a FROM line changes" {
  before=$(hash_of)

  sed -i 's/debian:13-slim/debian:12-slim/' "$CTX/Dockerfile"

  [[ $(hash_of) != "$before" ]] || fail "a FROM change was not detected"
}

@test "hash changes when a parser directive changes" {
  before=$(hash_of)

  sed -i 's|dockerfile:1|dockerfile:1.9|' "$CTX/Dockerfile"

  [[ $(hash_of) != "$before" ]] || fail "a syntax directive was ignored"
}

@test "hash changes when another file in the context changes" {
  before=$(hash_of)

  printf '%s\n' '# a comment in run-tools is real content' >> "$CTX/run-tools"

  [[ $(hash_of) != "$before" ]] || fail "a run-tools change was not detected"
}

@test "hash changes when a context file's executable bit changes" {
  before=$(hash_of)

  chmod -x "$CTX/run-tools"

  [[ $(hash_of) != "$before" ]] || fail "a mode change was not detected"
}

@test "hash changes when the modules value changes" {
  before=$(hash_of 'Perl::Tidy@1')

  [[ $(hash_of 'Perl::Tidy@2') != "$before" ]] \
    || fail "a modules change was not detected"
}

@test "hash fails on a context that is not a directory" {
  run "$PLAN" hash "$BATS_TEST_TMPDIR/nope" ''
  assert_failure
}

###############################################################################
# Choosing the tag

@test "plan with no tag in the series builds <series>.0" {
  export TAGS_BODY
  TAGS_BODY=$(tags_json 0.6.1 1.1.0)

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.0'
  assert_line 'build=true'
}

@test "plan skips when the highest tag's label equals the input hash" {
  export TAGS_BODY LABEL_JSON
  TAGS_BODY=$(tags_json 1.0.0 1.0.1)
  LABEL_JSON=$(label_json "$(hash_of)")

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.1'
  assert_line 'build=false'
  run cat "$STUB/docker.args"
  assert_output --partial 'ghcr.io/o/x:1.0.1'
}

@test "plan builds the next patch when the label differs" {
  export TAGS_BODY LABEL_JSON
  TAGS_BODY=$(tags_json 1.0.0 1.0.1)
  LABEL_JSON=$(label_json deadbeef)

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.2'
  assert_line 'build=true'
  assert_line "hash=$(hash_of)"
}

@test "plan builds the next patch when the highest tag has no label" {
  export TAGS_BODY
  TAGS_BODY=$(tags_json 1.0.0 1.0.1)

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.2'
  assert_line 'build=true'
}

@test "plan orders patches numerically: 1.0.9 is followed by 1.0.10" {
  export TAGS_BODY LABEL_JSON
  TAGS_BODY=$(tags_json 1.0.10 1.0.9 1.0.2)
  LABEL_JSON=$(label_json deadbeef)

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.11'
  run cat "$STUB/docker.args"
  assert_output --partial 'ghcr.io/o/x:1.0.10'

  TAGS_BODY=$(tags_json 1.0.8 1.0.9)
  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.10'
}

@test "plan ignores tags that only look like the series" {
  export TAGS_BODY
  TAGS_BODY=$(tags_json 1.0.5-rc1 1.0.x 11.0.3 1.00.4 1.0.1.2)

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.0'
}

@test "plan reads an unknown repository as an empty series" {
  export TAGS_CODE=404 TAGS_BODY='{"errors":[{"code":"NAME_UNKNOWN"}]}'

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success
  assert_line 'tag=1.0.0'
  assert_line 'build=true'
}

# A fork PR's token is refused (#746). Naming <series>.0 there would claim a
# tag the series may already be past, so the plan names no tag and says why.
@test "plan reports a denied registry as unreadable, naming no tag" {
  local code

  for code in 401 403; do
    REALM_CODE=$code REALM_BODY='{"errors":[{"code":"DENIED"}]}' \
      plan plan ghcr.io/o/x 1.0 "$CTX" ''
    assert_success
    assert_line 'tag='
    assert_line 'build=true'
    assert_line --regexp '^reason=registry unreadable'
    assert_line "hash=$(hash_of)"

    TAGS_CODE=$code TAGS_BODY='{"errors":[{"code":"DENIED"}]}' \
      plan plan ghcr.io/o/x 1.0 "$CTX" ''
    assert_success
    assert_line 'tag='
    assert_line --regexp '^reason=registry unreadable'
  done
}

@test "plan fails on any other registry error rather than guess a tag" {
  export TAGS_CODE=500 TAGS_BODY='oops'

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_failure
  assert_output --partial 'cannot list tags'
  refute_line --partial 'tag='

  export TAGS_CODE=000 TAGS_BODY=''
  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_failure

  export TAGS_CODE=200 REALM_CODE=502 REALM_BODY='bad gateway'
  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_failure
}

@test "plan fails when the highest tag's label cannot be read" {
  export TAGS_BODY INSPECT_ERR='ERROR: 502 Bad Gateway'
  TAGS_BODY=$(tags_json 1.0.0)

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_failure
  refute_line --partial 'tag='
}

@test "plan rejects a series that is not dotted numbers" {
  plan plan ghcr.io/o/x '1.x' "$CTX" ''
  assert_failure

  plan plan ghcr.io/o/x '' "$CTX" ''
  assert_failure
}

@test "plan sends a registry credential on stdin, never on the command line" {
  export REGISTRY_USER=someone REGISTRY_PASSWORD=fixture-credential

  plan plan ghcr.io/o/x 1.0 "$CTX" ''
  assert_success

  run grep -c fixture-credential "$STUB/curl.args"
  assert_output 0
  assert [ -s "$STUB/curl.cred" ]
}

###############################################################################
# The pre-push guard

@test "absent succeeds only when the registry says not found" {
  export INSPECT_ERR='ERROR: ghcr.io/o/x:1.0.2: not found'

  plan absent ghcr.io/o/x:1.0.2
  assert_success
}

@test "absent fails when the tag exists" {
  plan absent ghcr.io/o/x:1.0.1
  assert_failure
  assert_output --partial 'already exists'
}

@test "absent fails on a denial or any other error" {
  export INSPECT_ERR='ERROR: denied: requested access to the resource is denied'

  plan absent ghcr.io/o/x:1.0.2
  assert_failure
  assert_output --partial 'cannot tell'
}
