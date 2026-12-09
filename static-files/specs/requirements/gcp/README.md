# specs/requirements/gcp

What the static-files scope needs on GCP before its first deployment, consumed
as an OpenTofu module by the customer's infrastructure layer (the GCP
counterpart of [`../aws`](../aws/README.md) and [`../azure`](../azure/README.md)).

Every static-files scope on GCP creates its own HTTPS load balancer with Cloud
CDN (see [`docs/design/gcp-cloud-cdn.md`](../../../../docs/design/gcp-cloud-cdn.md)),
so this module creates no shared serving infrastructure. It grants roles and
lets the load balancer read the private assets bucket.

The scope's worker runs as the **agent's Kubernetes service account**, so every
grant goes to that principal through Workload Identity Federation, with no
Google service account and no key:

```
principal://iam.googleapis.com/projects/<cluster project number>/locations/global/workloadIdentityPools/<cluster project>.svc.id.goog/subject/ns/<agent_namespace>/sa/<agent_service_account>
```

## What it creates

| Resource | Member | Role | Scope |
|---|---|---|---|
| Custom role `<name_prefix>_npStaticFilesCompute` | the agent | Global addresses, backend buckets, URL maps (including `invalidateCache`), target HTTPS proxies, global forwarding rules, reading and attaching an existing Cloud Armor edge policy (`securityPolicies.get` and `use`, not create or edit) | project |
| `roles/certificatemanager.editor` | the agent | DNS authorizations, certificates, certificate maps | project |
| `roles/dns.admin` | the agent | The scope's A record and the certificate's validation CNAME | the managed zone only |
| `roles/storage.objectAdmin` | the agent | The scopes' OpenTofu state | the state bucket, objects under `state_prefix` |
| `roles/storage.legacyBucketReader` | the agent | Creating a backend bucket checks the caller can see the bucket it points to (`storage.buckets.get`) | the assets bucket |
| `roles/storage.objectViewer` | `service-<project number>@https-lb.iam.gserviceaccount.com` | **Private Bucket Access**: the load balancer reads the builds | the assets bucket |
| Backend bucket `<name_prefix>-sf-lb-agent` | — | Placeholder: GCP creates the `https-lb` service agent with the project's first backend bucket. Serves nothing, has no CDN, costs nothing. Turn it off with `ensure_lb_service_agent = false` when the project already has a backend bucket | project |
| APIs `compute`, `certificatemanager`, `dns` | — | Only with `enable_apis = true` | project |

Private Bucket Access lives here and not in each scope: it is one grant on the
shared bucket, and a per-scope grant would revoke every scope's access when one
scope is deleted. It also requires `FORCE_CACHE_ALL`, which the scope sets.

**Shared projects.** Custom role ids are unique per project and a deleted one
stays reserved for weeks, so the role id comes from `name_prefix` (use the
cluster name). Nothing else here has a fixed, project-wide name.

**Permission maturity.** The `compute.urlMaps.*` permissions, the two
`setLabels` permissions and `compute.securityPolicies.use` are at the
`TESTING` level for custom roles: usable, but Google may change them. The rest
are `SUPPORTED`.

## Usage

```hcl
module "static_files_requirements" {
  source = "git::https://github.com/nullplatform/scopes-static-files.git//static-files/specs/requirements/gcp?ref=vX.Y.Z"

  project_id    = "my-project"
  name_prefix   = "my-cluster"
  state_bucket  = "my-tofu-state"
  assets_bucket = "my-frontend-builds" # private, public access prevention enforced
  dns_zone_name = "example-com"        # managed zone resource name, not the domain
}
```

Its `scope_configuration` output maps one to one to the scope configuration
fields of each environment:

```hcl
resource "nullplatform_provider_config" "static_files_configuration" {
  nrn  = var.nrn
  type = local.static_files.scope_configuration_specification_slug
  attributes = jsonencode(merge(module.static_files_requirements.scope_configuration, {
    provider = merge(module.static_files_requirements.scope_configuration.provider, {
      gcp_region = "us-east1"
    })
  }))
}
```

## Inputs

| Name | Description | Default |
|---|---|---|
| `project_id` | Project where the scopes create their load balancers and certificates | required |
| `name_prefix` | Prefix of the custom role id, unique per installation (typically the cluster name) | required |
| `state_bucket` | Bucket with the scopes' OpenTofu state (`provider.gcp_state_bucket`) | required |
| `assets_bucket` | Private bucket with the builds (`distribution.gcp_assets_bucket`) | required |
| `dns_zone_name` | Public managed zone resource name (`network.gcp_dns_zone_name`) | required |
| `dns_project_id` | Project of the managed zone | `project_id` |
| `workload_identity_project_id` | Project of the GKE cluster where the agent runs | `project_id` |
| `agent_namespace` | Namespace of the agent's Kubernetes service account | `nullplatform-tools` |
| `agent_service_account` | The agent's Kubernetes service account | `nullplatform-agent` |
| `state_prefix` | Object prefix the agent manages in the state bucket | `nullplatform/scopes/static-files/` |
| `grant_private_bucket_access` | Let the load balancer read the assets bucket | `true` |
| `ensure_lb_service_agent` | Create the placeholder backend bucket that makes GCP create the `https-lb` service agent | `true` |
| `enable_apis` | Enable the `compute`, `certificatemanager` and `dns` APIs | `false` |

## Outputs

| Name | Description |
|---|---|
| `agent_member` | Workload Identity principal that received the roles |
| `compute_role_id` | The custom role |
| `lb_service_agent` | The load balancer's service agent |
| `scope_configuration` | `cloud_provider`, `provider`, `network` and `distribution` values for the scope configuration |
