#!/usr/bin/env bats
# =============================================================================
# Unit tests for instance/list_instances
#
# A static scope has no pods: what runs is the CloudFront distribution (AWS) or
# the load balancer (GCP), so that is the single instance it reports. The platform reads this list to show the
# scope's instances and to decide whether a blue/green deployment is healthy
# enough to switch traffic.
#
# Run tests:
#   bats tests/instance/list_instances_test.bats
# =============================================================================

setup() {
  TEST_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  PROJECT_DIR="$(cd "$TEST_DIR/../.." && pwd)"
  PROJECT_ROOT="$(cd "$PROJECT_DIR/../.." && pwd)"
  SCRIPT_PATH="$PROJECT_DIR/instance/list_instances"

  source "$PROJECT_ROOT/testing/assertions.sh"

  export DISTRIBUTION_APP_NAME="automation-development-tools-7"

  # No GCP metadata server outside GKE: point it where nothing answers.
  export GCP_METADATA_URL="http://127.0.0.1:9"

  MOCK_DISTRIBUTIONS='{
    "DistributionList": {
      "Items": [
        {
          "Id": "EOTHERDIST",
          "Comment": "Distribution for another-app-scope-1",
          "Status": "Deployed",
          "DomainName": "other.cloudfront.net",
          "LastModifiedTime": "2026-01-01T00:00:00Z",
          "Aliases": {"Items": ["other.example.com"]},
          "Origins": {"Items": [{"DomainName": "other-bucket.s3.amazonaws.com", "OriginPath": "/other"}]}
        },
        {
          "Id": "E1U76N37VGSGUN",
          "Comment": "Distribution for automation-development-tools-7",
          "Status": "Deployed",
          "DomainName": "d3t5px5huef9pb.cloudfront.net",
          "LastModifiedTime": "2026-09-13T21:00:00Z",
          "Aliases": {"Items": ["static.example.com"]},
          "Origins": {"Items": [{"DomainName": "assets.s3.amazonaws.com", "OriginPath": "/frontends/1/2"}]}
        }
      ]
    }
  }'
  export MOCK_DISTRIBUTIONS

  aws() {
    if [[ "$*" == *"cloudfront list-distributions"* ]]; then
      echo "$MOCK_DISTRIBUTIONS"
    fi
  }
  export -f aws
}

run_list_instances() {
  source "$SCRIPT_PATH"
}

# =============================================================================
# Test: The distribution is reported as the scope's instance
# =============================================================================
@test "Should report the scope's distribution as a single instance" {
  run bash -c "source '$SCRIPT_PATH'"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results | length')" "1"
  assert_equal "$(echo "$output" | jq -r '.results[0].id')" "E1U76N37VGSGUN"
}

@test "Should report a deployed distribution as running" {
  run bash -c "source '$SCRIPT_PATH'"

  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Running"
}

@test "Should report a distribution still propagating as pending" {
  export MOCK_DISTRIBUTIONS=$(echo "$MOCK_DISTRIBUTIONS" | jq '.DistributionList.Items[1].Status = "InProgress"')

  run bash -c "source '$SCRIPT_PATH'"

  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Pending"
}

@test "Should carry the domain, aliases and origin as details" {
  run bash -c "source '$SCRIPT_PATH'"

  assert_equal "$(echo "$output" | jq -r '.results[0].details.domain')" "d3t5px5huef9pb.cloudfront.net"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.aliases[0]')" "static.example.com"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.origin')" "assets.s3.amazonaws.com/frontends/1/2"
}

@test "Should carry the last modification as the launch time" {
  run bash -c "source '$SCRIPT_PATH'"

  assert_equal "$(echo "$output" | jq -r '.results[0].launch_time')" "2026-09-13T21:00:00Z"
}

# =============================================================================
# Test: Nothing to report
# =============================================================================
@test "Should report an empty list when the scope has no distribution yet" {
  export MOCK_DISTRIBUTIONS='{"DistributionList": {"Items": []}}'

  run bash -c "source '$SCRIPT_PATH'"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results | length')" "0"
}

# =============================================================================
# GCP: the load balancer, found by the scope_id label
# =============================================================================
gcp_setup() {
  export CONTEXT='{"providers": {"scope-configurations": {"cloud_provider": "gcp", "provider": {"gcp_project": "my-project"}}}}'
  export SCOPE_ID="7"
  aws() { echo "aws must not be called on GCP" >&2; return 1; }
  export -f aws

  export MOCK_RULES='{"items": [{"name": "sf-automation-development-tools-7", "IPAddress": "203.0.113.10", "creationTimestamp": "2026-01-01T00:00:00.000-08:00", "labels": {"scope_id": "7"}}]}'
  export MOCK_CERTIFICATE='{"managed": {"state": "ACTIVE", "domains": ["automation-development-tools.example.com"]}}'
  export MOCK_URL_MAP='{"pathMatchers": [{"routeRules": [
    {"matchRules": [{"fullPathMatch": "/"}], "routeAction": {"urlRewrite": {"pathPrefixRewrite": "/frontends/123/456/index.html"}}},
    {"matchRules": [{"prefixMatch": "/"}], "routeAction": {"urlRewrite": {"pathPrefixRewrite": "/frontends/123/456/"}}}
  ]}]}'
  export MOCK_FAIL=""

  # Stand-in for utils/gcp_api: answers by URL, records every call.
  export GCP_API="$BATS_TEST_TMPDIR/gcp_api"
  export GCP_API_CALLS="$BATS_TEST_TMPDIR/calls"
  cat > "$GCP_API" <<'EOF'
