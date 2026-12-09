# =============================================================================
# Unit tests for security/cloud_armor module
#
# Run: tofu test
# =============================================================================

variables {
  security_cloud_armor_policy_name = "only-office-ips"
}

run "builds_the_policy_link_in_the_provider_project" {
  command = plan

  assert {
    condition     = output.security_cloud_armor_policy == "projects/my-project/global/securityPolicies/only-office-ips"
    error_message = "The policy link should point to the provider's project"
  }
}

run "rejects_a_policy_path" {
  command = plan

  variables {
    security_cloud_armor_policy_name = "projects/my-project/global/securityPolicies/only-office-ips"
  }

  expect_failures = [var.security_cloud_armor_policy_name]
}
