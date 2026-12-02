# =============================================================================
# Unit tests for distribution/cloud_cdn module
#
# Run: tofu test
# =============================================================================

mock_provider "google" {
  mock_resource "google_compute_global_address" {
    defaults = {
      id      = "projects/my-project/global/addresses/sf-automation-development-tools-7"
      address = "203.0.113.10"
    }
  }

  mock_resource "google_compute_backend_bucket" {
    defaults = {
      id = "projects/my-project/global/backendBuckets/sf-automation-development-tools-7"
    }
  }

  mock_resource "google_certificate_manager_dns_authorization" {
    defaults = {
      id = "projects/my-project/locations/global/dnsAuthorizations/sf-automation-development-tools-7"
      dns_resource_record = [{
        name = "_acme-challenge.automation-development-tools.example.com."
        type = "CNAME"
        data = "abcd.1.authorize.certificatemanager.goog."
      }]
    }
  }

  mock_resource "google_certificate_manager_certificate_map" {
    defaults = {
      id = "projects/my-project/locations/global/certificateMaps/sf-automation-development-tools-7"
    }
  }
}

variables {
  distribution_bucket_name = "my-assets"
  distribution_app_name    = "automation-development-tools-7"
  distribution_path_prefix = "/frontends/123/456"
  distribution_gcp_api     = "/app/pkg/static-files/utils/gcp_api"
}

# =============================================================================
# Test: Home page
# =============================================================================
run "home_page_reads_the_build_index" {
  command = plan

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[0].priority == 1 && google_compute_url_map.static.path_matcher[0].route_rules[0].match_rules[0].full_path_match == "/"
    error_message = "The first route should match the home page exactly"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[0].route_action[0].url_rewrite[0].path_prefix_rewrite == "/frontends/123/456/index.html"
    error_message = "The home page should be rewritten to the build's index.html, not left to the SPA fallback"
  }
}

# =============================================================================
# Test: Rewrite to the build prefix
# =============================================================================
run "serves_files_by_extension_from_the_build" {
  command = plan

  assert {
    condition     = length(google_compute_url_map.static.path_matcher[0].route_rules) == 2 + length(var.distribution_file_extensions) + 1
    error_message = "The map should hold the home page and build-addressed rules, one rule per file extension and the client-side route rule"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].match_rules[0].path_template_match == "/{path=**}.js"
    error_message = "Each extension should match its own fixed suffix"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].route_action[0].url_rewrite[0].path_template_rewrite == "/frontends/123/456/{path}.js"
    error_message = "A file should be rewritten into the build prefix"
  }

  assert {
    condition     = alltrue([for rule in google_compute_url_map.static.path_matcher[0].route_rules : length(rule.custom_error_response_policy) == 0])
    error_message = "No rule should use a custom error response: a missing file is a 404"
  }
}

run "build_addressed_files_read_their_own_build" {
  command = plan

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[1].priority == 5 && google_compute_url_map.static.path_matcher[0].route_rules[1].match_rules[0].path_template_match == "/_b/{build=*}/{path=**}"
    error_message = "The second route should match /_b/<build>/<path>, before the extension rules"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[1].route_action[0].url_rewrite[0].path_template_rewrite == "/frontends/123/{build}/{path}"
    error_message = "Build-addressed files should be read from the app's builds folder, not from the deployed build"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].priority == 10
    error_message = "The extension rules should come after the build-addressed rule"
  }
}

run "build_addressed_files_for_a_build_at_the_bucket_root" {
  command = plan

  variables {
    distribution_path_prefix = "/456"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[1].route_action[0].url_rewrite[0].path_template_rewrite == "/{build}/{path}"
    error_message = "Builds at the bucket root should be read from the bucket root"
  }
}

run "file_extensions_can_be_changed" {
  command = plan

  variables {
    distribution_file_extensions = ["js", "css"]
  }

  assert {
    condition     = length(google_compute_url_map.static.path_matcher[0].route_rules) == 5
    error_message = "The map should hold the home, build-addressed and catch-all rules plus one rule per configured extension"
  }
}

