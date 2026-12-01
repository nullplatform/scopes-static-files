variable "distribution_bucket_name" {
  description = "Cloud Storage bucket holding the builds (the scope's assets bucket)"
  type        = string
}

variable "distribution_app_name" {
  description = "<application>-<scope>-<scope id>: names the scope's resources"
  type        = string
}

variable "distribution_path_prefix" {
  description = "Prefix of the build in the bucket (e.g. /frontends/123/456), or a placeholder before the first deployment"
  type        = string
}

variable "distribution_default_ttl" {
  description = "Seconds Cloud CDN keeps a response at the edge (every deployment invalidates it)"
  type        = number
  default     = 3600

  validation {
    condition     = var.distribution_default_ttl >= 0 && var.distribution_default_ttl <= 31536000 && floor(var.distribution_default_ttl) == var.distribution_default_ttl
    error_message = "distribution_default_ttl must be a whole number of seconds between 0 and 31536000."
  }
}

variable "distribution_client_ttl" {
  description = "Seconds browsers may cache a response (keeps a new index.html from waiting on browser caches)"
  type        = number
  default     = 60

  validation {
    condition     = var.distribution_client_ttl >= 0 && var.distribution_client_ttl <= 31536000 && floor(var.distribution_client_ttl) == var.distribution_client_ttl
    error_message = "distribution_client_ttl must be a whole number of seconds between 0 and 31536000."
  }
}

variable "distribution_gcp_api" {
  description = "Absolute path of utils/gcp_api, used to invalidate the cache"
  type        = string
}

variable "distribution_assets_path" {
  description = "URL path of the fingerprinted assets (e.g. /assets/). Served without the SPA fallback, so a missing file is a 404"
  type        = string
  default     = "/assets/"

  validation {
    condition     = can(regex("^/[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*/$", var.distribution_assets_path))
    error_message = "distribution_assets_path must start and end with '/' and name a folder, e.g. /assets/."
  }
}

variable "distribution_shared_assets" {
  description = "Serve the assets path from the application's folder, shared by every build (<app folder>/<assets path>), instead of from the build. CI must upload the assets there too"
  type        = bool
  default     = false
}

variable "distribution_invalidation_delay" {
  description = "Seconds between the two cache invalidations of a deployment (0 sends only the first). Longer than the URL map propagation, which takes a few minutes"
  type        = number
  default     = 300

  validation {
    condition     = var.distribution_invalidation_delay >= 0 && var.distribution_invalidation_delay <= 1800 && floor(var.distribution_invalidation_delay) == var.distribution_invalidation_delay
    error_message = "distribution_invalidation_delay must be a whole number of seconds between 0 and 1800."
  }
}


variable "distribution_deployment_id" {
  description = "Id of the deployment being applied (empty on scope actions); a new one invalidates the cache even when the build does not change"
  type        = string
  default     = ""
}
