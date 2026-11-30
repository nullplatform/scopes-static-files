# GCP Cloud CDN distribution

Design for serving static-files scopes on GCP, with a Cloud Storage bucket as
the origin and a global external Application Load Balancer with Cloud CDN as
the CDN. It adds the `gcp` cloud provider next to `aws` and `azure`.

Status: **implemented**: provider, network and distribution layers,
requirements module and scope configuration.

## Why

The scope supports AWS (CloudFront) and Azure (Front Door). GCP exists only as
an unused `deployment/tofu_state/gcp` stub and as names in the README
(`gcp`, `cloud_dns`, `gcs-cdn`) with no layer behind them, and there is no
`specs/requirements/gcp`. Customers on GKE get no static-files scope.

On GCP the only CDN that serves a Cloud Storage bucket under a custom domain is
Cloud CDN on a global external Application Load Balancer with a **backend
bucket**. A backend bucket has no origin path, so the URL map rewrites the path
to the build prefix instead. That is the resource every deployment changes.

## Topology: one load balancer per scope, HTTPS only

Decision (option A in the analysis):

- Each scope owns its whole chain, in its own state: a global IP, a backend
  bucket with Cloud CDN, a URL map, a target HTTPS proxy, one forwarding rule
  on `:443`, and its certificate. Nothing a scope creates is shared, so no
  apply ever edits another scope's resources, as with CloudFront.
- The assets bucket is shared and read-only to the scope. The customer creates
  it, like the DNS zone.
- **HTTPS only.** No `:80` forwarding rule and no HTTP-to-HTTPS redirect. A
  plain `http://` request gets no answer. That keeps one forwarding rule per
  scope.
- **A DNS zone is mandatory.** The load balancer has no default hostname (only
  an IP), and the certificate needs a domain. A scope without a network layer
  cannot be served, the same rule as Front Door.

Rejected for v1: one load balancer per environment with a shared URL map
(option B). It is cheaper with many scopes, but every deployment would edit a
resource that no scope's state can own, which needs read-modify-write with the
API fingerprint outside OpenTofu. Kept as a possible `cloud_cdn_shared` layer.

Cost (global forwarding rules are billed per project): the first 5 share
0.025 USD/hour (about 18 USD/month), each additional rule is 0.01 USD/hour
(about 7.30 USD/month). Ten scopes come to about 55 USD/month, thirty to about
201 USD/month, before Cloud CDN and data processing.

## Lifecycle: the scope owns the load balancer

The IP and the certificate are created when the scope is created, so the
certificate is active and the DNS record exists before the first deployment.
This is the Front Door mapping, not the CloudFront one. New row in
`deployment/scripts/resolve_tofu_action`:

| Phase | `cloud_cdn` | Effect |
|---|---|---|
| `scope-apply` | apply | Creates the chain. The URL map serves a placeholder prefix with no objects, so the domain answers 404 until the first deployment. |
| `scope-delete` | destroy | Removes everything the scope created. |
| `deployment-apply` | apply | Moves the rewrite to the build prefix and invalidates the cache. |
| `deployment-delete` | skip | Deleting a deployment changes nothing; the scope keeps serving. |

The state key stays the one `build_context` builds today
(`nullplatform/scopes/static-files/<namespace>/<app>/<scope>-<id>`), used as
the `prefix` of the `gcs` backend.

## Layers

### `provider/gcp` (replaces `tofu_state/gcp`)

Same shape as `provider/aws`: the setup validates the configuration and
registers the module. The old stub reads `GCP_PROJECT`, `GCP_REGION` and
`TOFU_STATE_BUCKET` from the environment only and no workflow loads it; it is
removed.

- Inputs: `provider.gcp_project`, `provider.gcp_region`,
  `provider.gcp_state_bucket` (env fallbacks `GCP_PROJECT`, `GCP_REGION` and
  `TOFU_PROVIDER_BUCKET`, the same state-bucket variable as AWS).
- `gcp_provider = { project, region, state_bucket }`, plus
  `provider_resource_tags_json` turned into GCP labels (lowercase keys and
  values, 63 characters).
