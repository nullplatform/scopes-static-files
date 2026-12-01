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

  assert {
    condition     = length(google_compute_url_map.static.path_matcher[0].route_rules[0].custom_error_response_policy) == 0
    error_message = "The home page route should not depend on the 404 fallback"
  }
}

# =============================================================================
# Test: Rewrite to the build prefix
# =============================================================================
run "rewrites_every_path_to_the_build_prefix" {
  command = plan

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].match_rules[0].prefix_match == "/"
    error_message = "The rewrite must match the \"/\" prefix so only the leading slash is replaced"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].route_action[0].url_rewrite[0].path_prefix_rewrite == "/frontends/123/456/"
    error_message = "The rewrite should point at the build prefix with a trailing slash"
  }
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
run "spa_fallback_serves_the_build_index" {
  command = plan

  assert {
    condition = (
      google_compute_url_map.static.path_matcher[0].route_rules[2].custom_error_response_policy[0].error_response_rule[0].match_response_codes == tolist(["404"]) &&
      google_compute_url_map.static.path_matcher[0].route_rules[2].custom_error_response_policy[0].error_response_rule[0].path == "/frontends/123/456/index.html" &&
      google_compute_url_map.static.path_matcher[0].route_rules[2].custom_error_response_policy[0].error_response_rule[0].override_response_code == 200
    )
    error_message = "A 404 on the build route should serve the build's index.html with 200"
  }

  assert {
    condition     = length(google_compute_url_map.static.path_matcher[0].default_custom_error_response_policy) == 0
    error_message = "The SPA fallback belongs to the build route only, not to the whole path matcher"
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
    condition     = google_compute_backend_bucket.static.cdn_policy[0].default_ttl == 3600 && google_compute_backend_bucket.static.cdn_policy[0].client_ttl == 60
    error_message = "The TTLs should default to 3600 (edge) and 60 (browser)"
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
    condition     = local.distribution_invalidate_once == "'/app/pkg/static-files/utils/gcp_api' POST 'https://compute.googleapis.com/compute/v1/projects/my-project/global/urlMaps/sf-automation-development-tools-7/invalidateCache' '{\"path\":\"/*\"}'"
    error_message = "The invalidation should POST /* to the scope's URL map through gcp_api"
  }

  assert {
    condition     = local.distribution_invalidation_command == "${local.distribution_invalidate_once} && sleep 300 && ${local.distribution_invalidate_once}"
    error_message = "A deployment should invalidate right away and again after the propagation delay"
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

# =============================================================================
# Test: Assets route (no SPA fallback, optionally shared across builds)
# =============================================================================
run "assets_route_has_no_spa_fallback" {
  command = plan

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[1].match_rules[0].prefix_match == "/assets/"
    error_message = "The first route should match the assets path"
  }

  assert {
    condition     = length(google_compute_url_map.static.path_matcher[0].route_rules[1].custom_error_response_policy) == 0
    error_message = "A missing asset must be a 404, not the index.html"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[1].route_action[0].url_rewrite[0].path_prefix_rewrite == "/frontends/123/456/assets/"
    error_message = "Without shared assets, the assets come from the build"
  }
}

run "shared_assets_come_from_the_application_folder" {
  command = plan

  variables {
    distribution_shared_assets = true
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[1].route_action[0].url_rewrite[0].path_prefix_rewrite == "/frontends/123/assets/"
    error_message = "Shared assets should come from the build prefix's parent folder"
  }

  assert {
    condition     = google_compute_url_map.static.path_matcher[0].route_rules[2].route_action[0].url_rewrite[0].path_prefix_rewrite == "/frontends/123/456/"
    error_message = "The rest still comes from the build"
  }
}

run "shared_assets_for_a_build_at_the_bucket_root" {
  command = plan

  variables {
    distribution_shared_assets = true
    distribution_path_prefix   = "/"
  }

  assert {
    condition     = local.distribution_assets_rewrite_prefix == "/assets/"
    error_message = "A build at the bucket root shares the root assets folder"
  }
}

run "custom_assets_path" {
  command = plan

  variables {
    distribution_assets_path   = "/static/js/"
    distribution_shared_assets = true
  }

  assert {
    condition     = local.distribution_assets_rewrite_prefix == "/frontends/123/static/js/"
    error_message = "The assets path should be configurable and keep its folders"
  }
}

run "rejects_an_assets_path_without_slashes" {
  command = plan

  variables {
    distribution_assets_path = "assets"
  }

  expect_failures = [var.distribution_assets_path]
}

# =============================================================================
# Test: Invalidation delay
# =============================================================================
run "single_invalidation_when_the_delay_is_zero" {
  command = plan

  variables {
    distribution_invalidation_delay = 0
  }

  assert {
    condition     = local.distribution_invalidation_command == local.distribution_invalidate_once
    error_message = "A zero delay should send only the first invalidation"
  }
}

