output "distribution_ip_address" {
  description = "Global IP address of the scope's load balancer"
  value       = google_compute_global_address.static.address
}

output "distribution_url_map" {
  description = "URL map that rewrites requests to the build's prefix"
  value       = google_compute_url_map.static.name
}

output "distribution_backend_bucket" {
  description = "Backend bucket with Cloud CDN"
  value       = google_compute_backend_bucket.static.name
}

output "distribution_rewrite_prefix" {
  description = "Prefix of the build currently served"
  value       = local.distribution_rewrite_prefix
}

output "distribution_certificate" {
  description = "Certificate Manager certificate for the scope's domain"
  value       = google_certificate_manager_certificate.static.name
}

output "distribution_target_domain" {
  description = "Target for the DNS record (the global IP address)"
  value       = local.distribution_target_domain
}

output "distribution_record_type" {
  description = "DNS record type (A for Cloud CDN)"
  value       = local.distribution_record_type
}

output "distribution_website_url" {
  description = "Website URL (HTTPS only)"
  value       = "https://${local.distribution_full_domain}"
}
