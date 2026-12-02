#!/usr/bin/env bats
# =============================================================================
# Unit tests for scripts/ensure_asset_name
#
# Run tests:
#   bats tests/scripts/ensure_asset_name_test.bats
# =============================================================================

setup() {
  TEST_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  PROJECT_DIR="$(cd "$TEST_DIR/../.." && pwd)"
  PROJECT_ROOT="$(cd "$PROJECT_DIR/../.." && pwd)"
  SCRIPT_PATH="$PROJECT_DIR/scripts/ensure_asset_name"
  NP_MOCKS_DIR="$PROJECT_DIR/tests/resources/np_mocks"

  source "$PROJECT_ROOT/testing/assertions.sh"

  export PATH="$NP_MOCKS_DIR:$PATH"
  export NP_MOCK_RESPONSE="$NP_MOCKS_DIR/scope/patch/success.json"
  export NP_MOCK_EXIT_CODE="0"
  export NP_CALLS="$BATS_TEST_TMPDIR/np_calls"
  unset STATIC_FILES_ASSET_NAME

  export STATIC_FILES_PHASE="scope-apply"
  export CONTEXT='{"scope": {"id": "7", "asset_name": null}}'
}

# Records every np call, then answers like the shared mock.
record_np_calls() {
  np() {
    echo "$*" >>"$NP_CALLS"
    command np "$@"
  }
  export -f np
}

@test "Should set asset_name to main on scope-apply when the scope has none" {
  record_np_calls

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "✅ asset_name=main"
  assert_contains "$(cat "$NP_CALLS")" 'scope patch --id 7 --body {"asset_name":"main"}'
}

@test "Should use STATIC_FILES_ASSET_NAME when set" {
  export STATIC_FILES_ASSET_NAME="web"
  record_np_calls

  run source "$SCRIPT_PATH"

  assert_contains "$(cat "$NP_CALLS")" '{"asset_name":"web"}'
}

@test "Should not touch a scope that already has an asset name" {
  export CONTEXT='{"scope": {"id": "7", "asset_name": "custom"}}'
  record_np_calls

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "asset_name=custom (already set)"
  assert_file_not_exists "$NP_CALLS"
}

@test "Should do nothing outside scope-apply" {
  for phase in deployment-apply deployment-delete scope-delete; do
    export STATIC_FILES_PHASE="$phase"
    record_np_calls

    run source "$SCRIPT_PATH"

    assert_equal "$status" "0"
    assert_file_not_exists "$NP_CALLS"
  done
}

@test "Should read the scope when the context does not carry asset_name" {
  export CONTEXT='{"scope": {"id": "7"}}'
  np() {
    echo "$*" >>"$NP_CALLS"
    case "$*" in
      "scope read"*) echo '{"id": 7, "asset_name": "from-api"}' ;;
      *) echo '{"success": true}' ;;
    esac
  }
  export -f np

  run source "$SCRIPT_PATH"

  assert_contains "$output" "asset_name=from-api (already set)"
  assert_equal "$(grep -c "scope patch" "$NP_CALLS")" "0"
}

@test "Should not patch blindly when the scope cannot be read" {
  export CONTEXT='{"scope": {"id": "7"}}'
  np() {
    echo "$*" >>"$NP_CALLS"
    case "$*" in
      "scope read"*) echo '{"error": "request failed with status 403"}' ;;
      *) echo '{"success": true}' ;;
    esac
  }
  export -f np

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "could not read scope 7"
  assert_equal "$(grep -c "scope patch" "$NP_CALLS")" "0"
}

@test "Should warn without failing when the patch is rejected" {
  export NP_MOCK_RESPONSE="$NP_MOCKS_DIR/scope/patch/auth_error.json"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "⚠️  Could not set the scope's asset name"
  assert_contains "$output" "Set 'Asset name' to 'main' in the scope's settings"
}

@test "Should warn without failing when np exits with an error" {
  export NP_MOCK_RESPONSE="$NP_MOCKS_DIR/scope/patch/unknown_error.json"
  export NP_MOCK_EXIT_CODE="1"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "⚠️  Could not set the scope's asset name"
}