run "rejects_an_extension_with_a_dot" {
  command = plan

  variables {
    distribution_file_extensions = [".js"]
  }

  expect_failures = [var.distribution_file_extensions]
}

run "matches_every_host" {
  command = plan

  assert {
    condition     = length(google_compute_url_map.static.host_rule) == 1 && alltrue([for rule in google_compute_url_map.static.host_rule : rule.hosts == toset(["*"])])
    error_message = "Every host must go through the rewrite, or a request to the bare IP would serve the whole bucket"
  }
}

run "rewrite_prefix_normalizes_slashes" {
  command = plan

  variables {
    distribution_path_prefix = "frontends/123/456/"
  }

  assert {
    condition     = local.distribution_rewrite_prefix == "/frontends/123/456/"
    error_message = "The prefix should get exactly one leading and one trailing slash"
  }
}

run "rewrite_prefix_for_the_bucket_root" {
  command = plan

  variables {
    distribution_path_prefix = "/"
  }

  assert {
    condition     = local.distribution_rewrite_prefix == "/"
    error_message = "A build at the bucket root should rewrite to /"
  }
}

# =============================================================================
# Test: SPA fallback
# =============================================================================
run "client_side_routes_read_the_build_index" {
  command = plan

  assert {
    condition = (
      google_compute_url_map.static.path_matcher[0].route_rules[length(var.distribution_file_extensions) + 2].priority == 1000 &&
      google_compute_url_map.static.path_matcher[0].route_rules[length(var.distribution_file_extensions) + 2].match_rules[0].path_template_match == "/**" &&
      google_compute_url_map.static.path_matcher[0].route_rules[length(var.distribution_file_extensions) + 2].route_action[0].url_rewrite[0].path_template_rewrite == "/frontends/123/456/index.html"
    )
    error_message = "Every other path should read the build's index.html directly, after the file rules"
  }

  assert {
    condition     = length(google_compute_url_map.static.path_matcher[0].default_custom_error_response_policy) == 0
    error_message = "No 404 fallback: with Cloud CDN it answers an empty 200 after the first request"
  }
}

run "client_side_routes_for_a_build_at_the_bucket_root" {
  command = plan

  variables {
    distribution_path_prefix = "/"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].route_action[0].url_rewrite[0].path_template_rewrite == "/{path}.js"
    error_message = "A build at the bucket root should keep the file path as is"
  }
}

# =============================================================================
# Test: Cache
# =============================================================================
run "cache_mode_is_force_cache_all_without_max_ttl" {
  command = plan

  assert {
    condition     = google_compute_backend_bucket.static.cdn_policy[0].cache_mode == "FORCE_CACHE_ALL"
    error_message = "Private Bucket Access requires FORCE_CACHE_ALL"
  }

  assert {
    condition     = google_compute_backend_bucket.static.cdn_policy[0].default_ttl == 5 && google_compute_backend_bucket.static.cdn_policy[0].client_ttl == 5
    error_message = "The TTLs should default to 5 (edge) and 5 (browser)"
  }

  assert {
    condition     = google_compute_backend_bucket.static.enable_cdn && google_compute_backend_bucket.static.bucket_name == "my-assets"
    error_message = "The backend bucket should enable Cloud CDN on the assets bucket"
  }
}

run "rejects_fractional_ttl" {
  command = plan

  variables {
    distribution_default_ttl = 1.5
  }

  expect_failures = [var.distribution_default_ttl]
}

# =============================================================================
# Test: Resource names
# =============================================================================
# =============================================================================
# Test: Cloud Armor
# =============================================================================
run "no_cloud_armor_policy_by_default" {
  command = plan

  assert {
    condition     = google_compute_backend_bucket.static.edge_security_policy == null
    error_message = "With security=none the backend bucket should not get a Cloud Armor policy"
  }
}

run "attaches_the_cloud_armor_policy_from_the_security_layer" {
  command = plan

  variables {
    security_cloud_armor_policy = "projects/my-project/global/securityPolicies/only-office-ips"
  }

  assert {
    condition     = google_compute_backend_bucket.static.edge_security_policy == "projects/my-project/global/securityPolicies/only-office-ips"
    error_message = "The backend bucket should point to the policy the security layer exposes"
  }
}

