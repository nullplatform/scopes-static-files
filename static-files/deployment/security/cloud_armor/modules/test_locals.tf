# =============================================================================
# Test-only variables
#
# Bridges the gcp_provider variable that the composed root module gets from
# provider/gcp. Skipped by compose_modules (test_*.tf).
# =============================================================================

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
