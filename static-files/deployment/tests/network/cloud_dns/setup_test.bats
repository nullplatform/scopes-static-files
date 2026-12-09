#!/usr/bin/env bats
# =============================================================================
# Unit tests for network/cloud_dns/setup script
#
# Requirements:
#   - bats-core: brew install bats-core
#   - jq: brew install jq
#
# Run tests:
#   bats tests/network/cloud_dns/setup_test.bats
# =============================================================================

# Setup - runs before each test
setup() {
  TEST_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  PROJECT_DIR="$(cd "$TEST_DIR/../../.." && pwd)"
  PROJECT_ROOT="$(cd "$PROJECT_DIR/../.." && pwd)"
  SCRIPT_PATH="$PROJECT_DIR/network/cloud_dns/setup"
  RESOURCES_DIR="$PROJECT_DIR/tests/resources"
  GCP_MOCKS_DIR="$RESOURCES_DIR/gcp_mocks"
  NP_MOCKS_DIR="$RESOURCES_DIR/np_mocks"

  # Load shared test utilities
  source "$PROJECT_ROOT/testing/assertions.sh"

  # Mock np on PATH; the GCP REST helper is injected through $GCP_API
  export PATH="$NP_MOCKS_DIR:$PATH"
  export GCP_API="$GCP_MOCKS_DIR/gcp_api"
  export GCP_API_MOCK_RESPONSE="$GCP_MOCKS_DIR/dns_zone/success.json"
  export GCP_API_MOCK_EXIT_CODE="0"
  export GCP_API_MOCK_CALLS="$BATS_TEST_TMPDIR/gcp_api_calls"

  unset GCP_PROJECT TOFU_ACTION

  # Load context with dns zone config via scope-configurations provider
  export CONTEXT='{
    "application": {"slug": "automation"},
    "scope": {"slug": "development-tools", "id": "7"},
    "providers": {
      "scope-configurations": {
        "provider": {
          "gcp_project": "my-project"
        },
        "network": {
          "gcp_dns_zone_name": "example-com"
        }
      },
      "cloud-providers": {
        "networking": {
          "public_dns_zone_name": "other-zone"
        }
      }
    }
  }'

  # Initialize TOFU_VARIABLES with existing keys to verify script merges (not replaces)
  export TOFU_VARIABLES='{
    "application_slug": "automation",
    "scope_slug": "development-tools",
    "scope_id": "7"
  }'

  export MODULES_TO_USE=""

  # Set default np scope patch mock (success)
  export NP_MOCK_RESPONSE="$NP_MOCKS_DIR/scope/patch/success.json"
  export NP_MOCK_EXIT_CODE="0"
}

# =============================================================================
# Helper functions
# =============================================================================
run_cloud_dns_setup() {
  source "$SCRIPT_PATH"
}

set_gcp_api_mock() {
  export GCP_API_MOCK_RESPONSE="$1"
  export GCP_API_MOCK_EXIT_CODE="${2:-0}"
}

# =============================================================================
# Test: Required configuration
# =============================================================================
@test "Should fail when dns_zone_name is not present in context" {
  export CONTEXT='{
    "application": {"slug": "automation"},
    "scope": {"slug": "development-tools"},
    "providers": {
      "scope-configurations": {"network": {}},
      "cloud-providers": {"networking": {}}
    }
  }'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ dns_zone_name is not configured"
  assert_contains "$output" "🔧 How to fix:"
  assert_contains "$output" "network.gcp_dns_zone_name"
}

@test "Should fall back to the cloud-providers zone name" {
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.providers["scope-configurations"].network.gcp_dns_zone_name)')

  run_cloud_dns_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .network_dns_zone_name)" "other-zone"
}

@test "Should fail when no project is configured for the zone" {
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.providers["scope-configurations"].provider)')

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ dns_project is not configured"
  assert_contains "$output" "provider.gcp_project"
}

@test "Should use network.gcp_dns_project when the zone lives in another project" {
  export CONTEXT=$(echo "$CONTEXT" | jq '.providers["scope-configurations"].network.gcp_dns_project = "dns-project"')

  run_cloud_dns_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .network_dns_project)" "dns-project"
  assert_contains "$(cat "$GCP_API_MOCK_CALLS")" "GET https://dns.googleapis.com/dns/v1/projects/dns-project/managedZones/example-com"
}

@test "Should fall back to the GCP_PROJECT env var for the zone project" {
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.providers["scope-configurations"].provider)')
  export GCP_PROJECT="env-project"

  run_cloud_dns_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .network_dns_project)" "env-project"
}

