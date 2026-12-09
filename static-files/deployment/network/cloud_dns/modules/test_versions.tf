# =============================================================================
# Test-only provider pin
#
# compose_modules skips test_*.tf, so this never reaches a composed root
# module (provider/gcp/modules/provider.tf owns the constraint there).
# `tofu test` on this directory alone would otherwise resolve the newest
# google provider instead of the 6.x the layers target.
# =============================================================================
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 7.0"
    }
  }
}