- `backend "gcs" {}` with `-backend-config=bucket=` from the setup and the state key as
  `-backend-config=prefix=` from `build_context`, which keeps `key=` for the s3 and
  azurerm backends (gcs rejects `key`).
- Credentials: none in the scope. The worker runs as the agent's Kubernetes
  service account and the google provider gets a token through Workload
  Identity (Application Default Credentials). `utils/assume_role_step` already
  skips when no role is resolved, so it stays in the workflows unchanged.

### `network/cloud_dns`

- Inputs: `network.gcp_network = "cloud_dns"`, `network.gcp_dns_zone_name` (the
  Cloud DNS managed zone **resource name**, not the domain; falls back to
  `networking.public_dns_zone_name` of the `cloud-providers` provider, as Azure
  DNS does), optional `network.gcp_dns_project` (defaults to
  `provider.gcp_project`, then `GCP_PROJECT`).
- The setup reads the zone through the Cloud DNS REST API with
  `utils/gcp_api`, fails on a private zone, takes the domain from `dnsName`,
  sets `network_subdomain = <application>-<scope>` and patches the scope's
  domain in nullplatform (skipped on destroy), exactly as `azure_dns/setup`
  does.
- `utils/gcp_api`: a small REST client (`curl` + `jq`) with a token from the
  GKE metadata server (`GCP_ACCESS_TOKEN` overrides it for local runs). The
  worker image ships no `gcloud`, and adding it would weigh hundreds of MB.
- Module: one `google_dns_record_set` of type `A` pointing to
  `distribution_target_domain` (the IP), TTL 300, or a `CNAME` when the
  distribution says so. It exposes `network_dns_zone_name` and
  `network_dns_project` as locals for the certificate's DNS authorization
  record.

### `distribution/cloud_cdn`

Inputs: `distribution.gcp_distribution = "cloud_cdn"`,
`distribution.gcp_assets_bucket` (required by the schema; env fallback
`GCP_ASSETS_BUCKET`), and the cache keys below. Every resource is named
`sf-<application>-<scope>-<scope id>`, truncated to 63 characters but always
ending with the scope id.

| Resource | Notes |
|---|---|
| `google_compute_global_address` | The scope's IP. Output as `distribution_target_domain`. |
| `google_compute_backend_bucket` | Points to the assets bucket, `enable_cdn = true`, `cache_mode = FORCE_CACHE_ALL` (required by Private Bucket Access). Do not set `max_ttl`: that mode ignores it and the API stores 0, a permanent plan diff. One per scope (see quotas). |
| `google_compute_url_map` | A host rule `*` to one path matcher: every host goes through the rewrite, because a rule for the scope's domain only would leave requests to the bare IP on `default_service`, which serves the whole shared bucket. In it, a route rule with `match_rules.prefix_match = "/"` and `route_action.url_rewrite.path_prefix_rewrite = "/<asset prefix>/"`. **Not** the map's `default_route_action`: with no prefix matched it rewrites the whole path, so every request lands on the SPA fallback. The path matcher's `default_custom_error_response_policy` maps `404` to `/<asset prefix>/index.html` with response code `200`. |
| `google_certificate_manager_dns_authorization` + `google_dns_record_set` (CNAME) | Validates the domain before traffic arrives. The CNAME goes in the scope's zone, like the Front Door `_dnsauth` TXT. |
| `google_certificate_manager_certificate` | Google-managed, for `<app>-<scope>.<domain>`. |
| `google_certificate_manager_certificate_map` + `_entry` | One map per scope with one entry, attached to the proxy. |
| `google_compute_target_https_proxy` | `certificate_map` set, `quic_override = NONE`. |
| `google_compute_global_forwarding_rule` | `:443`, `load_balancing_scheme = EXTERNAL_MANAGED`. |
| `terraform_data` (invalidation) | Triggered when the rewrite prefix changes. A `local-exec` runs `utils/gcp_api POST …/urlMaps/<name>/invalidateCache` with path `/*`; the setup passes the helper's absolute path because OpenTofu runs from the composed directory. |

