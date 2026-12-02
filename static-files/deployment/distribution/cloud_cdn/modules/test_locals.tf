# =============================================================================
# Test-only locals and variables
#
# Bridges the network_* locals, the provider variable and the security local
# that the composed root module gets from network/cloud_dns, provider/gcp and
# security/*. Skipped by compose_modules (test_*.tf).
# =============================================================================

variable "network_full_domain" {
  description = "Test-only: full domain from the network layer"
  type        = string
  default     = "automation-development-tools.example.com"
}

variable "network_dns_zone_name" {
  description = "Test-only: managed zone from the network layer"
  type        = string
  default     = "example-com"
}

variable "network_dns_project" {
  description = "Test-only: managed zone project from the network layer"
  type        = string
  default     = "my-project"
}

variable "gcp_provider" {
  description = "Test-only: GCP provider configuration from provider/gcp"
  type = object({
    project      = string
    region       = string
    state_bucket = string
  })
  default = {
    project      = "my-project"
    region       = "us-east1"
    state_bucket = "my-state"
  }
}

# Security layer stub: link of an attached Cloud Armor policy, or null when
# security=none.
variable "security_cloud_armor_policy" {
  description = "Test-only: Cloud Armor policy link exposed by the security layer (null when security=none)"
  type        = string
  default     = null
}

locals {
  security_cloud_armor_policy = var.security_cloud_armor_policy
  network_full_domain         = var.network_full_domain
  network_dns_zone_name       = var.network_dns_zone_name
  network_dns_project         = var.network_dns_project
}
