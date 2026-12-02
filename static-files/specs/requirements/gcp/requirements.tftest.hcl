# =============================================================================
# Unit tests for specs/requirements/gcp
#
# Run: tofu test
# =============================================================================

mock_provider "google" {
  mock_data "google_project" {
    defaults = {
      number = "123456789012"
    }
  }

  mock_resource "google_project_iam_custom_role" {
    defaults = {
      id   = "projects/my-project/roles/my_cluster_npStaticFilesCompute"
      name = "projects/my-project/roles/my_cluster_npStaticFilesCompute"
    }
  }
}

variables {
  project_id    = "my-project"
  name_prefix   = "my-cluster"
  state_bucket  = "my-state"
  assets_bucket = "my-assets"
  dns_zone_name = "example-com"
}

run "grants_go_to_the_agent_workload_identity_principal" {
  command = plan

  assert {
    condition     = local.agent_member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/my-project.svc.id.goog/subject/ns/nullplatform-tools/sa/nullplatform-agent"
    error_message = "Grants should go to the agent's Kubernetes service account through Workload Identity"
  }

  assert {
    condition = alltrue([
      google_project_iam_member.certificate_manager.member == local.agent_member,
      google_dns_managed_zone_iam_member.agent.member == local.agent_member,
      google_storage_bucket_iam_member.state.member == local.agent_member,
      google_storage_bucket_iam_member.assets_agent.member == local.agent_member,
    ])
    error_message = "Every agent grant should use the same principal"
  }
}

run "custom_role_id_is_derived_from_the_prefix" {
  command = plan

  assert {
    condition     = google_project_iam_custom_role.compute.role_id == "my_cluster_npStaticFilesCompute"
    error_message = "The custom role id should come from name_prefix (hyphens become underscores), never a fixed name"
  }

  assert {
    condition     = contains(google_project_iam_custom_role.compute.permissions, "compute.urlMaps.invalidateCache")
    error_message = "The role should allow the cache invalidation every deployment runs"
  }

  assert {
    condition     = contains(google_project_iam_custom_role.compute.permissions, "compute.globalForwardingRules.list")
    error_message = "The role should allow listing the forwarding rules, which is how list_instances finds the scope's load balancer"
  }

  assert {
    condition     = contains(google_project_iam_custom_role.compute.permissions, "compute.backendBuckets.setSecurityPolicy") && contains(google_project_iam_custom_role.compute.permissions, "compute.securityPolicies.use") && contains(google_project_iam_custom_role.compute.permissions, "compute.securityPolicies.get")
    error_message = "The role should allow reading an existing Cloud Armor edge policy (security/cloud_armor preflight) and attaching it to the backend bucket"
  }

  assert {
    condition     = !contains(google_project_iam_custom_role.compute.permissions, "compute.securityPolicies.create") && !contains(google_project_iam_custom_role.compute.permissions, "compute.securityPolicies.update")
    error_message = "The agent should only use Cloud Armor policies; the platform team creates and edits them"
  }

  assert {
    condition     = !contains(google_project_iam_custom_role.compute.permissions, "compute.instances.create")
    error_message = "The role should only hold load balancer permissions"
  }
}

run "dns_grant_is_on_the_zone_only" {
  command = plan

  assert {
    condition     = google_dns_managed_zone_iam_member.agent.managed_zone == "example-com" && google_dns_managed_zone_iam_member.agent.project == "my-project"
    error_message = "The DNS grant should be on the managed zone, in project_id by default"
  }
}

run "dns_zone_in_another_project" {
  command = plan

  variables {
    dns_project_id = "dns-project"
  }

  assert {
    condition     = google_dns_managed_zone_iam_member.agent.project == "dns-project" && output.scope_configuration.network.gcp_dns_project == "dns-project"
    error_message = "The zone's project should be used for the grant and published to the scope configuration"
  }
}

run "state_access_is_limited_to_the_static_files_prefix" {
  command = plan

  assert {
    condition     = strcontains(google_storage_bucket_iam_member.state.condition[0].expression, "projects/_/buckets/my-state/objects/nullplatform/scopes/static-files/")
    error_message = "The state grant should be conditioned to the static-files prefix"
  }
}

run "private_bucket_access_for_the_load_balancer" {
  command = plan

  assert {
    condition = (
      google_storage_bucket_iam_member.private_bucket_access[0].bucket == "my-assets" &&
      google_storage_bucket_iam_member.private_bucket_access[0].role == "roles/storage.objectViewer" &&
      google_storage_bucket_iam_member.private_bucket_access[0].member == "serviceAccount:service-123456789012@https-lb.iam.gserviceaccount.com"
    )
    error_message = "The https-lb service agent should read the assets bucket (not cloud-cdn-fill)"
  }

  assert {
    condition     = length(google_compute_backend_bucket.lb_service_agent) == 1 && !google_compute_backend_bucket.lb_service_agent[0].enable_cdn
    error_message = "A placeholder backend bucket without CDN should make GCP create the service agent"
  }
}

run "service_agent_placeholder_can_be_skipped" {
  command = plan

  variables {
    ensure_lb_service_agent = false
  }

  assert {
    condition     = length(google_compute_backend_bucket.lb_service_agent) == 0 && length(google_storage_bucket_iam_member.private_bucket_access) == 1
    error_message = "Without the placeholder the grant should still be made"
  }
}

run "private_bucket_access_can_be_disabled" {
  command = plan

  variables {
    grant_private_bucket_access = false
  }

  assert {
    condition     = length(google_storage_bucket_iam_member.private_bucket_access) == 0 && length(google_compute_backend_bucket.lb_service_agent) == 0
    error_message = "Turning Private Bucket Access off should create neither the grant nor the placeholder"
  }
}

run "apis_are_not_enabled_by_default" {
  command = plan

  assert {
    condition     = length(google_project_service.this) == 0
    error_message = "APIs should only be enabled with enable_apis"
  }
}

run "apis_can_be_enabled" {
  command = plan

  variables {
    enable_apis = true
  }

  assert {
    condition     = toset(keys(google_project_service.this)) == toset(["compute.googleapis.com", "certificatemanager.googleapis.com", "dns.googleapis.com"])
    error_message = "enable_apis should enable compute, certificatemanager and dns"
  }
}

run "scope_configuration_output_matches_the_schema" {
  command = plan

  assert {
    condition = (
      output.scope_configuration.cloud_provider == "gcp" &&
      output.scope_configuration.provider.gcp_project == "my-project" &&
      output.scope_configuration.provider.gcp_state_bucket == "my-state" &&
      output.scope_configuration.network.gcp_dns_zone_name == "example-com" &&
      output.scope_configuration.distribution.gcp_assets_bucket == "my-assets"
    )
    error_message = "The output should map one to one to the scope configuration fields"
  }
}

run "rejects_an_invalid_name_prefix" {
  command = plan

  variables {
    name_prefix = "1-starts-with-a-digit"
  }

  expect_failures = [var.name_prefix]
}

run "agent_can_read_the_assets_bucket_metadata" {
  command = plan

  assert {
    condition     = google_storage_bucket_iam_member.assets_agent.bucket == "my-assets" && google_storage_bucket_iam_member.assets_agent.role == "roles/storage.legacyBucketReader"
    error_message = "Creating a backend bucket needs storage.buckets.get on the assets bucket, granted on that bucket only"
  }
}