Asset URL: the setup derives bucket and prefix from `.asset.url`, accepting
`gs://<bucket>/<prefix>` and `https://storage.googleapis.com/<bucket>/<prefix>`.
On scope phases there is no asset: the bucket comes from
`gcp_assets_bucket` and the rewrite points to a placeholder prefix
(`/_np/<scope id>/placeholder/`), as Front Door does. On deployments a bucket
different from `gcp_assets_bucket` fails, so a domain never serves another
bucket.

Cache: fixed to `FORCE_CACHE_ALL`, which Private Bucket Access requires, so
there is no cache mode field. Every successful response is cached whatever its
headers, so the invalidation on each deployment is mandatory, not an
optimization. Configurable: `distribution.gcp_default_ttl` (edge, default
3600 s) and `gcp_client_ttl` (browser, default 60 s, at most the edge TTL), so
a new `index.html` reaches browsers soon after a deployment. Per-path behaviors
(as CloudFront `behaviors`) are out of v1.

**Deployments without a broken page.** Cloud CDN keys its cache on the
request URL, not on the rewritten path, and a URL map change takes minutes to
reach every edge. Found on a real deployment: the invalidation sent with the
URL map change finished in 0.2 s, edges still on the old map cached the
previous `index.html` again (for the edge TTL), and once the new map arrived
that page asked for a CSS file the new build does not have; the SPA fallback
answered it with `index.html` (200, `text/html`) and the page lost its styles.
Three measures:

- **Assets route without the SPA fallback.** A first route rule matches
  `distribution.gcp_assets_path` (default `/assets/`); the SPA fallback is a
  `custom_error_response_policy` of the build route only, so a missing asset is
  a 404 and is never cached as HTML.
- **Shared assets** (`distribution.gcp_shared_assets`, off by default). The
  assets route rewrites to the application's folder, the build prefix's parent
  (`frontends/<app>/assets/`), which keeps every build's fingerprinted files.
  An `index.html` of the previous build keeps finding its files while a
  deployment propagates, so the page never loses its styles. CI uploads the
  assets there as well as into the build; a bucket lifecycle rule can expire
  old ones.
- **Second invalidation** after `distribution.gcp_invalidation_delay` (default
  300 s), once the URL map change has reached every edge. It removes what was
  cached from the old map; the deployment takes that much longer.

**Deployments without a broken page.** Cloud CDN keys its cache on the
request URL, not on the rewritten path, and a URL map change takes minutes to
reach every edge. Found on a real deployment: the invalidation sent with the
URL map change finished in 0.2 s, edges still on the old map cached the
previous `index.html` again (for the edge TTL), and once the new map arrived
that page asked for a CSS file the new build does not have; the SPA fallback
answered it with `index.html` (200, `text/html`) and the page lost its styles.
Three measures:

- **Assets route without the SPA fallback.** A first route rule matches
  `distribution.gcp_assets_path` (default `/assets/`); the SPA fallback is a
  `custom_error_response_policy` of the build route only, so a missing asset is
  a 404 and is never cached as HTML.
- **Shared assets** (`distribution.gcp_shared_assets`, off by default). The
  assets route rewrites to the application's folder, the build prefix's parent
  (`frontends/<app>/assets/`), which keeps every build's fingerprinted files.
  An `index.html` of the previous build keeps finding its files while a
  deployment propagates, so the page never loses its styles. CI uploads the
  assets there as well as into the build; a bucket lifecycle rule can expire
  old ones.
- **Second invalidation** after `distribution.gcp_invalidation_delay` (default
  300 s), once the URL map change has reached every edge. It removes what was
  cached from the old map; the deployment takes that much longer.

Private Bucket Access is a grant on the shared bucket, so it lives in
`specs/requirements/gcp`, not in the scope: a per-scope grant would revoke
every scope's access when one scope is deleted.

### `security`

`gcp_security = "none"` only in v1. A `cloud_armor` layer (edge security policy
on the backend bucket) can follow; the project quota is 10 policies by default.

## Scope configuration

`specs/scope-configuration.json.tpl` gets a `gcp` branch next to `aws` and
`azure`:

