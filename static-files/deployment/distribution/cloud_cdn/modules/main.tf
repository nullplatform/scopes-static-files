# =============================================================================
# Cloud CDN distribution
#
# One global external Application Load Balancer per scope, HTTPS only, with
# Cloud CDN on a backend bucket that points to the shared assets bucket. The
# scope owns everything here (see resolve_tofu_action); the bucket and the
# load balancer's read access to it (Private Bucket Access) belong to the
# customer's infrastructure (specs/requirements/gcp).
#
# A backend bucket has no origin path: the URL map rewrites every request to
# the build's prefix, and each deployment moves that prefix and invalidates
# the cache.
# =============================================================================

resource "google_compute_global_address" "static" {
  name = local.distribution_resource_name
}

resource "google_compute_backend_bucket" "static" {
  name        = local.distribution_resource_name
  description = "Static files of ${var.distribution_app_name}"
  bucket_name = var.distribution_bucket_name
  enable_cdn  = true

  # Cloud Armor edge policy from the security layer (null with security=none).
  # The platform team owns it; the scope only attaches it.
  edge_security_policy = local.security_cloud_armor_policy

  cdn_policy {
    # Required by Private Bucket Access. It ignores max_ttl (the API stores 0),
    # so max_ttl is not set: declaring it shows a change on every plan.
    cache_mode  = "FORCE_CACHE_ALL"
    default_ttl = var.distribution_default_ttl
    client_ttl  = var.distribution_client_ttl
  }
}

resource "google_compute_url_map" "static" {
  name            = local.distribution_resource_name
  description     = "Serves ${local.distribution_full_domain}"
  default_service = google_compute_backend_bucket.static.id

  # Every host goes through the rewrite. Matching only the scope's domain
  # would leave requests to the bare IP on default_service, which serves the
  # whole shared bucket.
  host_rule {
    hosts        = ["*"]
    path_matcher = "static"
  }

  path_matcher {
    name            = "static"
    default_service = google_compute_backend_bucket.static.id

    # The home page reads the build's index.html directly.
    route_rules {
      priority = 1
      service  = google_compute_backend_bucket.static.id

      match_rules {
        full_path_match = "/"
      }

      route_action {
        url_rewrite {
          path_prefix_rewrite = local.distribution_index_path
        }
      }
    }

    # Build-addressed files: /_b/<build>/<path> reads <path> from that build's
    # folder (a sibling of the deployed one), whatever build is deployed. A
    # SPA built with its public path set to /_b/<build>/ (Vite base, Webpack
    # publicPath) finds its files on every edge while a deployment's URL map
    # change propagates, so the old and the new index.html both load. Before
    # the extension rules, which would read the deployed build instead.
    route_rules {
      priority = 5
      service  = google_compute_backend_bucket.static.id

      match_rules {
        path_template_match = "/_b/{build=*}/{path=**}"
      }

      route_action {
        url_rewrite {
          path_template_rewrite = "${local.distribution_builds_root}{build}/{path}"
        }
      }
    }

    # Files, by extension: each one is served from the build, without any
    # SPA fallback, so a missing file is a 404 (not cached) instead of an
    # index.html served as JavaScript or CSS. The URL map rejects regular
    # expressions and a variable extension, so there is one rule per
    # extension, with a fixed suffix in the path template.
    dynamic "route_rules" {
      for_each = var.distribution_file_extensions

      content {
        priority = 10 + route_rules.key
        service  = google_compute_backend_bucket.static.id

        match_rules {
          path_template_match = "/{path=**}.${route_rules.value}"
        }

        route_action {
          url_rewrite {
            path_template_rewrite = "${local.distribution_rewrite_prefix}{path}.${route_rules.value}"
          }
        }
      }
    }

    # Everything else is a client-side route (/customers/123): it reads the
    # build's index.html directly, as Front Door rewrites paths without a
    # file extension. Not through a 404 and a custom error response: with
    # Cloud CDN that path answers the full index.html only the first time
    # for each URL, and an empty 200 from then on, which the CDN caches.
    route_rules {
      priority = 1000
      service  = google_compute_backend_bucket.static.id

      match_rules {
        path_template_match = "/**"
      }

      route_action {
        url_rewrite {
          path_template_rewrite = local.distribution_index_path
        }
      }
    }
  }
}

# Google-managed certificate validated by DNS: it becomes active before any
# traffic reaches the load balancer (about 5 minutes in tests).
resource "google_certificate_manager_dns_authorization" "static" {
  name   = local.distribution_resource_name
  domain = local.distribution_full_domain
}

resource "google_dns_record_set" "certificate_validation" {
  project      = local.network_dns_project
  managed_zone = local.network_dns_zone_name
  name         = google_certificate_manager_dns_authorization.static.dns_resource_record[0].name
  type         = google_certificate_manager_dns_authorization.static.dns_resource_record[0].type
  ttl          = 300
  rrdatas      = [google_certificate_manager_dns_authorization.static.dns_resource_record[0].data]
}

resource "google_certificate_manager_certificate" "static" {
  name = local.distribution_resource_name

  managed {
    domains            = [local.distribution_full_domain]
    dns_authorizations = [google_certificate_manager_dns_authorization.static.id]
  }
}

resource "google_certificate_manager_certificate_map" "static" {
  name = local.distribution_resource_name
}

resource "google_certificate_manager_certificate_map_entry" "static" {
  name         = local.distribution_resource_name
  map          = google_certificate_manager_certificate_map.static.name
  hostname     = local.distribution_full_domain
  certificates = [google_certificate_manager_certificate.static.id]
}

resource "google_compute_target_https_proxy" "static" {
  name            = local.distribution_resource_name
  url_map         = google_compute_url_map.static.id
  certificate_map = "//certificatemanager.googleapis.com/${google_certificate_manager_certificate_map.static.id}"

  depends_on = [google_certificate_manager_certificate_map_entry.static]
}

# HTTPS only: no :80 rule, so plain http gets no answer and the scope costs a
# single forwarding rule.
resource "google_compute_global_forwarding_rule" "https" {
  name                  = local.distribution_resource_name
  target                = google_compute_target_https_proxy.static.id
  ip_address            = google_compute_global_address.static.id
  port_range            = "443"
  load_balancing_scheme = "EXTERNAL_MANAGED"
}

# Drop the previous build from the edge whenever the prefix changes. With
# FORCE_CACHE_ALL every response is cached, so this is required, not an
# optimization. Same role as the CloudFront invalidation and the Front Door
# purge.
# It runs on every deployment, not only when the build changes: deploying the
# same build again has to clear a cache an earlier deployment left stale.
resource "terraform_data" "cache_invalidation" {
  triggers_replace = [
    local.distribution_rewrite_prefix,
    var.distribution_deployment_id,
  ]

  provisioner "local-exec" {
    command = local.distribution_invalidation_command
  }

  depends_on = [
    google_compute_url_map.static,
    google_compute_global_forwarding_rule.https,
  ]
}
