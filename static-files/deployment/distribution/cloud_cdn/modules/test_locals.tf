# =============================================================================
# Test-only locals and variables
#
# Bridges the network_* locals and the provider variable that the composed
# root module gets from network/cloud_dns and provider/gcp. Skipped by
# compose_modules (test_*.tf).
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

locals {
  network_full_domain   = var.network_full_domain
  network_dns_zone_name = var.network_dns_zone_name
  network_dns_project   = var.network_dns_project
}
