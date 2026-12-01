#!/usr/bin/env bats
# =============================================================================
# Unit tests for distribution/cloud_cdn/setup script
#
# Requirements:
#   - bats-core: brew install bats-core
#   - jq: brew install jq
#
# Run tests:
#   bats tests/distribution/cloud_cdn/setup_test.bats
# =============================================================================

setup() {
  TEST_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  PROJECT_DIR="$(cd "$TEST_DIR/../../.." && pwd)"
  PROJECT_ROOT="$(cd "$PROJECT_DIR/../.." && pwd)"
  SCRIPT_PATH="$PROJECT_DIR/distribution/cloud_cdn/setup"

  source "$PROJECT_ROOT/testing/assertions.sh"

  unset GCP_ASSETS_BUCKET STATIC_FILES_PHASE

  export CONTEXT='{
    "application": {"slug": "automation"},
    "scope": {"slug": "development-tools", "id": "7"},
    "asset": {"url": "gs://my-assets/frontends/123/456"},
    "providers": {
      "scope-configurations": {
        "distribution": {
          "gcp_assets_bucket": "my-assets"
        }
      }
    }
  }'

  export TOFU_VARIABLES='{
    "application_slug": "automation",
    "scope_slug": "development-tools",
    "scope_id": "7"
  }'

  export MODULES_TO_USE=""
}

run_cloud_cdn_setup() {
  source "$SCRIPT_PATH"
}

set_asset_url() {
  export CONTEXT=$(echo "$CONTEXT" | jq --arg url "$1" '.asset.url = $url')
}

set_distribution() {
  export CONTEXT=$(echo "$CONTEXT" | jq --argjson d "$1" '.providers["scope-configurations"].distribution += $d')
}

# =============================================================================
# Test: Asset URL formats (deployment phases)
# =============================================================================
@test "Should parse a gs:// asset URL" {
  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_bucket_name)" "my-assets"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_path_prefix)" "/frontends/123/456"
}

@test "Should parse a storage.googleapis.com asset URL" {
  set_asset_url "https://storage.googleapis.com/my-assets/frontends/123/456"

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_bucket_name)" "my-assets"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_path_prefix)" "/frontends/123/456"
}

@test "Should parse a storage.cloud.google.com asset URL" {
  set_asset_url "https://storage.cloud.google.com/my-assets/frontends/123/456"

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_path_prefix)" "/frontends/123/456"
}

@test "Should serve the bucket root when the asset URL has no prefix" {
  set_asset_url "gs://my-assets"

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_path_prefix)" "/"
}

@test "Should fail on an asset URL that is not a Cloud Storage location" {
  set_asset_url "s3://my-assets/frontends/123/456"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ Could not extract the bucket from asset URL: s3://my-assets/frontends/123/456"
  assert_contains "$output" "Register the asset with 'gs://<bucket>/<prefix>'"
}

@test "Should fail when the asset is in another bucket than the configured one" {
  set_asset_url "gs://other-bucket/frontends/123/456"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ The asset is in bucket 'other-bucket', but the scope serves 'my-assets'"
}

@test "Should accept any bucket on deployments when none is configured" {
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.providers["scope-configurations"].distribution.gcp_assets_bucket)')
  set_asset_url "gs://other-bucket/frontends/1/2"

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_bucket_name)" "other-bucket"
}

# =============================================================================
# Test: Scope phases (no asset)
# =============================================================================
@test "Should use a placeholder prefix on scope-apply" {
  export STATIC_FILES_PHASE="scope-apply"
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.asset)')

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_bucket_name)" "my-assets"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_path_prefix)" "/_not-deployed/automation-development-tools-7"
}

@test "Should fail on scope-apply without an assets bucket" {
  export STATIC_FILES_PHASE="scope-apply"
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.asset) | del(.providers["scope-configurations"].distribution.gcp_assets_bucket)')

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ gcp_assets_bucket is missing"
  assert_contains "$output" "Set distribution.gcp_assets_bucket in the scope-configurations provider"
}

@test "Should take the assets bucket from GCP_ASSETS_BUCKET" {
  export STATIC_FILES_PHASE="scope-apply"
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.asset) | del(.providers["scope-configurations"].distribution.gcp_assets_bucket)')
  export GCP_ASSETS_BUCKET="env-assets"

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_bucket_name)" "env-assets"
}

@test "Should still delete a scope without an assets bucket" {
  export STATIC_FILES_PHASE="scope-delete"
  export CONTEXT=$(echo "$CONTEXT" | jq 'del(.asset) | del(.providers["scope-configurations"].distribution.gcp_assets_bucket)')

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
}

