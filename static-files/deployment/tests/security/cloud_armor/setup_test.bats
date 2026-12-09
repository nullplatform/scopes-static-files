#!/usr/bin/env bats
# =============================================================================
# Unit tests for security/cloud_armor/setup script
#
# Run tests:
#   bats tests/security/cloud_armor/setup_test.bats
# =============================================================================

setup() {
  TEST_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  PROJECT_DIR="$(cd "$TEST_DIR/../../.." && pwd)"
  PROJECT_ROOT="$(cd "$PROJECT_DIR/../.." && pwd)"
  SCRIPT_PATH="$PROJECT_DIR/security/cloud_armor/setup"

  source "$PROJECT_ROOT/testing/assertions.sh"

  # Stand-in for utils/gcp_api: answers with $GCP_API_STATUS / $GCP_API_BODY
  # and records every call.
  export GCP_API="$BATS_TEST_TMPDIR/gcp_api"
  export GCP_API_CALLS="$BATS_TEST_TMPDIR/calls"
  export GCP_API_STATUS=200
  export GCP_API_BODY='{"name": "only-office-ips", "type": "CLOUD_ARMOR_EDGE"}'
  cat > "$GCP_API" <<'STUB'
#!/bin/bash
echo "$1 $2" >> "$GCP_API_CALLS"
if [ "$GCP_API_STATUS" = 200 ]; then
  echo "$GCP_API_BODY"
  exit 0
fi
echo "HTTP $GCP_API_STATUS" >&2
echo "$GCP_API_BODY" >&2
exit 1
STUB
  chmod +x "$GCP_API"

  export CONTEXT='{
    "application": {"slug": "automation"},
    "scope": {"slug": "development-tools", "id": "7"},
    "providers": {
      "scope-configurations": {
        "provider": {"gcp_project": "my-project"},
        "security": {
          "gcp_security": "cloud_armor",
          "gcp_cloud_armor_policy": "only-office-ips"
        }
      }
    }
  }'

  export TOFU_VARIABLES='{
    "application_slug": "automation"
  }'

  export MODULES_TO_USE=""
}

run_cloud_armor_setup() {
  source "$SCRIPT_PATH"
}

@test "Should read the policy name from the scope configuration" {
  run_cloud_armor_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.security_cloud_armor_policy_name')" "only-office-ips"
}

@test "Should look the policy up in the scope's project" {
  run_cloud_armor_setup

  assert_equal "$(cat "$GCP_API_CALLS")" "GET https://compute.googleapis.com/compute/v1/projects/my-project/global/securityPolicies/only-office-ips"
}

@test "Should fail when the policy name is not configured" {
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.providers["scope-configurations"].security.gcp_cloud_armor_policy)')

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ security.gcp_cloud_armor_policy is not set"
  assert_contains "$output" "Or change 'security.gcp_security' to 'none' to skip Cloud Armor"
}

@test "Should reject a policy given as a full path" {
  export CONTEXT=$(echo "$CONTEXT" | jq '.providers["scope-configurations"].security.gcp_cloud_armor_policy = "projects/p/global/securityPolicies/only-office-ips"')

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ security.gcp_cloud_armor_policy must be the name of a Cloud Armor policy"
}

@test "Should fail with guidance when the policy does not exist" {
  export GCP_API_STATUS=404 GCP_API_BODY='{"error": {"code": 404}}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ Cloud Armor policy 'only-office-ips' was not found in project 'my-project'"
  assert_contains "$output" "gcloud compute security-policies create only-office-ips --type=CLOUD_ARMOR_EDGE --project=my-project"
}

@test "Should fail with a permission hint when the policy cannot be read" {
  export GCP_API_STATUS=403 GCP_API_BODY='{"error": {"code": 403}}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "🔒 Error: Permission denied when reading the Cloud Armor policy"
}

@test "Should show the error details on an unexpected failure" {
  export GCP_API_STATUS=500 GCP_API_BODY='Backend exploded'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ Failed to read the Cloud Armor policy"
  assert_contains "$output" "Backend exploded"
}

@test "Should reject a backend security policy" {
  export GCP_API_BODY='{"name": "only-office-ips", "type": "CLOUD_ARMOR"}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "is of type 'CLOUD_ARMOR', not CLOUD_ARMOR_EDGE"
}

@test "Should add security variables to TOFU_VARIABLES" {
  run_cloud_armor_setup

  local expected='{
  "application_slug": "automation",
  "security_cloud_armor_policy_name": "only-office-ips"
}'

  assert_json_equal "$TOFU_VARIABLES" "$expected" "TOFU_VARIABLES"
}

@test "Should register the module in MODULES_TO_USE when it's empty" {
  run_cloud_armor_setup

  assert_equal "$MODULES_TO_USE" "$PROJECT_DIR/security/cloud_armor/modules"
}

@test "Should append the module to MODULES_TO_USE when it's not empty" {
  export MODULES_TO_USE="existing/module"

  run_cloud_armor_setup

  assert_equal "$MODULES_TO_USE" "existing/module,$PROJECT_DIR/security/cloud_armor/modules"
}