```json
{
  "cloud_provider": "gcp",
  "provider":     { "gcp_project": "…", "gcp_region": "us-east1", "gcp_state_bucket": "…" },
  "network":      { "gcp_network": "cloud_dns", "gcp_dns_zone_name": "…" },
  "distribution": { "gcp_distribution": "cloud_cdn", "gcp_assets_bucket": "…", "gcp_default_ttl": 3600 },
  "security":     { "gcp_security": "none" }
}
```

`build_context` messages that list `aws` or `azure` add `gcp`.

## Requirements module: `specs/requirements/gcp`

What the customer's infrastructure layer consumes; see its
[README](../../static-files/specs/requirements/gcp/README.md). It creates no
serving infrastructure (each scope owns its load balancer) and grants, to the
agent's Kubernetes service account through Workload Identity Federation:

- A custom role with exactly the compute permissions the chain needs, instead
  of `roles/compute.loadBalancerAdmin`. Its id comes from `name_prefix` (the
  cluster name): custom role ids are unique per project and stay reserved for
  weeks after deletion. All its permissions exist; the `compute.urlMaps.*` and
  `setLabels` ones are at the `TESTING` level for custom roles.
- `roles/certificatemanager.editor` on the project.
- `roles/dns.admin` on the managed zone only.
- `roles/storage.objectAdmin` on the state bucket, conditioned to the
  `nullplatform/scopes/static-files/` prefix.
- `roles/storage.legacyBucketReader` on the assets bucket: creating a backend
  bucket checks the caller can see the bucket (`storage.buckets.get`).

And **Private Bucket Access**: `roles/storage.objectViewer` on the assets bucket
for `service-<project number>@https-lb.iam.gserviceaccount.com`. That agent
exists only after the project's first backend bucket, so the module creates a
placeholder backend bucket (no CDN, no URL map, no cost) before the grant;
`ensure_lb_service_agent = false` skips it when the project already has one.
APIs (`compute`, `certificatemanager`, `dns`) only with `enable_apis = true`.
Its `scope_configuration` output maps one to one to the scope configuration.

## Asset name

A deployment picks the asset to serve by `scope.asset_name` among the assets
of the release's build, and the UI refuses to deploy a scope without one
("Asset name is required"). The platform leaves it `null` for agent-backed
scope types, so the deployment workflow ends with `ensure_asset_name`: on
`scope-apply`, after a successful `tofu`, it sets the scope's asset name to
`STATIC_FILES_ASSET_NAME` (default `main`) unless it already has one. It never
overwrites a name, and a failure only warns: the scope's resources are already
in place and the name can be set from the scope's settings. It applies to AWS
and Azure too.

## Asset publishing

The CI uploads the bundle and registers the asset itself, as on AWS and Azure:

```bash
gcloud storage cp --recursive ./dist "gs://$ASSETS_BUCKET/frontends/$application_id/$build_id"
np asset create --body "{\"type\":\"bundle\",\"name\":\"main\",\"build_id\":$build_id,
  \"application_id\":$application_id,
  \"url\":\"gs://$ASSETS_BUCKET/frontends/$application_id/$build_id\",\"metadata\":{}}"
```

The CI authenticates with Workload Identity Federation (OIDC) or a service
account key; that is the customer's choice and not part of the scope.

## Other changes

- `deployment/instance/list_instances`: for now a **placeholder** on `gcp`:
  one `Running` instance named after the scope's load balancer, without
  calling the API. The full version would find the forwarding rule by the
  `scope_id` label, report `Pending` until the certificate is `ACTIVE`, and
  show the IP, the domain and the build prefix being served (it needs
  `compute.globalForwardingRules.list` in the requirements role). Logs and
  metrics are not cloud-specific.
- Worker image: no new CLI. `curl` and `jq` already cover the invalidation and
  the setup checks.
- README: replace the aspirational `gcp`, `cloud_dns`, `gcs-cdn` names with
  the real layers.

## Quotas (per project)

One scope consumes one global address, one backend bucket, one URL map, one
target HTTPS proxy, one global managed forwarding rule and one certificate
map. Defaults seen on a project: 100 URL maps, 100 proxies, 150 forwarding
rules, **30 backend buckets**. Backend buckets are the first limit: request an
increase, or move to one backend bucket per assets bucket (created by the
requirements module) if cache settings per scope are not needed.

