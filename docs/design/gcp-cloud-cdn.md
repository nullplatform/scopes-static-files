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
`GCP_ASSETS_BUCKET`), the cache keys below and the Cloud Armor policy link the
security layer exposes (see `security`). Every resource is named
`sf-<application>-<scope>-<scope id>`, truncated to 63 characters but always
ending with the scope id.

| Resource | Notes |
|---|---|
| `google_compute_global_address` | The scope's IP. Output as `distribution_target_domain`. |
| `google_compute_backend_bucket` | Points to the assets bucket, `enable_cdn = true`, `cache_mode = FORCE_CACHE_ALL` (required by Private Bucket Access). Do not set `max_ttl`: that mode ignores it and the API stores 0, a permanent plan diff. `edge_security_policy` from `local.security_cloud_armor_policy` (null with `security/none`). One per scope (see quotas). |
| `google_compute_url_map` | A host rule `*` to one path matcher: every host goes through the rewrite, because a rule for the scope's domain only would leave requests to the bare IP on `default_service`, which serves the whole shared bucket. In it, route rules split files from client-side routes, as Front Door does: `full_path_match = "/"` rewritten to `/<asset prefix>/index.html`; `path_template_match = "/_b/{build=*}/{path=**}"` rewritten to `/<builds folder>/{build}/{path}` (the deployed build's parent, so any build of the app is addressable, see below); one rule per file extension (`distribution_file_extensions`, 22 by default) with `path_template_match = "/{path=**}.<ext>"` rewritten to `/<asset prefix>/{path}.<ext>`, so a missing file is a 404; and a last rule `path_template_match = "/**"` rewritten to `/<asset prefix>/index.html`. No custom error response (see below). |
| `google_certificate_manager_dns_authorization` + `google_dns_record_set` (CNAME) | Validates the domain before traffic arrives. The CNAME goes in the scope's zone, like the Front Door `_dnsauth` TXT. |
| `google_certificate_manager_certificate` | Google-managed, for `<app>-<scope>.<domain>`. |
| `google_certificate_manager_certificate_map` + `_entry` | One map per scope with one entry, attached to the proxy. |
| `google_compute_target_https_proxy` | `certificate_map` set, `quic_override = NONE`. |
| `google_compute_global_forwarding_rule` | `:443`, `load_balancing_scheme = EXTERNAL_MANAGED`. |
| `terraform_data` (invalidation) | Triggered when the rewrite prefix or the deployment id changes. A `local-exec` runs `utils/gcp_api POST …/urlMaps/<name>/invalidateCache` with path `/*`; the setup passes the helper's absolute path because OpenTofu runs from the composed directory. |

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
5 s) and `gcp_client_ttl` (browser, default 5 s, at most the edge TTL).
Per-path behaviors (as CloudFront `behaviors`) are out of v1.

**Deployments and the cache.** Cloud CDN keys its cache on the request URL,
not on the rewritten path, and a URL map change takes minutes to reach every
edge. Found on real deployments: the invalidation sent with the URL map change
finishes in under a second, so edges still on the old map cache the previous
`index.html` again. With a long edge TTL that page stayed for an hour and, once
the new map arrived, asked for a CSS file the new build does not have; the SPA
fallback answered it with `index.html` and the page lost its styles. The
change is not atomic even within one edge: during the transition (3 to 5
minutes in tests) requests alternate between the old and the new build, so a
new `index.html` can ask for its files through the old map. The measures:

- **Short edge TTL** (5 s by default). Whatever an edge caches from the old
  map expires seconds later. Measured with 60 s: up to a minute of broken page
  in a row inside the transition; with 5 s: isolated requests, each fixed by
  the next one. The cost is fewer cache hits: every edge goes back to the
  bucket every few seconds per file, which means more cache fill and GCS
  reads; measure it before using it on a high-traffic site, and raise it
  there if needed.
- **Home page route.** A route rule matches `/` exactly (`full_path_match`)
  and rewrites it to the build's `index.html`. Through the 404 and the SPA
  fallback, `/` once answered an empty 200 while a deployment propagated.
- **Client-side routes without a 404.** Paths with a known file extension
  are served from the build without any fallback, so a missing `.js` or
  `.css` is a 404 (negative caching is off) instead of an `index.html` cached
  as JavaScript or CSS. Every other path reads the build's `index.html`
  directly. A 404 plus a custom error response that serves `index.html` does
  not work with Cloud CDN: measured on a React app, it answers the full page
  only the first time for each URL and an empty 200 (the right headers, no
  body) from then on, which the CDN caches. That was also the empty 200
  first seen during deployments. The URL map rejects regular expressions and,
  on an `EXTERNAL_MANAGED` load balancer, a variable extension
  (`/{path=**}.{extension=*}`); a fixed one (`/{path=**}.js`) works, so there
  is one rule per extension. 22 extensions use about 2,000 units of the URL
  map's complexity quota.
- **Invalidation on every deployment.** The trigger holds the build prefix and
  the deployment id, so deploying the same build again also clears a cache an
  earlier deployment left stale.

Considered and left out for now: serving fingerprinted assets from a folder
shared by every build (an old `index.html` keeps finding its files) plus a
second invalidation once the map has propagated. It keeps a long TTL but needs
a known assets folder per framework, a CI step and a cleanup aware of every
deployed build.

Private Bucket Access is a grant on the shared bucket, so it lives in
`specs/requirements/gcp`, not in the scope: a per-scope grant would revoke
every scope's access when one scope is deleted.

