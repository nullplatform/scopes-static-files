# =============================================================================
# Unit tests for provider/gcp module
#
# Run: tofu test
# =============================================================================

mock_provider "google" {}

variables {
  gcp_provider = {
    project      = "my-project"
    region       = "us-east1"
    state_bucket = "my-terraform-state"
  }

  provider_resource_tags_json = {
    nullplatform  = "true"
    account       = "my-account"
    application   = "my-app"
    scope_id      = "1234567"
    deployment_id = ""
  }
}

# =============================================================================
# Test: Provider configuration is valid
# =============================================================================
run "provider_configuration_is_valid" {
  command = plan

  assert {
    condition     = var.gcp_provider.project == "my-project"
    error_message = "GCP project should be my-project"
  }

  assert {
    condition     = var.gcp_provider.region == "us-east1"
    error_message = "GCP region should be us-east1"
  }

  assert {
    condition     = var.gcp_provider.state_bucket == "my-terraform-state"
    error_message = "State bucket should be my-terraform-state"
  }
}

# =============================================================================
# Test: Resource tags become default labels unchanged when already valid
# =============================================================================
run "valid_tags_are_kept_as_labels" {
  command = plan

  assert {
    condition     = local.provider_labels["account"] == "my-account"
    error_message = "A valid tag value should be kept as is"
  }

  assert {
    condition     = local.provider_labels["scope_id"] == "1234567"
    error_message = "Numeric ids should be kept as label values"
  }

  assert {
    condition     = local.provider_labels["deployment_id"] == ""
    error_message = "An empty tag value is a valid label value"
  }
}

# =============================================================================
# Test: Tags outside the GCP label rules are normalized
# =============================================================================
run "invalid_tags_are_normalized" {
  command = plan

  variables {
    provider_resource_tags_json = {
      Environment = "Production"
      "team.name" = "Platform Team"
      long_value  = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
      "1st"       = "dropped"
    }
  }

  assert {
    condition     = local.provider_labels["environment"] == "production"
    error_message = "Keys and values should be lowercased"
  }

  assert {
    condition     = local.provider_labels["team_name"] == "platform-team"
    error_message = "Characters outside [a-z0-9_-] should be replaced"
  }

  assert {
    condition     = length(local.provider_labels["long_value"]) == 63
    error_message = "Label values should be truncated to 63 characters"
  }

  assert {
    condition     = !contains(keys(local.provider_labels), "1st")
    error_message = "Keys that do not start with a letter should be dropped"
  }
}

# =============================================================================
# Test: Tags without a value are dropped (deployment_id on scope actions)
# =============================================================================
run "null_tags_are_dropped" {
  command = plan

  variables {
    provider_resource_tags_json = {
      nullplatform  = "true"
      scope_id      = "1043496024"
      deployment_id = null
    }
  }

  assert {
    condition     = !contains(keys(local.provider_labels), "deployment_id")
    error_message = "A tag without a value should not become a label"
  }

  assert {
    condition     = local.provider_labels["scope_id"] == "1043496024"
    error_message = "The other tags should still become labels"
  }
}

