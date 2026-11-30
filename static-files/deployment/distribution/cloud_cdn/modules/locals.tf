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

  # Fingerprinted assets: from the build ("/frontends/1/2/assets/"), or, with
  # shared assets, from the application's folder, the build prefix's parent
  # ("/frontends/1/assets/"), which keeps every build's files.
  distribution_assets_dir            = trim(var.distribution_assets_path, "/")
  distribution_prefix_parts          = local.distribution_prefix_trimmed == "" ? [] : split("/", local.distribution_prefix_trimmed)
  distribution_app_folder            = join("/", slice(local.distribution_prefix_parts, 0, max(length(local.distribution_prefix_parts) - 1, 0)))
  distribution_shared_assets_prefix  = local.distribution_app_folder == "" ? "/${local.distribution_assets_dir}/" : "/${local.distribution_app_folder}/${local.distribution_assets_dir}/"
  distribution_assets_rewrite_prefix = var.distribution_shared_assets ? local.distribution_shared_assets_prefix : "${local.distribution_rewrite_prefix}${local.distribution_assets_dir}/"

  distribution_invalidation_url = "https://compute.googleapis.com/compute/v1/projects/${var.gcp_provider.project}/global/urlMaps/${google_compute_url_map.static.name}/invalidateCache"

  distribution_invalidate_once      = "'${var.distribution_gcp_api}' POST '${local.distribution_invalidation_url}' '${jsonencode({ path = "/*" })}'"
  distribution_invalidation_command = var.distribution_invalidation_delay > 0 ? "${local.distribution_invalidate_once} && sleep ${var.distribution_invalidation_delay} && ${local.distribution_invalidate_once}" : local.distribution_invalidate_once

  # Cross-module references (consumed by network/cloud_dns): an A record to
  # the scope's global address.
  distribution_target_domain = google_compute_global_address.static.address
  distribution_record_type   = "A"
}
