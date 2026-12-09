# =============================================================================
# Cloud DNS Network
#
# Creates the scope's record in a Cloud DNS managed zone, pointing at the
# distribution endpoint: an A record for an IP (cloud_cdn's global address),
# a CNAME for a hostname.
# =============================================================================

resource "google_dns_record_set" "a" {
  count = local.distribution_record_type == "A" ? 1 : 0

  project      = var.network_dns_project
  managed_zone = var.network_dns_zone_name
  name         = "${local.network_full_domain}."
  type         = "A"
  ttl          = 300
  rrdatas      = [local.distribution_target_domain]
}

resource "google_dns_record_set" "cname" {
  count = local.distribution_record_type == "CNAME" ? 1 : 0

  project      = var.network_dns_project
  managed_zone = var.network_dns_zone_name
  name         = "${local.network_full_domain}."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["${trimsuffix(local.distribution_target_domain, ".")}."]
}
