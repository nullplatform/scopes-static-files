terraform {
  required_version = ">= 1.4.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 7.0"
    }
  }

  backend "gcs" {}
}

# GCP labels are stricter than tags: lowercase letters, digits, "_" and "-",
# at most 63 characters, and keys must start with a letter. The resource tags
# carry slugs and numeric ids, so they are normalized instead of rejected.
locals {
  provider_labels = {
    for k, v in var.provider_resource_tags_json :
    substr(replace(lower(k), "/[^a-z0-9_-]/", "_"), 0, 63) => substr(replace(lower(tostring(v)), "/[^a-z0-9_-]/", "-"), 0, 63)
    if can(regex("^[a-z]", lower(k)))
  }
}

provider "google" {
  project = var.gcp_provider.project
  region  = var.gcp_provider.region

  default_labels = local.provider_labels
}
