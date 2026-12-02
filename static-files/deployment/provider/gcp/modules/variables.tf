variable "gcp_provider" {
  description = "GCP provider configuration"
  type = object({
    project      = string
    region       = string
    state_bucket = string
  })
}

variable "provider_resource_tags_json" {
  description = "Resource tags as JSON object - applied as default labels to all GCP resources that support labels"
  type        = map(string)
  default     = {}
}
