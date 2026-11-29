#!/usr/bin/env bats

# Tests for bin/mymcp dispatch + logging. Server launches are exercised against
# npx/docker PATH-stubs; DOTFILES is faked so logs land in a temp dir and the
# shared lib resolves.

load ../helpers/common

# --separate-stderr (the #696 stderr test) needs bats 1.5.
bats_require_minimum_version 1.5.0

setup() {
  load_bats_libs
  ROOT="$(dotfiles_root)"

  FAKE="$BATS_TEST_TMPDIR/dotfiles"
  mkdir -p "$FAKE"
  ln -s "$ROOT/lib" "$FAKE/lib"

  STUB="$(make_stub_dir)"
}

teardown() {
  rm -rf "$STUB"
}

@test "no arguments logs usage and exits 2" {
  run env DOTFILES="$FAKE" "$ROOT/bin/mymcp"
  assert_failure 2

  run cat "$FAKE"/.mymcp/mymcp-unknown-*.log
  assert_output --partial "[mymcp] Usage:"
}

# Regression (#746 - no argument was silent on stderr): the usage line goes
# to the terminal as well as the log, as for an unknown command.
@test "no arguments prints usage on stderr" {
  run --separate-stderr env DOTFILES="$FAKE" "$ROOT/bin/mymcp"
  assert_failure 2
  assert_regex "$stderr" '^\[mymcp\] Usage: mymcp <.+>$'
}

@test "an unknown command exits 2 and logs it" {
  run env DOTFILES="$FAKE" "$ROOT/bin/mymcp" bogus
  assert_failure 2

  run cat "$FAKE"/.mymcp/mymcp-bogus-*.log
  assert_output --partial "Unknown option: bogus"
}

# Regression (#737 - an unknown command was silent on stderr): a client that
# mistypes a server name is told so, as for a disabled server.
@test "an unknown command says so on stderr" {
  run --separate-stderr env DOTFILES="$FAKE" "$ROOT/bin/mymcp" bogus
  assert_failure 2
  assert_equal "$stderr" "[mymcp] Unknown option: bogus"
}

@test "context7 dispatches to npx with the latest package" {
  local keydir="$BATS_TEST_TMPDIR/projects/private_dotfiles/api-key"
  mkdir -p "$keydir"
  printf 'ctx7-fixture-key' > "$keydir/context7"

  make_stub "$STUB" npx
  run env PROJECTS_DIR="$BATS_TEST_TMPDIR/projects" DOTFILES="$FAKE" \
    "PATH=$STUB:$PATH" "$ROOT/bin/mymcp" context7
  assert_success

  run cat "$STUB/npx.args"
  assert_output "-y @upstash/context7-mcp@latest"
}

@test "serena dispatches to docker with the image, project mount, config volume, and stdio flags" {
  cat > "$STUB/docker" << EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$STUB/docker.args"
exit 0
EOF
  chmod +x "$STUB/docker"

  run env PROJECTS_DIR="$BATS_TEST_TMPDIR/projects" DOTFILES="$FAKE" \
    "PATH=$STUB:$PATH" "$ROOT/bin/mymcp" serena
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run --rm -i --pull=always -v $BATS_TEST_TMPDIR/projects:/workspaces/projects"
  assert_output --partial "-v $BATS_TEST_TMPDIR/projects:/workspaces/projects"
  assert_output --partial "-v serena-config:/workspaces/serena/config"
  assert_output --partial "ghcr.io/oraios/serena:latest serena start-mcp-server --transport stdio --enable-web-dashboard false"
}

@test "playwright dispatches to docker with the image, headless/isolated flags, and forwards extra args" {
  cat > "$STUB/docker" << EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$STUB/docker.args"
exit 0
EOF
  chmod +x "$STUB/docker"

  run env DOTFILES="$FAKE" "PATH=$STUB:$PATH" "$ROOT/bin/mymcp" playwright
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run --rm -i --pull=always mcr.microsoft.com/playwright/mcp:latest --headless --isolated"

  run env DOTFILES="$FAKE" "PATH=$STUB:$PATH" "$ROOT/bin/mymcp" playwright \
    --allowed-origins http://localhost:3000
  assert_success

  run cat "$STUB/docker.args"
  assert_output --partial "run --rm -i --pull=always mcr.microsoft.com/playwright/mcp:latest --headless --isolated --allowed-origins http://localhost:3000"
}

