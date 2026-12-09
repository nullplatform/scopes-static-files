variable "project_id" {
  description = "Project where the scopes create their load balancers and certificates."
  type        = string
}

variable "name_prefix" {
  description = "Prefix of the custom role id, unique per installation (typically the cluster name). Custom role ids are unique per project and a deleted one stays reserved for weeks, so a fixed name collides in a shared project."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_.-]{0,40}$", var.name_prefix))
    error_message = "name_prefix must start with a letter and use at most 41 letters, digits, '_', '.' or '-'."
  }
}

variable "workload_identity_project_id" {
  description = "Project of the GKE cluster where the agent runs (its workload identity pool is <project>.svc.id.goog). Defaults to project_id."
  type        = string
  default     = ""
}

variable "agent_namespace" {
  description = "Kubernetes namespace of the agent's service account. The static-files worker runs as the agent's service account."
  type        = string
  default     = "nullplatform-tools"
}

variable "agent_service_account" {
  description = "Kubernetes service account of the agent."
  type        = string
  default     = "nullplatform-agent"
}

variable "state_bucket" {
  description = "Cloud Storage bucket that holds the scopes' OpenTofu state (provider.gcp_state_bucket)."
  type        = string
}

variable "state_prefix" {
  description = "Object prefix the agent can manage in the state bucket. build_context names every scope's state under it."
  type        = string
  default     = "nullplatform/scopes/static-files/"
}

variable "assets_bucket" {
  description = "Private Cloud Storage bucket with the builds (distribution.gcp_assets_bucket)."
  type        = string
}

variable "dns_zone_name" {
  description = "Cloud DNS public managed zone resource name (network.gcp_dns_zone_name)."
  type        = string
}

variable "dns_project_id" {
  description = "Project of the managed zone. Defaults to project_id."
  type        = string
  default     = ""
}

variable "grant_private_bucket_access" {
  description = "Grant roles/storage.objectViewer on the assets bucket to the load balancer's service agent (Private Bucket Access). Required unless the bucket is public."
  type        = bool
  default     = true
}

variable "ensure_lb_service_agent" {
  description = "Create a placeholder backend bucket so the load balancer's service agent (service-<number>@https-lb.iam.gserviceaccount.com) exists before the Private Bucket Access grant. GCP creates that agent with the project's first backend bucket; turn this off when the project already has one. It uses one backend bucket of the project's quota and costs nothing."
  type        = bool
  default     = true
}

variable "enable_apis" {
  description = "Enable the compute, certificatemanager and dns APIs. Off by default: most setups manage APIs elsewhere."
  type        = bool
  default     = false
}
