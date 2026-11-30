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