#!/bin/bash
echo "$1 $2" >> "$GCP_API_CALLS"
case "$2" in
  *"$MOCK_FAIL"*) [ -n "$MOCK_FAIL" ] && { echo "HTTP 403" >&2; exit 1; } ;;
esac
case "$2" in
  *forwardingRules*) echo "$MOCK_RULES" ;;
  *certificates/*)   echo "$MOCK_CERTIFICATE" ;;
  *urlMaps/*)        echo "$MOCK_URL_MAP" ;;
  *) echo "HTTP 404" >&2; exit 1 ;;
esac
EOF
  chmod +x "$GCP_API"
}

@test "GCP: should report the load balancer as running when the certificate is active" {
  gcp_setup

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results | length')" "1"
  assert_equal "$(echo "$output" | jq -r '.results[0].id')" "sf-automation-development-tools-7"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Running"
  assert_equal "$(echo "$output" | jq -r '.results[0].launch_time')" "2026-01-01T00:00:00.000-08:00"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.domain')" "automation-development-tools.example.com"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.ip')" "203.0.113.10"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.build')" "456"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.build_prefix')" "/frontends/123/456/"
}

@test "GCP: should find the forwarding rule by the scope_id label" {
  gcp_setup

  run source "$SCRIPT_PATH"

  assert_contains "$(cat "$GCP_API_CALLS")" "GET https://compute.googleapis.com/compute/v1/projects/my-project/global/forwardingRules?filter=labels.scope_id%3D7"
  assert_contains "$(cat "$GCP_API_CALLS")" "certificates/sf-automation-development-tools-7"
  assert_contains "$(cat "$GCP_API_CALLS")" "urlMaps/sf-automation-development-tools-7"
}

@test "GCP: should report pending while the certificate is provisioning" {
  gcp_setup
  export MOCK_CERTIFICATE='{"managed": {"state": "PROVISIONING", "domains": ["automation-development-tools.example.com"]}}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Pending"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.certificate')" "PROVISIONING"
}

@test "GCP: should report no instances when the scope has no load balancer" {
  gcp_setup
  export MOCK_RULES='{}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results | length')" "0"
}

@test "GCP: should report unknown, without failing, when the API answers an error" {
  gcp_setup
  export MOCK_FAIL="forwardingRules"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Unknown"
  assert_contains "$(echo "$output" | jq -r '.results[0].details.error')" "HTTP 403"
}

@test "GCP: should still report the load balancer when the certificate cannot be read" {
  gcp_setup
  export MOCK_FAIL="certificates"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Pending"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.certificate')" "UNKNOWN"
  assert_equal "$(echo "$output" | jq -r '.results[0].details.build')" "456"
}

@test "GCP: should take the cloud provider from TOFU_PROVIDER when the context has none" {
  gcp_setup
  export CONTEXT='{"providers": {"scope-configurations": {"provider": {"gcp_project": "my-project"}}}}'
  export TOFU_PROVIDER="gcp"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Running"
}

@test "GCP: should list the load balancer from an instances request, with the project from the metadata server" {
  gcp_setup
  # What the platform sends for the instances list: ids only, no providers.
  export CONTEXT='{"arguments": {"application_id": ["123"], "scope_id": ["7"]}}'
  export DISTRIBUTION_APP_NAME=""
  mkdir -p "$BATS_TEST_TMPDIR/metadata/project"
  echo -n "my-project" > "$BATS_TEST_TMPDIR/metadata/project/project-id"
  export GCP_METADATA_URL="file://$BATS_TEST_TMPDIR/metadata"

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results[0].id')" "sf-automation-development-tools-7"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Running"
  assert_contains "$(cat "$GCP_API_CALLS")" "projects/my-project/global/forwardingRules?filter=labels.scope_id%3D7"
}

@test "GCP: should report unknown when the context has no project" {
  gcp_setup
  export CONTEXT='{"providers": {"scope-configurations": {"cloud_provider": "gcp"}}}'

  run source "$SCRIPT_PATH"

  assert_equal "$status" "0"
  assert_equal "$(echo "$output" | jq -r '.results[0].state')" "Unknown"
  assert_contains "$(echo "$output" | jq -r '.results[0].details.error')" "GCP project"
}

@test "Should fail when the app name is missing" {
  unset DISTRIBUTION_APP_NAME

  run bash -c "unset DISTRIBUTION_APP_NAME; source '$SCRIPT_PATH'"

  assert_equal "$status" "1"
  assert_contains "$output" "❌ Application name is not available"
  assert_contains "$output" "🔧 How to fix:"
}
