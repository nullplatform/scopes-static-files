variable "network_dns_zone_name" {
  description = "Cloud DNS managed zone resource name (not the domain)"
  type        = string
}

variable "network_dns_project" {
  description = "Project that holds the managed zone (defaults to the scope's project in the setup)"
  type        = string
}

variable "network_domain" {
  description = "Root domain name of the zone, without the trailing dot (e.g., example.com)"
  type        = string
}

variable "network_subdomain" {
  description = "Subdomain prefix (e.g., 'app' for app.example.com, empty string for apex)"
  type        = string
  default     = ""
}
