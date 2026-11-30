#!/usr/bin/env bats
# =============================================================================
# Unit tests for provider/gcp/setup script
#
# Requirements:
#   - bats-core: brew install bats-core
#   - jq: brew install jq
#
# Run tests:
#   bats tests/provider/gcp/setup_test.bats
# =============================================================================

setup() {
	TEST_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
	PROJECT_DIR="$(cd "$TEST_DIR/../../.." && pwd)"
	PROJECT_ROOT="$(cd "$PROJECT_DIR/../.." && pwd)"
	SCRIPT_PATH="$PROJECT_DIR/provider/gcp/setup"

	source "$PROJECT_ROOT/testing/assertions.sh"

	# Env var fallbacks (no CONTEXT in unit tests)
	export GCP_PROJECT="my-project"
	export GCP_REGION="us-east1"
	export TOFU_PROVIDER_BUCKET="my-terraform-state-bucket"

	# Base tofu variables
	export TOFU_VARIABLES='{
	"application_slug": "automation",
	"scope_slug": "development-tools",
	"scope_id": "7"
	}'

	export TOFU_INIT_VARIABLES=""
	export MODULES_TO_USE=""
}

# =============================================================================
# Helper functions
# =============================================================================
run_gcp_setup() {
	source "$SCRIPT_PATH"
}

# =============================================================================
# Test: Required environment variables (via env var fallback)
# =============================================================================
@test "Should fail when gcp_project is not available" {
	unset GCP_PROJECT

	run source "$SCRIPT_PATH"

	assert_equal "$status" "1"
	assert_contains "$output" "❌ gcp_project is missing"
	assert_contains "$output" "🔧 How to fix:"
	assert_contains "$output" "provider.gcp_project"
}

@test "Should fail when gcp_region is not available" {
	unset GCP_REGION

	run source "$SCRIPT_PATH"

	assert_equal "$status" "1"
	assert_contains "$output" "❌ gcp_region is missing"
	assert_contains "$output" "🔧 How to fix:"
	assert_contains "$output" "provider.gcp_region"
}

@test "Should fail when gcp_state_bucket is not available" {
	unset TOFU_PROVIDER_BUCKET

	run source "$SCRIPT_PATH"

	assert_equal "$status" "1"
	assert_contains "$output" "❌ gcp_state_bucket is missing"
	assert_contains "$output" "🔧 How to fix:"
	assert_contains "$output" "provider.gcp_state_bucket"
}

@test "Should report all the variables that are not set" {
	unset GCP_PROJECT
	unset GCP_REGION
	unset TOFU_PROVIDER_BUCKET

	run source "$SCRIPT_PATH"

	assert_equal "$status" "1"
	assert_contains "$output" "❌ gcp_project is missing"
	assert_contains "$output" "❌ gcp_region is missing"
	assert_contains "$output" "❌ gcp_state_bucket is missing"
	assert_contains "$output" "provider.gcp_project"
	assert_contains "$output" "provider.gcp_region"
	assert_contains "$output" "provider.gcp_state_bucket"
}

# =============================================================================
# Test: Resolve from scope-configurations provider (CONTEXT)
# =============================================================================
@test "Should resolve values from scope-configurations provider in CONTEXT" {
	unset GCP_PROJECT
	unset GCP_REGION
	unset TOFU_PROVIDER_BUCKET

	export CONTEXT='{
	"providers": {
		"scope-configurations": {
		"provider": {
			"gcp_project": "provider-project",
			"gcp_region": "southamerica-east1",
			"gcp_state_bucket": "provider-bucket"
		}
		}
	}
	}'

	run_gcp_setup

	assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.gcp_provider.project')" "provider-project"
	assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.gcp_provider.region')" "southamerica-east1"
	assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.gcp_provider.state_bucket')" "provider-bucket"
}

@test "Should prefer provider values over env vars" {
	export CONTEXT='{
	"providers": {
		"scope-configurations": {
		"provider": {
			"gcp_project": "provider-project",
			"gcp_region": "southamerica-east1",
			"gcp_state_bucket": "provider-bucket"
		}
		}
	}
	}'

	run_gcp_setup

	assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.gcp_provider.project')" "provider-project"
	assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.gcp_provider.region')" "southamerica-east1"
	assert_equal "$(echo "$TOFU_VARIABLES" | jq -r '.gcp_provider.state_bucket')" "provider-bucket"
}

# =============================================================================
# Test: TOFU_VARIABLES - verifies the entire JSON structure
# =============================================================================
@test "Should add gcp_provider field to TOFU_VARIABLES" {
	run_gcp_setup

	local expected='{
	"application_slug": "automation",
	"scope_slug": "development-tools",
	"scope_id": "7",
	"gcp_provider": {
	"project": "my-project",
	"region": "us-east1",
	"state_bucket": "my-terraform-state-bucket"
	},
	"provider_resource_tags_json": {}
	}'

	assert_json_equal "$TOFU_VARIABLES" "$expected" "TOFU_VARIABLES"
}

@test "Should add provider_resource_tags_json to TOFU_VARIABLES" {
	export RESOURCE_TAGS_JSON='{"nullplatform": "true", "account": "playground"}'

	run_gcp_setup

	local expected='{
	"application_slug": "automation",
	"scope_slug": "development-tools",
	"scope_id": "7",
	"gcp_provider": {
	"project": "my-project",
	"region": "us-east1",
	"state_bucket": "my-terraform-state-bucket"
	},
	"provider_resource_tags_json": {"nullplatform": "true", "account": "playground"}
	}'

	assert_json_equal "$TOFU_VARIABLES" "$expected" "TOFU_VARIABLES"
}

# =============================================================================
# Test: TOFU_INIT_VARIABLES - backend configuration
# =============================================================================
@test "Should add GCS bucket configuration to TOFU_INIT_VARIABLES" {
	run_gcp_setup

	assert_contains "$TOFU_INIT_VARIABLES" "-backend-config=bucket=my-terraform-state-bucket"
}

@test "Should only add the bucket: the gcs backend takes no region or lockfile setting" {
	run_gcp_setup

	assert_equal "$TOFU_INIT_VARIABLES" " -backend-config=bucket=my-terraform-state-bucket"
}

@test "Should append to TOFU_INIT_VARIABLES when previous settings are present" {
	export TOFU_INIT_VARIABLES="-backend-config=prefix=some/key"

	run_gcp_setup

	assert_equal "$TOFU_INIT_VARIABLES" "-backend-config=prefix=some/key -backend-config=bucket=my-terraform-state-bucket"
}

# =============================================================================
# Test: MODULES_TO_USE
# =============================================================================
@test "Should register the provider in the MODULES_TO_USE variable when it's empty" {
	run_gcp_setup

	assert_equal "$MODULES_TO_USE" "$PROJECT_DIR/provider/gcp/modules"
}

@test "Should append the provider in the MODULES_TO_USE variable when it's not empty" {
	export MODULES_TO_USE="existing/module"

	run_gcp_setup

	assert_equal "$MODULES_TO_USE" "existing/module,$PROJECT_DIR/provider/gcp/modules"
}