# =============================================================================
# Test: Cache TTLs
# =============================================================================
@test "Should default the TTLs to 3600 (edge) and 60 (browser)" {
  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_default_ttl)" "3600"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_client_ttl)" "60"
}

@test "Should take the TTLs from the scope configuration" {
  set_distribution '{"gcp_default_ttl": 86400, "gcp_client_ttl": 300}'

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq '.distribution_default_ttl')" "86400"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq '.distribution_client_ttl')" "300"
}

@test "Should reject a TTL that is not a whole number of seconds" {
  set_distribution '{"gcp_default_ttl": "1h"}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ gcp_default_ttl must be an integer number of seconds between 0 and 31536000, got '1h'"
}

@test "Should reject a browser TTL longer than the edge TTL" {
  set_distribution '{"gcp_default_ttl": 60, "gcp_client_ttl": 120}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ gcp_client_ttl (120) cannot be longer than gcp_default_ttl (60)"
}

# =============================================================================
# Test: TOFU_VARIABLES - verifies the entire JSON structure
# =============================================================================
@test "Should add distribution variables to TOFU_VARIABLES" {
  run_cloud_cdn_setup

  local gcp_api
  gcp_api="$(cd "$PROJECT_DIR/../utils" && pwd)/gcp_api"

  local expected
  expected=$(jq -n --arg gcp_api "$gcp_api" '{
    "application_slug": "automation",
    "scope_slug": "development-tools",
    "scope_id": "7",
    "distribution_bucket_name": "my-assets",
    "distribution_app_name": "automation-development-tools-7",
    "distribution_path_prefix": "/frontends/123/456",
    "distribution_default_ttl": 3600,
    "distribution_client_ttl": 60,
    "distribution_gcp_api": $gcp_api,
    "distribution_assets_path": "/assets/",
    "distribution_shared_assets": false,
    "distribution_invalidation_delay": 300,
    "distribution_deployment_id": ""
  }')

  assert_json_equal "$TOFU_VARIABLES" "$expected" "TOFU_VARIABLES"
}

@test "Should pass an absolute path to an executable gcp_api" {
  run_cloud_cdn_setup

  local gcp_api
  gcp_api=$(echo "$TOFU_VARIABLES" | jq -r .distribution_gcp_api)

  assert_equal "${gcp_api:0:1}" "/"
  assert_true "$([ -x "$gcp_api" ] && echo true || echo false)" "gcp_api is executable"
}

# =============================================================================
# Test: MODULES_TO_USE
# =============================================================================
@test "Should register the distribution in the MODULES_TO_USE variable when it's empty" {
  run_cloud_cdn_setup

  assert_equal "$MODULES_TO_USE" "$PROJECT_DIR/distribution/cloud_cdn/modules"
}

@test "Should append the distribution in the MODULES_TO_USE variable when it's not empty" {
  export MODULES_TO_USE="existing/module"

  run_cloud_cdn_setup

  assert_equal "$MODULES_TO_USE" "existing/module,$PROJECT_DIR/distribution/cloud_cdn/modules"
}

# =============================================================================
# Test: Assets path, shared assets and invalidation delay
# =============================================================================
@test "Should pass the deployment id so every deployment invalidates the cache" {
  export CONTEXT=$(echo "$CONTEXT" | jq '.deployment = {"id": 789}')

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_deployment_id)" "789"
}

@test "Should take the assets path, shared assets and delay from the configuration" {
  set_distribution '{"gcp_assets_path": "/static/", "gcp_shared_assets": true, "gcp_invalidation_delay": 240}'

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq -r .distribution_assets_path)" "/static/"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq '.distribution_shared_assets')" "true"
  assert_equal "$(echo "$TOFU_VARIABLES" | jq '.distribution_invalidation_delay')" "240"
}

@test "Should accept shared assets as a string" {
  set_distribution '{"gcp_shared_assets": "true"}'

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq '.distribution_shared_assets')" "true"
}

@test "Should reject an assets path that does not end with a slash" {
  set_distribution '{"gcp_assets_path": "/assets"}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ gcp_assets_path must start and end with '/'"
}

@test "Should reject an invalidation delay over 30 minutes" {
  set_distribution '{"gcp_invalidation_delay": 3600}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ gcp_invalidation_delay must be an integer number of seconds between 0 and 1800"
}

@test "Should allow a single invalidation with a zero delay" {
  set_distribution '{"gcp_invalidation_delay": 0}'

  run_cloud_cdn_setup

  assert_equal "$(echo "$TOFU_VARIABLES" | jq '.distribution_invalidation_delay')" "0"
}

