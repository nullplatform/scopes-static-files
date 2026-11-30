# =============================================================================
# Unit tests for network/cloud_dns module
#
# Run: tofu test
# =============================================================================

mock_provider "google" {}

variables {
  network_dns_zone_name = "example-com"
  network_dns_project   = "my-project"
  network_domain        = "example.com"
  network_subdomain     = "automation-development-tools"
}

# =============================================================================
# Test: A record pointing at the distribution IP
# =============================================================================
run "creates_an_a_record_for_an_ip" {
  command = plan

  assert {
    condition     = length(google_dns_record_set.a) == 1 && length(google_dns_record_set.cname) == 0
    error_message = "An A distribution should create only the A record"
  }

  assert {
    condition     = google_dns_record_set.a[0].name == "automation-development-tools.example.com."
    error_message = "The record name should be the full domain with a trailing dot"
  }

  assert {
    condition     = google_dns_record_set.a[0].rrdatas == tolist(["203.0.113.10"])
    error_message = "The A record should point at the distribution IP"
  }

  assert {
    condition     = google_dns_record_set.a[0].managed_zone == "example-com" && google_dns_record_set.a[0].project == "my-project"
    error_message = "The record should go in the configured zone and project"
  }
}

# =============================================================================
# Test: CNAME record for a hostname target
# =============================================================================
run "creates_a_cname_record_for_a_hostname" {
  command = plan

  variables {
    distribution_record_type   = "CNAME"
    distribution_target_domain = "target.example.net"
  }

  assert {
    condition     = length(google_dns_record_set.cname) == 1 && length(google_dns_record_set.a) == 0
    error_message = "A CNAME distribution should create only the CNAME record"
  }

  assert {
    condition     = google_dns_record_set.cname[0].rrdatas == tolist(["target.example.net."])
    error_message = "The CNAME target should be fully qualified with a trailing dot"
  }
}

# =============================================================================
# Test: Domain composition
# =============================================================================
run "full_domain_is_subdomain_plus_domain" {
  command = plan

  assert {
    condition     = local.network_full_domain == "automation-development-tools.example.com"
    error_message = "network_full_domain should be subdomain.domain"
  }

  assert {
    condition     = output.network_website_url == "https://automation-development-tools.example.com"
    error_message = "The website URL should use https and the full domain"
  }
}

run "apex_when_subdomain_is_empty" {
  command = plan

  variables {
    network_subdomain = ""
  }

  assert {
    condition     = local.network_full_domain == "example.com"
    error_message = "An empty subdomain should use the zone's domain"
  }
}

# =============================================================================
# Test: Values exposed to the distribution layer
# =============================================================================
run "exposes_zone_and_project_as_locals" {
  command = plan

  assert {
    condition     = local.network_dns_zone_name == "example-com" && local.network_dns_project == "my-project"
    error_message = "The distribution layer reads the zone and project from these locals"
  }
}
