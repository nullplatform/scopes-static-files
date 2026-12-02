locals {
  distribution_full_domain = local.network_full_domain

  # GCP resource names: lowercase letters, digits and hyphens, start with a
  # letter, at most 63 characters. "<app>-<scope>-<id>" is truncated but keeps
  # the scope id, which makes the name unique in the project.
  distribution_name_parts = split("-", lower(var.distribution_app_name))
  distribution_scope_id   = element(local.distribution_name_parts, length(local.distribution_name_parts) - 1)
  distribution_name_slug = trim(replace(
    join("-", slice(local.distribution_name_parts, 0, length(local.distribution_name_parts) - 1)),
    "/[^a-z0-9-]/", "-"
  ), "-")
  distribution_name_room     = 63 - length("sf--") - length(local.distribution_scope_id)
  distribution_resource_name = "sf-${trim(substr(local.distribution_name_slug, 0, local.distribution_name_room), "-")}-${local.distribution_scope_id}"

  # "/frontends/app/build" -> "/frontends/app/build/"; "/" stays "/".
  distribution_prefix_trimmed = trim(var.distribution_path_prefix, "/")
  distribution_rewrite_prefix = local.distribution_prefix_trimmed == "" ? "/" : "/${local.distribution_prefix_trimmed}/"
  distribution_index_path     = "${local.distribution_rewrite_prefix}index.html"

  # Folder that holds every build of the app: the deployed build's parent
  # ("/frontends/app/build/" -> "/frontends/app/"; a build at the bucket root
  # or one level deep -> "/").
  distribution_prefix_parts = local.distribution_prefix_trimmed == "" ? [] : split("/", local.distribution_prefix_trimmed)
  distribution_builds_root  = length(local.distribution_prefix_parts) <= 1 ? "/" : "/${join("/", slice(local.distribution_prefix_parts, 0, length(local.distribution_prefix_parts) - 1))}/"

  distribution_invalidation_url = "https://compute.googleapis.com/compute/v1/projects/${var.gcp_provider.project}/global/urlMaps/${google_compute_url_map.static.name}/invalidateCache"

  distribution_invalidation_command = "'${var.distribution_gcp_api}' POST '${local.distribution_invalidation_url}' '${jsonencode({ path = "/*" })}'"

  # Cross-module references (consumed by network/cloud_dns): an A record to
  # the scope's global address.
  distribution_target_domain = google_compute_global_address.static.address
  distribution_record_type   = "A"
}