run "resource_name_keeps_the_scope_id" {
  command = plan

  assert {
    condition     = local.distribution_resource_name == "sf-automation-development-tools-7"
    error_message = "The name should be sf-<app>-<scope>-<id>"
  }
}

run "long_names_are_truncated_but_keep_the_scope_id" {
  command = plan

  variables {
    distribution_app_name = "a-very-long-application-slug-name-here-and-a-long-scope-slug-too-1234567"
  }

  assert {
    condition     = length(local.distribution_resource_name) <= 63 && endswith(local.distribution_resource_name, "-1234567")
    error_message = "The name should fit in 63 characters and end with the scope id"
  }

  assert {
    condition     = can(regex("^[a-z]([-a-z0-9]*[a-z0-9])?$", local.distribution_resource_name))
    error_message = "The name should be a valid GCP resource name"
  }
}

# =============================================================================
# Test: Certificate
# =============================================================================
run "certificate_covers_the_scope_domain" {
  command = plan

  assert {
    condition     = google_certificate_manager_certificate.static.managed[0].domains == tolist(["automation-development-tools.example.com"])
    error_message = "The certificate should be for the scope's domain"
  }

  assert {
    condition     = google_certificate_manager_certificate_map_entry.static.hostname == "automation-development-tools.example.com"
    error_message = "The certificate map entry should match the scope's domain"
  }
}

run "validation_record_goes_in_the_network_zone" {
  command = apply

  # apply runs the invalidation's local-exec: point it at a no-op command.
  variables {
    distribution_gcp_api = "true"
  }

  assert {
    condition     = google_dns_record_set.certificate_validation.managed_zone == "example-com" && google_dns_record_set.certificate_validation.project == "my-project"
    error_message = "The DNS authorization record should go in the network layer's zone and project"
  }

  assert {
    condition     = google_dns_record_set.certificate_validation.type == "CNAME"
    error_message = "Certificate Manager DNS authorizations use a CNAME"
  }
}

# =============================================================================
# Test: HTTPS only
# =============================================================================
run "single_forwarding_rule_on_443" {
  command = plan

  assert {
    condition     = google_compute_global_forwarding_rule.https.port_range == "443" && google_compute_global_forwarding_rule.https.load_balancing_scheme == "EXTERNAL_MANAGED"
    error_message = "The scope should expose one EXTERNAL_MANAGED forwarding rule on 443"
  }
}

# =============================================================================
# Test: Cache invalidation
# =============================================================================
run "invalidation_calls_the_url_map_with_the_helper" {
  command = plan

  assert {
    condition     = local.distribution_invalidation_command == "'/app/pkg/static-files/utils/gcp_api' POST 'https://compute.googleapis.com/compute/v1/projects/my-project/global/urlMaps/sf-automation-development-tools-7/invalidateCache' '{\"path\":\"/*\"}'"
    error_message = "The invalidation should POST /* to the scope's URL map through gcp_api"
  }

  assert {
    condition     = terraform_data.cache_invalidation.triggers_replace[0] == "/frontends/123/456/"
    error_message = "The invalidation should run again when the build prefix changes"
  }
}

run "invalidation_runs_again_on_every_deployment" {
  command = plan

  variables {
    distribution_deployment_id = "789"
  }

  assert {
    condition     = terraform_data.cache_invalidation.triggers_replace[1] == "789"
    error_message = "A new deployment of the same build should invalidate the cache again"
  }
}

# =============================================================================
# Test: Cross-module locals for the network layer
# =============================================================================
run "exports_an_a_record_target" {
  command = apply

  # apply runs the invalidation's local-exec: point it at a no-op command.
  variables {
    distribution_gcp_api = "true"
  }

  assert {
    condition     = local.distribution_target_domain == "203.0.113.10" && local.distribution_record_type == "A"
    error_message = "The network layer should get an A record to the global address"
  }

  assert {
    condition     = output.distribution_website_url == "https://automation-development-tools.example.com"
    error_message = "The website URL should be the scope's domain over HTTPS"
  }
}
