# =============================================================================
# Test-only locals
#
# This file provides the distribution_* locals that are normally defined by the
# distribution layer (cloud_cdn) when modules are composed.
# This file is only used for running isolated unit tests.
#
# NOTE: Files matching test_*.tf are skipped by compose_modules
# =============================================================================

# Test-only variables to allow tests to control the distribution values
variable "distribution_target_domain" {
  description = "Test-only: Target from the distribution layer (an IP for cloud_cdn)"
  type        = string
  default     = "34.111.66.60"
}

variable "distribution_record_type" {
  description = "Test-only: DNS record type (A or CNAME)"
  type        = string
  default     = "A"
}

locals {
  # These locals are normally provided by distribution modules (e.g., cloud_cdn)
  # For testing, we bridge from variables to locals
  distribution_target_domain = var.distribution_target_domain
  distribution_record_type   = var.distribution_record_type
}
