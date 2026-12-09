# =============================================================================
# What the static-files scope needs on GCP before its first deployment.
#
# Every scope creates its own load balancer chain, so nothing here is shared
# infrastructure: this module grants the agent identity the roles it needs,
# and lets the load balancer read the private assets bucket.
#
# The static-files worker runs as the agent's Kubernetes service account, so
# every grant goes to that principal through Workload Identity Federation:
# no Google service account and no key.
# =============================================================================

locals {
  workload_identity_project_id = coalesce(var.workload_identity_project_id, var.project_id)
  dns_project_id               = coalesce(var.dns_project_id, var.project_id)

  agent_member = "principal://iam.googleapis.com/projects/${data.google_project.workload_identity.number}/locations/global/workloadIdentityPools/${local.workload_identity_project_id}.svc.id.goog/subject/ns/${var.agent_namespace}/sa/${var.agent_service_account}"

  lb_service_agent = "serviceAccount:service-${data.google_project.this.number}@https-lb.iam.gserviceaccount.com"

  # Custom role ids accept letters, digits, "_" and ".".
  compute_role_id = "${replace(var.name_prefix, "-", "_")}_npStaticFilesCompute"

  # Exactly what distribution/cloud_cdn creates, updates and deletes, instead
  # of the broad roles/compute.loadBalancerAdmin.
  compute_permissions = [
    "compute.backendBuckets.create",
    "compute.backendBuckets.delete",
    "compute.backendBuckets.get",
    "compute.backendBuckets.setSecurityPolicy",
    "compute.backendBuckets.update",
    "compute.backendBuckets.use",
    "compute.globalAddresses.create",
    "compute.globalAddresses.delete",
    "compute.globalAddresses.get",
    "compute.globalAddresses.setLabels",
    "compute.globalAddresses.use",
    "compute.globalForwardingRules.create",
    "compute.globalForwardingRules.delete",
    "compute.globalForwardingRules.get",
    "compute.globalForwardingRules.list",
    "compute.globalForwardingRules.setLabels",
    "compute.globalForwardingRules.update",
    "compute.globalOperations.get",
    "compute.securityPolicies.get",
    "compute.securityPolicies.use",
    "compute.targetHttpsProxies.create",
    "compute.targetHttpsProxies.delete",
    "compute.targetHttpsProxies.get",
    "compute.targetHttpsProxies.setCertificateMap",
    "compute.targetHttpsProxies.setUrlMap",
    "compute.targetHttpsProxies.update",
    "compute.targetHttpsProxies.use",
    "compute.urlMaps.create",
    "compute.urlMaps.delete",
    "compute.urlMaps.get",
    "compute.urlMaps.invalidateCache",
    "compute.urlMaps.update",
    "compute.urlMaps.use",
  ]

  apis = ["compute.googleapis.com", "certificatemanager.googleapis.com", "dns.googleapis.com"]
}

data "google_project" "this" {
  project_id = var.project_id
}

data "google_project" "workload_identity" {
  project_id = local.workload_identity_project_id
}

resource "google_project_service" "this" {
  for_each = var.enable_apis ? toset(local.apis) : toset([])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# -----------------------------------------------------------------------------
# Agent identity
# -----------------------------------------------------------------------------

resource "google_project_iam_custom_role" "compute" {
  project     = var.project_id
  role_id     = local.compute_role_id
  title       = "nullplatform static files (load balancer)"
  description = "What the static-files scope needs to manage one HTTPS load balancer with Cloud CDN per scope."
  permissions = local.compute_permissions
}

resource "google_project_iam_member" "compute" {
  project = var.project_id
  role    = google_project_iam_custom_role.compute.name
  member  = local.agent_member
}

resource "google_project_iam_member" "certificate_manager" {
  project = var.project_id
  role    = "roles/certificatemanager.editor"
  member  = local.agent_member
}

# On the zone only: the network layer reads it and writes the scope's A record,
# the distribution layer the certificate's DNS authorization CNAME.
resource "google_dns_managed_zone_iam_member" "agent" {
  project      = local.dns_project_id
  managed_zone = var.dns_zone_name
  role         = "roles/dns.admin"
  member       = local.agent_member
}

# State: objects under the static-files prefix only, plus bucket-level reads
# (the gcs backend lists the prefix).
resource "google_storage_bucket_iam_member" "state" {
  bucket = var.state_bucket
  role   = "roles/storage.objectAdmin"
  member = local.agent_member

  condition {
    title       = "nullplatform-static-files-state"
    description = "OpenTofu state of the static-files scopes only."
    expression  = "resource.type == \"storage.googleapis.com/Bucket\" || resource.name.startsWith(\"projects/_/buckets/${var.state_bucket}/objects/${var.state_prefix}\")"
  }
}

# Creating a backend bucket checks, with the caller's identity, that the bucket
# it points to is visible: without storage.buckets.get on the assets bucket
# the create fails with "Access denied to the Cloud Storage bucket". Granted
# on that bucket only, not through the project-wide custom role.
resource "google_storage_bucket_iam_member" "assets_agent" {
  bucket = var.assets_bucket
  role   = "roles/storage.legacyBucketReader"
  member = local.agent_member
}

# -----------------------------------------------------------------------------
# Private Bucket Access: the load balancer reads the private assets bucket as
# its service agent. Shared by every scope, so it lives here and not in the
# scope (a per-scope grant would revoke all access when one scope is deleted).
# -----------------------------------------------------------------------------

# GCP creates the https-lb service agent with the project's first backend
# bucket. This one serves nothing (no URL map points to it) and has no CDN.
resource "google_compute_backend_bucket" "lb_service_agent" {
  count = var.grant_private_bucket_access && var.ensure_lb_service_agent ? 1 : 0

  project     = var.project_id
  name        = "${lower(replace(var.name_prefix, "/[^a-zA-Z0-9-]/", "-"))}-sf-lb-agent"
  description = "Placeholder that makes GCP create the load balancer service agent (static files Private Bucket Access). Serves nothing."
  bucket_name = var.assets_bucket
  enable_cdn  = false

  depends_on = [google_project_service.this]
}

resource "google_storage_bucket_iam_member" "private_bucket_access" {
  count = var.grant_private_bucket_access ? 1 : 0

  bucket = var.assets_bucket
  role   = "roles/storage.objectViewer"
  member = local.lb_service_agent

  depends_on = [google_compute_backend_bucket.lb_service_agent]
}
