locals {
  # Expose network values for cross-module use (e.g., the certificate's DNS
  # authorization record in the distribution layer).
  network_domain        = var.network_domain
  network_dns_zone_name = var.network_dns_zone_name
  network_dns_project   = var.network_dns_project

  # Compute full domain from domain + subdomain
  network_full_domain = var.network_subdomain != "" ? "${var.network_subdomain}.${var.network_domain}" : var.network_domain
}