## Spike results (2026-11-30)

A throwaway stack on a test project, one scope's chain with a private bucket:

| # | Question | Result |
|---|---|---|
| 1 | Rewrite and SPA fallback on a backend bucket | **Works**, with the rewrite on a `prefix_match = "/"` route rule (see the URL map row). `/` and unknown paths serve the build's `index.html` with 200, existing files are served as is, and a missing file (`/assets/missing.js`) also gets `index.html` with 200. |
| 2 | Private assets bucket | **Works with Private Bucket Access**: `objectViewer` for the `https-lb` service agent plus `FORCE_CACHE_ALL`. Without it, GCS answers 403 `AccessDenied` through the load balancer. Granting `cloud-cdn-fill` does not help. The grant took about 30 s to apply. |
| 3 | `gs://` asset URLs | **Accepted** by the nullplatform API on `bundle` assets. |
| 4 | Certificate timing | Certificate Manager with DNS authorization: **active about 4 to 5 minutes** after the apply. Creating it on `scope-apply` leaves it ready before the first deployment. |
| — | Deployment (prefix change + invalidation) | The apply and the invalidation request took 43 s. **The new build was served everywhere after about 3 min 20 s**, while some requests still got the old build. A deployment is not instant. |

## Testing

- BATS for every setup: missing fields, zone lookup, asset URL parsing
  (`gs://`, `https://storage.googleapis.com/…`, wrong bucket), scope phase
  without an asset.
- `tofu test` with `mock_provider "google"` for each module: rewrite prefix,
  SPA rule, invalidation trigger only on prefix change, labels.
- Integration: GCP mocks next to `aws_mocks` and `azure_mocks`.
- `resolve_tofu_action`: the four `cloud_cdn` rows.

## Future work: canary and A/B releases

Today a deployment moves the URL map's rewrite to the new build at once: one
build serves at a time. The global external Application Load Balancer can
split traffic, so a gradual release is possible. Three options, from the
least to the most integrated:

1. **Weight-based split.** A route rule's `weightedBackendServices` splits
   requests between services by weight (90/10, 50/50). The weight is between
   backend services, not between prefixes, and the prefix rewrite belongs to
   the route, not the backend: two builds would need two backend buckets, each
   serving its own bucket, or the builds copied to fixed per-color prefixes
   (`/.../blue/`, `/.../green/`). A per-request split also mixes versions in a
   single-page app (the `index.html` of one build, the JavaScript of the
   other), so it needs session affinity.
2. **Rule-based variant (header, cookie or query string).** A higher-priority
   route rule matches `headerMatches` (a cookie such as `np-variant=b`, or an
   `X-Variant: b` header) or `queryParameterMatches`, and rewrites to the
   prefix of build B; everything else keeps the default rewrite to build A.
   Each rule has its own rewrite, so this works with **one backend bucket and
   two prefixes**, no copies, and a user stays on one variant. The cookie is
   set by the application or an experimentation layer (A/B), carried only by
   internal users (internal canary), or assigned at random on the first visit
   by the application (a real percentage).
3. **Integrated with the scope's blue-green actions.** The scope already
   exposes `start-blue-green`, `finalize-blue-green` and `rollback-deployment`;
   on GCP `start-blue-green` currently deploys like `start-initial`. The
   `cloud_cdn` layer could add option 2's rule with the new build as variant B
   on `start-blue-green`, move the default rewrite to it on `finalize`, and
   drop the rule on `rollback`. The gradual release then follows the
   platform's deployment flow (steps and buttons in the UI) instead of manual
   load balancer edits.

**Suggested path:** option 2 wired as in option 3, a blue-green where the new
build is served by cookie or header. It covers internal canaries and A/B tests
with the current single-bucket layout and the existing lifecycle. A real
percentage can come later from the application assigning the cookie at
random, which avoids option 1's mixed versions.

## Migration

None. GCP is new; AWS and Azure scopes are untouched.
