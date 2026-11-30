output "agent_member" {
  description = "Workload Identity principal of the agent that received the roles"
  value       = local.agent_member
}

output "compute_role_id" {
  description = "Custom role with the load balancer permissions"
  value       = google_project_iam_custom_role.compute.id
}

output "lb_service_agent" {
  description = "Load balancer service agent that reads the assets bucket (Private Bucket Access)"
  value       = local.lb_service_agent
}

# One to one with the scope configuration fields of each environment.
output "scope_configuration" {
  description = "Values for the static-files scope configuration (provider, network and distribution blocks)"
  value = {
    cloud_provider = "gcp"
    provider = {
      gcp_project      = var.project_id
      gcp_state_bucket = var.state_bucket
    }
    network = {
      gcp_network       = "cloud_dns"
      gcp_dns_zone_name = var.dns_zone_name
      gcp_dns_project   = local.dns_project_id
    }
    distribution = {
      gcp_distribution  = "cloud_cdn"
      gcp_assets_bucket = var.assets_bucket
    }
  }
}
