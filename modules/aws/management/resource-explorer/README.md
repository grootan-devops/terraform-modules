# AWS Resource Explorer Module

Creates the AWS Resource Explorer index for one Region and the search views in it. The index is
`LOCAL` by default; one Region per account can hold the `AGGREGATOR` index, which receives a
replicated copy of every other Region's local index for cross-Region search. One module instance
per Region per account.

### Architecture & Managed Resources

![management/resource-explorer architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

| Resource | Owned or referenced | Switch | Notes |
| --- | --- | --- | --- |
| `aws_resourceexplorer2_index` | Owned | Always created | Primary resource. `index.type` `LOCAL` (default) or `AGGREGATOR`. |
| `aws_resourceexplorer2_view` | Owned | one per `views` key | The key is the view name. Created after the index. |
| Organization, OU or account root ARNs (`views.*.scope`) | Referenced | | From the organization stack or `security/org/ou` when those exist; otherwise passed by the caller. |
| Searches (`aws_resourceexplorer2_search` data source) | Not used | | Read-only queries are the caller's concern. |
| Other Regions' indexes | Not managed | | Each Region runs its own instance (no provider aliases, standard 06). |

The index is the module's primary resource and is always created, so it has no switch. There is no
top-level `create` switch. Views are created only when the caller names them.

Baseline features (standard 03):

| Feature | Decision |
| --- | --- |
| Alarms (03.1) | Not provided. No CloudWatch metric for these resources is described in the provider docs, and none was verified. Changes are visible in CloudTrail. There is no `alarms` input and no `alarm_arns` output. |
| Backup and recovery (03.2) | Exempt. The index is rebuilt by Resource Explorer from the account's resources and is not an AWS Backup resource type. Recovery is a re-apply. |
| KMS (03.3) | Not applicable. The index and views have no KMS argument in the provider docs at v6.75.0. The module has no `kms_key_arn` input and no `kms_key_arn` output. |
| HA (03.5) | Regional service with no AZ setting. Cross-Region search is the `AGGREGATOR` index in one Region. No `ha` input. |
| Logging (03.7) | No log group is created. API activity is recorded by CloudTrail in the caller's account. |

Defaults (the same in every environment):

| Input | Default |
| --- | --- |
| `index.type` | `LOCAL` |
| `views` | `{}` |
| `views.*.default_view` | `false` |
| `views.*.filters` | `null` (no filter) |
| `views.*.included_properties` | `[]` (no tags in results) |
| `views.*.scope` | `null` (this account) |

Names and tags (standard 12): the base name is `<application>-<environment>-<name>`, used in the
index `Name` tag. The AWS view name is its `views` key, validated against the AWS rule (1 to 64
letters, digits and hyphens) and never truncated. The index and every view get `Application`,
`Environment`, `Name` and `ManagedBy = "Terraform"`; views use `Name = <base>-<key>`. Caller `tags`
and `views.*.tags` merge first and cannot override the mandatory tags.

### Security & Compliance Guardrails

- **Encryption at rest (standard 03.3):** not applicable, see above. No key policy statements are
  needed.
- **Secrets (standard 06):** the module takes no secret and stores none in state.
- **IAM (standard 03.4):** the module creates no role and writes no policy. Access to views is
  controlled by the caller's IAM permissions (OQ-9). It applies no guardrail.
- **Aggregator exposure:** with `index.type = "AGGREGATOR"`, views in this Region can return
  resources from every Region in the account. Choose the aggregator Region on purpose; there is one
  per account. The module cannot see other Regions, so a second aggregator is rejected by AWS at
  apply, not at plan (OQ-3).
- **Tag values in results:** `included_properties = ["tags"]` returns resource tags in search
  results. Tags can hold sensitive values. The default is `[]`.
- **Scope:** a view scoped to an organization or OU returns resources from every member account it
  covers. Such a view needs the management or delegated administrator account (OQ-4). The default
  scope is this account.

AWS references (the aggregator page was read during discovery; the others on 2026-12-21):
- Aggregator index: https://docs.aws.amazon.com/resource-explorer/latest/userguide/manage-aggregator-region.html
- Working with views: https://docs.aws.amazon.com/resource-explorer/latest/userguide/views.html
  (views are per Region and read only that Region's index; account-wide results need a view in the
  aggregator Region). The old `manage-views-about.html` URL redirects to the welcome page.
- Setting a default view: https://docs.aws.amazon.com/resource-explorer/latest/userguide/configure-views-set-default.html
  (one default view per Region; it must be a view in that Region; searches without a view use it).
- Search query syntax: https://docs.aws.amazon.com/resource-explorer/latest/userguide/using-search-query-syntax.html
  (a query returns at most 1,000 resources; tags on IAM resources are not indexed).
- Security in Resource Explorer: https://docs.aws.amazon.com/resource-explorer/latest/userguide/security.html
  (shared responsibility overview; links to IAM, data protection, resilience and PrivateLink topics).
- Quotas: https://docs.aws.amazon.com/resource-explorer/latest/userguide/quotas.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| hashicorp/aws | `>= 6.75.0` (validated against 6.75.0) |

The module has no provider block and no provider aliases.

## Usage Examples

### Minimal Working Example

Three inputs: a `LOCAL` index in the provider's Region.

```hcl
module "resource_explorer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "search"
}
```

### Complete Production Example

The aggregator Region of the account, with a default view and a filtered view that returns tags.
The full file is `examples/complete/main.tf`.

```hcl
module "resource_explorer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "search"

  index = { type = "AGGREGATOR" }

  views = {
    all-resources = {
      default_view = true
    }
    ec2-with-tags = {
      filters             = "service:ec2"
      included_properties = ["tags"]
      tags                = { Purpose = "inventory" }
    }
  }

  tags = {
    CostCentre = "platform"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label. Renders the base name and the `Application` tag. Lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Short name of this stack. Lowercase letters, digits, hyphens; the rendered base name is at most 64 characters. | `string` | **Required** | Yes |
| `tags` | Caller tags merged into the index and every view. Mandatory tags win. At most 46 keys including the four mandatory tags. | `map(string)` | `{}` | No |
| `index` | Index settings (`type`). | `object({...})` | `{}` | No |
| `views` | Views keyed by view name (`default_view`, `filters`, `included_properties`, `scope`, `tags`). | `map(object({...}))` | `{}` | No |

Object fields:

| Field | Type | Default |
| --- | --- | --- |
| `index.type` | `string` | `"LOCAL"` |
| `views.<name>.default_view` | `bool` | `false` |
| `views.<name>.filters` | `string` | `null` |
| `views.<name>.included_properties` | `set(string)` | `[]` |
| `views.<name>.scope` | `string` | `null` |
| `views.<name>.tags` | `map(string)` | `{}` |

Plan-time validations (standard 08 section 8.9; each has an `expect_failures` test in `tests/unit.tftest.hcl`):

| Spec ID | Input | Rule |
| --- | --- | --- |
| | `application`, `name` | Lowercase letters, digits and hyphens; start and end with a letter or digit. Rendered base name at most 64 characters. |
| | `environment` | `dev`, `staging` or `prod`. |
| | `tags`, `views.*.tags` | At most 46 keys including the four mandatory tags. |
| V1 | `index.type` | `LOCAL` or `AGGREGATOR`. |
| V2 | `views` keys | `^[A-Za-z0-9-]{1,64}$`. Not truncated. |
| V3 | `views.*.filters` | Non-empty when set, at most 2048 characters (`SearchFilter.FilterString`). The search query grammar is not checked (OQ-5). |
| V4 | `views.*.included_properties` | Only `tags`. |
| V5 | `views.*.scope` | `^arn:aws[a-z-]*:iam::[0-9]{12}:root$`, `^arn:aws[a-z-]*:organizations::[0-9]{12}:ou/o-[a-z0-9]{10,32}/ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$` (the AWS OU ID form) or `^arn:aws[a-z-]*:organizations::[0-9]{12}:organization/o-[a-z0-9]{10,32}$`. |
| V6 | `views.*.default_view` | At most one view with `default_view = true`. |

Not checked at plan: V7 (one `AGGREGATOR` index per account; the module cannot see other Regions).

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ARN of the index. The provider's `id` attribute is deprecated, so the ARN is the identifier. | No |
| `arn` | ARN of the index. | No |
| `name` | Rendered base name `<application>-<environment>-<name>`. | No |
| `index_arn` | ARN of the index. | No |
| `index_type` | Index type, `LOCAL` or `AGGREGATOR`. | No |
| `view_arns` | Map of view name to view ARN; `{}` when no views are set. | No |

There is no `kms_key_arn`, `alarm_arns`, `role_arn`, `endpoint` or `backup_plan_arn` output.

## Ownership and Lifecycle

- Removing the module (or the index) stops search in this Region and removes its views.
- Changing `index.type` converts the Region between `LOCAL` and `AGGREGATOR` and changes its search
  scope. Whether the provider updates in place or replaces is a sandbox check (OQ-11); review the
  plan before apply. Index operations can take up to the provider's default timeouts (create and
  update 2 hours, delete 10 minutes); the module does not expose `timeouts`.
- Renaming a view key recreates the view. Recreation is accepted (standard 05) and recorded in
  `CHANGELOG.md` when a release causes it. There are no `moved` or `removed` blocks.

## Open Questions and Defaults Taken

| OQ | Default taken |
| --- | --- |
| OQ-1 | The aggregator is an explicit `index.type = "AGGREGATOR"` in the one Region the caller chooses; one per account. |
| OQ-2 | One instance per Region; no provider aliases. |
| OQ-3 | Aggregator uniqueness documented, not checked at plan. |
| OQ-4 | Organization and OU scope ARNs accepted; the management or delegated administrator context is the caller's. |
| OQ-5 | Filters checked for non-empty only. |
| OQ-6 | The three scope patterns in V5. |
| OQ-7 | At most one default view per instance (V6); the per-Region rule is documented. |
| OQ-8 | `id` is output as the index ARN (see deviations). |
| OQ-9 | No IAM policy written; caller permissions control views. |
| OQ-10 | No alarms. |
| OQ-11 | Type change behaviour documented; sandbox check. |
| OQ-12 | Cost of indexing every Region is unverified; the owner decides which Regions to index. |

Spec deviations:
- `id` is `aws_resourceexplorer2_index.this.arn`, not `.id`. The v6.75.0 schema marks the index `id`
  attribute deprecated.
- `index_type` reads the resource's `type` argument instead of echoing `var.index.type`; the values
  are the same.

## Quotas and Failure Modes

| Failure | What happens | Operator action |
| --- | --- | --- |
| Second `AGGREGATOR` in the account | Apply fails (AWS rejects it; not verified) | Keep `LOCAL` in every other Region. |
| A default view already exists in the Region outside this module | Apply fails (not verified) | Set `default_view = false` here or remove the other default view. |
| Organization scope from a member account | Apply fails (not verified) | Create the view in the management or delegated administrator account. |
| More than 10 views in a Region (this module's views plus any others) | Apply fails: 10 views per Region is the default and maximum, and cannot be increased ([quotas](https://docs.aws.amazon.com/resource-explorer/latest/userguide/quotas.html)). Not checked at plan, because views outside this module also count. | Delete unused views or use filters in fewer views. |
| API rate | `Search` is limited to 5 and other operations to 3 per second per Region (quotas page, fixed). Many views in one apply can be throttled (not verified). | Re-run the apply if it fails on throttling. |

## Sources

Provider `hashicorp/aws` v6.75.0: `r/resourceexplorer2_index` (`type` values, timeouts),
`r/resourceexplorer2_view` (name rule, `default_view`, `filters`, `included_property`, `scope`),
and the v6.75.0 provider schema. Spec: `docs/superpowers/specs/aws/management-resource-explorer.md`.
