variable "security_cloud_armor_policy_name" {
  description = "Name of an existing Cloud Armor edge security policy (CLOUD_ARMOR_EDGE) in the scope's project, attached to the backend bucket."
  type        = string

  validation {
    condition     = can(regex("^[a-z]([-a-z0-9]{0,61}[a-z0-9])?$", var.security_cloud_armor_policy_name))
    error_message = "security_cloud_armor_policy_name must be a Cloud Armor policy name, not its full path."
  }
}