@test "xai-consult reads its grok key and execs the published server with it" {
  local keydir="$BATS_TEST_TMPDIR/projects/private_dotfiles/api-key"
  mkdir -p "$keydir"
  printf 'xai-fixture-key' > "$keydir/grok"

  # Fake Claude config dir holding the server. The stub reports which fixture
  # key arrived by name, never the value (see common.bash *Secret-bearing
  # stubs*).
  local cfg="$BATS_TEST_TMPDIR/claude"
  mkdir -p "$cfg/bin"
  make_script_stub "$cfg/bin" xai-consult-mcp "case \$XAI_API_KEY in
  xai-fixture-key) echo fixture > '$STUB/xai.env' ;;
  *) echo other > '$STUB/xai.env' ;;
esac"

  # -u: a key already exported in the calling shell would reach the server
  # whether or not mymcp exports it.
  run env -u XAI_API_KEY PROJECTS_DIR="$BATS_TEST_TMPDIR/projects" \
    DOTFILES="$FAKE" CLAUDE_CONFIG_DIR="$cfg" "$ROOT/bin/mymcp" xai-consult
  assert_success

  run cat "$STUB/xai.env"
  assert_output "fixture"

  # The launch line is logged; the key never is.
  run cat "$FAKE"/.mymcp/mymcp-xai-consult-*.log
  assert_output --partial "$cfg/bin/xai-consult-mcp"
  refute_output --partial "xai-fixture-key"
}

@test "xai-consult fails with a clear error when the server is not installed" {
  run env PROJECTS_DIR="$BATS_TEST_TMPDIR/projects" DOTFILES="$FAKE" \
    CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/no-claude" \
    "$ROOT/bin/mymcp" xai-consult
  assert_failure 1

  run cat "$FAKE"/.mymcp/mymcp-xai-consult-*.log
  assert_output --partial "xai-consult-mcp not found or not executable"
}

@test "xai-consult fails with a clear error when its grok key file is missing" {
  local cfg="$BATS_TEST_TMPDIR/claude"
  mkdir -p "$cfg/bin"
  make_stub "$cfg/bin" xai-consult-mcp

  run env PROJECTS_DIR="$BATS_TEST_TMPDIR/projects" DOTFILES="$FAKE" \
    CLAUDE_CONFIG_DIR="$cfg" "$ROOT/bin/mymcp" xai-consult
  assert_failure

  run cat "$FAKE"/.mymcp/mymcp-xai-consult-*.log
  assert_output --partial "api-key file not found"
  assert_file_not_exists "$cfg/bin/xai-consult-mcp.args"
}

# The github, snyk, spec-workflow and superhuman servers are disabled (#731 -
# unused MCP servers): asking for one says so on stderr, exits 2 like an
# unknown command, and launches nothing.
@test "a disabled server prints a disabled message and exits 2" {
  local server

  make_stub "$STUB" npx
  make_stub "$STUB" docker

  for server in github snyk spec_dashboard spec_client superhuman; do
    run --separate-stderr env DOTFILES="$FAKE" "PATH=$STUB:$PATH" \
      "$ROOT/bin/mymcp" "$server"
    assert_failure 2
    assert_equal "$stderr" "[mymcp] $server is disabled (#731 - unused MCP servers)"

    run cat "$FAKE"/.mymcp/mymcp-"$server"-*.log
    assert_output --partial "$server is disabled"
  done

  assert_file_not_exists "$STUB/npx.args"
  assert_file_not_exists "$STUB/docker.args"
}

@test "the usage line does not offer a disabled server" {
  local server

  run env DOTFILES="$FAKE" "$ROOT/bin/mymcp"
  assert_failure 2

  run cat "$FAKE"/.mymcp/mymcp-unknown-*.log
  assert_output --partial "[mymcp] Usage:"

  for server in github snyk spec_dashboard spec_client superhuman; do
    refute_output --regexp "[< ]${server}[ >]"
  done
}

# Regression (#696 - a leftover debug echo put the arguments on stderr).
@test "arguments are not echoed to stderr" {
  run --separate-stderr env DOTFILES="$FAKE" "$ROOT/bin/mymcp" bogus MYMCP_SENTINEL
  assert_failure 2
  refute_stderr --partial MYMCP_SENTINEL
}