# =============================================================================
# Test: Managed zone lookup errors
# =============================================================================
@test "Should fail if the managed zone does not exist" {
  set_gcp_api_mock "$GCP_MOCKS_DIR/dns_zone/not_found.txt" 1

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "   ❌ Failed to fetch Cloud DNS managed zone information"
  assert_contains "$output" "  🔎 Error: Managed zone 'example-com' does not exist in project 'my-project'"
  assert_contains "$output" "    • The zone name is incorrect (it is the managed zone resource name, not the domain)"
  assert_contains "$output" "    • List the zones: gcloud dns managed-zones list --project my-project"
}

@test "Should fail if lacking permissions to read the managed zone" {
  set_gcp_api_mock "$GCP_MOCKS_DIR/dns_zone/access_denied.txt" 1

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "  🔒 Error: Permission denied when reading Cloud DNS"
  assert_contains "$output" "    • Grant roles/dns.admin on the managed zone to the agent's principal (specs/requirements/gcp)"
}

@test "Should fail if GCP credentials are not available" {
  set_gcp_api_mock "$GCP_MOCKS_DIR/dns_zone/credentials_error.txt" 2

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "  🔑 Error: GCP credentials issue"
  assert_contains "$output" "    • Check Workload Identity is enabled on the cluster and the node pool"
}

@test "Should handle unknown error getting the managed zone" {
  set_gcp_api_mock "$GCP_MOCKS_DIR/dns_zone/unknown_error.txt" 1

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "  📋 Error details:"
  assert_contains "$output" "Internal error encountered."
}

@test "Should fail if the managed zone is private" {
  set_gcp_api_mock "$GCP_MOCKS_DIR/dns_zone/private.json"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ Managed zone 'example-com' is private"
  assert_contains "$output" "    • Set 'network.gcp_dns_zone_name' to the public managed zone"
}

@test "Should handle missing dnsName in the managed zone response" {
  set_gcp_api_mock "$GCP_MOCKS_DIR/dns_zone/empty_dns_name.json"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ Failed to extract domain name from managed zone response"
}

# =============================================================================
# Test: Scope patch
# =============================================================================
@test "Should set the scope domain from the zone's domain" {
  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "📝 Setting scope domain to 'automation-development-tools.example.com'..."
  assert_contains "$output" "✅ Scope domain set successfully"
}

@test "Should handle auth error updating scope domain" {
  set_np_mock "$NP_MOCKS_DIR/scope/patch/auth_error.json" 1

  run source "$SCRIPT_PATH"

  assert_contains "$output" "   ❌ Failed to update scope domain"
  assert_contains "$output" "  🔒 Error: Permission denied"
}

@test "Should handle unknown error updating scope domain" {
  set_np_mock "$NP_MOCKS_DIR/scope/patch/unknown_error.json" 1

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "   ❌ Failed to update scope domain"
  assert_contains "$output" "  📋 Error details:"
}

@test "Should not set the scope domain when destroying" {
  export TOFU_ACTION="destroy"
  # Any np call fails: the setup must not make one.
  set_np_mock "$NP_MOCKS_DIR/scope/patch/unknown_error.json" 1

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_contains "$output" "⏭️  Not setting the scope domain: the scope's resources are being destroyed"
}

# =============================================================================
# Test: TOFU_VARIABLES - verifies the entire JSON structure
# =============================================================================
@test "Should add network variables to TOFU_VARIABLES" {
  run_cloud_dns_setup

  local expected='{
  "application_slug": "automation",
  "scope_slug": "development-tools",
  "scope_id": "7",
  "network_dns_zone_name": "example-com",
  "network_dns_project": "my-project",
  "network_domain": "example.com",
  "network_subdomain": "automation-development-tools"
}'

  assert_json_equal "$TOFU_VARIABLES" "$expected" "TOFU_VARIABLES"
}

# =============================================================================
# Test: MODULES_TO_USE
# =============================================================================
@test "Should register the provider in the MODULES_TO_USE variable when it's empty" {
  run_cloud_dns_setup

  assert_equal "$MODULES_TO_USE" "$PROJECT_DIR/network/cloud_dns/modules"
}

@test "Should append the provider in the MODULES_TO_USE variable when it's not empty" {
  export MODULES_TO_USE="existing/module"

  run_cloud_dns_setup

  assert_equal "$MODULES_TO_USE" "existing/module,$PROJECT_DIR/network/cloud_dns/modules"
}
