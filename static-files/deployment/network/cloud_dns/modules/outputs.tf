output "network_full_domain" {
  description = "Full domain name (subdomain.domain or just domain)"
  value       = local.network_full_domain
}

output "network_fqdn" {
  description = "Fully qualified domain name of the record"
  value       = local.distribution_record_type == "CNAME" ? google_dns_record_set.cname[0].name : google_dns_record_set.a[0].name
}

output "network_website_url" {
  description = "Website URL"
  value       = "https://${local.network_full_domain}"
}
