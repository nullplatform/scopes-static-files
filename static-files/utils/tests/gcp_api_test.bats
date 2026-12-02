#!/usr/bin/env bats
# =============================================================================
# Unit tests for utils/gcp_api
#
# curl is mocked with an exported function: the metadata server answers the
# token request and the API answers with GCP_API_TEST_CODE / GCP_API_TEST_BODY.
#
# Run tests:
#   bats utils/tests/gcp_api_test.bats
# =============================================================================

setup() {
  export PROJECT_ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  source "$PROJECT_ROOT/testing/assertions.sh"
  export HELPER="$BATS_TEST_DIRNAME/../gcp_api"
  export CALLS_FILE="$BATS_TEST_TMPDIR/curl_calls"

  unset GCP_ACCESS_TOKEN
  export GCP_API_TEST_CODE="200"
  export GCP_API_TEST_BODY='{"name":"my-zone"}'
  export GCP_METADATA_FAILS=""

  curl() {
    echo "$*" >>"$CALLS_FILE"
    case "$*" in
      *metadata.google.internal*)
        [ -n "$GCP_METADATA_FAILS" ] && return 7
        echo '{"access_token":"metadata-token","expires_in":3599}'
        return 0
        ;;
    esac
    # API call: write the body where -o points and print the code (-w).
    local out=""
    while [ $# -gt 0 ]; do
      if [ "$1" = "-o" ]; then out="$2"; shift; fi
      shift
    done
    printf '%s' "$GCP_API_TEST_BODY" >"$out"
    printf '%s' "$GCP_API_TEST_CODE"
  }
  export -f curl
}

@test "gcp_api: prints the body and exits 0 on 2xx" {
  run "$HELPER" GET "https://dns.googleapis.com/dns/v1/projects/p/managedZones/z"

  assert_equal "$status" "0"
  assert_equal "$output" '{"name":"my-zone"}'
}

@test "gcp_api: uses a token from the metadata server" {
  run "$HELPER" GET "https://example.googleapis.com/x"

  assert_equal "$status" "0"
  assert_contains "$(cat "$CALLS_FILE")" "Metadata-Flavor: Google"
  assert_contains "$(cat "$CALLS_FILE")" "Authorization: Bearer metadata-token"
}

@test "gcp_api: prefers GCP_ACCESS_TOKEN and skips the metadata server" {
  export GCP_ACCESS_TOKEN="local-token"

  run "$HELPER" GET "https://example.googleapis.com/x"

  assert_equal "$status" "0"
  assert_contains "$(cat "$CALLS_FILE")" "Authorization: Bearer local-token"
  assert_equal "$(grep -c metadata.google.internal "$CALLS_FILE")" "0"
}

@test "gcp_api: exits 2 when the metadata server gives no token" {
  export GCP_METADATA_FAILS="1"

  run "$HELPER" GET "https://example.googleapis.com/x"

  assert_equal "$status" "2"
  assert_contains "$output" "GCP_CREDENTIALS_UNAVAILABLE"
}

@test "gcp_api: exits 1 with the HTTP code and body on an API error" {
  export GCP_API_TEST_CODE="404"
  export GCP_API_TEST_BODY='{"error":{"code":404,"message":"The managed zone was not found."}}'

  run "$HELPER" GET "https://dns.googleapis.com/dns/v1/projects/p/managedZones/z"

  assert_equal "$status" "1"
  assert_contains "$output" "HTTP 404"
  assert_contains "$output" "The managed zone was not found."
}

@test "gcp_api: sends a JSON body on POST" {
  run "$HELPER" POST "https://compute.googleapis.com/x/invalidateCache" '{"path":"/*"}'

  assert_equal "$status" "0"
  assert_contains "$(cat "$CALLS_FILE")" "Content-Type: application/json"
  assert_contains "$(cat "$CALLS_FILE")" '{"path":"/*"}'
}

@test "gcp_api: never prints the token" {
  export GCP_API_TEST_CODE="403"
  export GCP_API_TEST_BODY='{"error":{"code":403}}'

  run "$HELPER" GET "https://example.googleapis.com/x"

  assert_equal "$(echo "$output" | grep -c metadata-token)" "0"
}

@test "gcp_api: fails with usage when arguments are missing" {
  run "$HELPER" GET

  assert_equal "$status" "1"
  assert_contains "$output" "usage: gcp_api"
}