**Build-addressed files (optional, closes the transition window).** A URL map
change takes minutes to propagate and is not atomic, so during a deployment a
new `index.html` can ask for `main.<new hash>.js` on an edge still on the old
map, which reads the old build's folder: a 404 and a broken load until the
user reloads. The short TTL only bounds what gets cached. A SPA built with its
public path set to `/_b/<build>/` (Vite `base`, Webpack `publicPath`) asks for
`/_b/<build>/main.<hash>.js`, and the rule above reads that build's folder on
every edge whatever build the map deploys, so both the old and the new
`index.html` load. The folder name is the build's (the CI uploads to
`frontends/<app>/<build>/`), so the app needs the build id at build time. It is
a convention, not a field: a SPA built with `/` keeps working as before, with
the short transition window. Every build of the app stays addressable by id,
not only the deployed one.

### `security`

Same model as AWS (`security/waf`) and Azure (`security/azure_waf`): the scope
attaches an existing policy, it never creates or edits one.
`security.gcp_security = "none"` (default) composes `security/none`, which
exposes `security_cloud_armor_policy = null` and leaves the plan unchanged.
`"cloud_armor"` composes `security/cloud_armor`: its setup reads
`security.gcp_cloud_armor_policy` (a name, not a path), checks with
`utils/gcp_api` that the policy exists in the scope's project and is of type
`CLOUD_ARMOR_EDGE`, and the module exposes
`projects/<provider project>/global/securityPolicies/<name>` for
`distribution/cloud_cdn` to attach.

- **Edge policies only.** A backend bucket takes no backend security policy, so
  no preconfigured WAF rules, rate limiting or bot management. Edge policies
  match on source IPs and on request attributes such as `origin.region_code`,
  which is what a static site needs (an office or country allow list).
- **Before the cache.** The policy runs at the edge before Cloud CDN, so a
  blocked client gets a 403 also for cached paths, and a rule change needs no
  invalidation. Rule changes took 1–1.5 minutes to apply in our tests.
- **The platform team owns the policy.** It is created and edited in the
  customer's infrastructure, and one policy can serve every scope; the agent
  can only read and attach it (`compute.securityPolicies.get` and `use`,
  `compute.backendBuckets.setSecurityPolicy`). Different policies per
  environment come from the scope configuration's dimensions. The project
  quota is 10 policies by default.
- **Rules language limits.** Regular expressions take no capture groups (use
  `(?:…)`), and a rule is limited to 2048 characters. The API checks
  expressions only on apply, not on plan.
- **Cost.** Standard tier: about USD 5 a month per policy, USD 1 per rule and
  USD 0.75 per million requests evaluated. Enterprise only applies if the
  project is enrolled in it.

## Scope configuration

`specs/scope-configuration.json.tpl` gets a `gcp` branch next to `aws` and
`azure`:

```json
{
  "cloud_provider": "gcp",
  "provider":     { "gcp_project": "…", "gcp_region": "us-east1", "gcp_state_bucket": "…" },
  "network":      { "gcp_network": "cloud_dns", "gcp_dns_zone_name": "…" },
  "distribution": { "gcp_distribution": "cloud_cdn", "gcp_assets_bucket": "…", "gcp_default_ttl": 5 },
  "security":     { "gcp_security": "cloud_armor", "gcp_cloud_armor_policy": "…" }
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
  weeks after deletion. It includes reading and attaching an existing Cloud
  Armor edge policy, never creating or editing one. All its permissions exist; the
  `compute.urlMaps.*`, `setLabels` and `compute.securityPolicies.use` ones are
  at the `TESTING` level for custom roles.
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

- `deployment/instance/list_instances` on `gcp` reports the scope's load
  balancer as its single instance. It finds the forwarding rule by the
  `scope_id` label (so it never repeats the name truncation; every resource of
  the chain shares that name), reads the certificate and the URL map, and
  reports `Running` once the certificate is `ACTIVE`, `Pending` before that,
  no instances when there is no forwarding rule, and `Unknown` with the error
  when the API fails, without failing the workflow. Details: domain, IP,
  certificate state and the build being served. Needs
  `compute.globalForwardingRules.list` in the requirements role. The
  instances request only carries `arguments.scope_id` (no slugs, no scope
  configuration), so the project comes from the GKE metadata server when the
  context has none: the load balancer lives in the cluster's project. Logs and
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
| 1 | Rewrite and SPA fallback on a backend bucket | **Works**, with the rewrite on a `prefix_match = "/"` route rule (see the URL map row). `/` and unknown paths serve the build's `index.html` with 200, existing files are served as is, and a missing file (`/assets/missing.js`) also gets `index.html` with 200. Replaced later by per-extension rules: the 404 fallback answers an empty 200 from the second request on. |
| 2 | Private assets bucket | **Works with Private Bucket Access**: `objectViewer` for the `https-lb` service agent plus `FORCE_CACHE_ALL`. Without it, GCS answers 403 `AccessDenied` through the load balancer. Granting `cloud-cdn-fill` does not help. The grant took about 30 s to apply. |
| 3 | `gs://` asset URLs | **Accepted** by the nullplatform API on `bundle` assets. |
| 4 | Certificate timing | Certificate Manager with DNS authorization: **active about 4 to 5 minutes** after the apply. Creating it on `scope-apply` leaves it ready before the first deployment. |
| — | Deployment (prefix change + invalidation) | The apply and the invalidation request took 43 s. **The new build was served everywhere after about 3 min 20 s**, while some requests still got the old build. A deployment is not instant. |

## Testing

- BATS for every setup: missing fields, zone lookup, asset URL parsing
  (`gs://`, `https://storage.googleapis.com/…`, wrong bucket), scope phase
  without an asset; `security/cloud_armor`: missing, unreadable, non-edge or
  path-shaped policy.
- `tofu test` with `mock_provider "google"` for each module: rewrite prefix,
  SPA rule, invalidation trigger only on prefix change, labels, edge policy
  attached only with `security/cloud_armor`.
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
