locals {
  # Exposed to other layers (distribution/cloud_cdn) via the composed root.
  # An edge policy lives in the same project as the backend bucket, so the
  # link is built from the provider layer's project.
  security_cloud_armor_policy = "projects/${var.gcp_provider.project}/global/securityPolicies/${var.security_cloud_armor_policy_name}"
}
