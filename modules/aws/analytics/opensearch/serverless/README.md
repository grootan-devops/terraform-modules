# AWS OpenSearch Serverless Collection Module

Creates one Amazon OpenSearch Serverless (AOSS) NextGen collection encrypted with the caller's
customer managed KMS key, the NextGen collection group it runs in (owned, or an existing one), the
network security policy that controls where it can be reached from (private by default), the data
access policy that grants reader, writer and admin roles their permissions, and optional CloudWatch
alarms. It outputs the identity-side policy JSON every principal also needs.

![Architecture](docs/architecture.svg)

### Architecture & Managed Resources

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_opensearchserverless_collection.this` | Owned, always | Named `<application>-<environment>-<name>`. `type` from `collection.type`. `standby_replicas = ENABLED`. `encryption_config` carries the caller key (no encryption security policy). |
| `aws_opensearchserverless_collection_group.this` | Owned when `collection_group.create = true` (default) | `generation = NEXTGEN`, `standby_replicas = ENABLED`, all four capacity limits always sent. Same name as the collection. |
| `data.aws_opensearchserverless_collection_group.existing` | Referenced when `collection_group.create = false` | Must be NEXTGEN with standby replicas ENABLED (postcondition). |
| `aws_opensearchserverless_security_policy.network` | Owned, always | `type = network`, named `<rendered>-net`. |
| `aws_opensearchserverless_access_policy.data` | Owned when any of `reader_arns`, `writer_arns`, `admin_arns` is non-empty | `type = data`, named `<rendered>-data`. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned, alarms only when `alarms.create = true` | Seven keys, see Alarms. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Referenced | Inline key check (standard 03 section 3.3). |
| `data.aws_partition.current`, `data.aws_region.current` | Referenced | Build the Dashboards ARN in `data_plane_policy_json`. |

Not created by this module: the KMS key, its alias, grants or key policy; IAM roles; the VPC, subnets,
security groups or any VPC endpoint; encryption security policies; lifecycle policies; security
configs (SAML, IAM Identity Center); indexes, index templates and index settings; Classic collections;
log groups (AOSS has no data-plane log destination; CloudTrail records control-plane calls).

Resources and data sources not used, and why:

| Resource | Reason |
| --- | --- |
| `aws_opensearchserverless_vpc_endpoint` | Classic-only AWS-managed endpoint. NextGen uses a standard PrivateLink interface endpoint (`com.amazonaws.<region>.aoss-data`), created outside this module, for example by `network/vpc` `endpoints.interface.services["aoss-data"]`. |
| `aws_opensearchserverless_lifecycle_policy` | Classic-only; AWS rejects it on NextGen collections. NextGen time-series retention is the index setting `index.data.retention`, which has no Terraform resource. |
| `aws_opensearchserverless_security_config` | Account-level SAML, IAM Identity Center and IAM federation configuration; out of scope. |
| `aws_opensearchserverless_security_policy` with `type = encryption` | Not needed: `encryption_config` on the collection takes precedence and avoids name collisions and the 150-policy quota. |

Baseline features (standard 03):

| Feature | How this module handles it |
| --- | --- |
| Alarms (3.1) | `alarms` object, off by default. Keys below. |
| Backup (3.2) | **Exempt.** AWS Backup does not list OpenSearch Serverless ([feature availability](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html)). AOSS takes automatic hourly snapshots with no configuration; they restore only into the original collection, so a deleted collection is unrecoverable. No retention input exists. Restore: an admin role calls the snapshot restore API (`aoss:DescribeSnapshot`, `aoss:RestoreSnapshot`) against the same collection ([snapshots](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-snapshots.html)). |
| KMS (3.3) | `kms_key_arn` required, key ARN form only. Inline key check in `data.tf`. No key, alias, grant or key policy is created. |
| IAM (3.4) | No role is created, so there is no `permissions_boundary_arn`. The data access policy and `data_plane_policy_json` are module-written with explicit actions; `aoss:*` is never written. |
| HA (3.5) | No `ha` object. NextGen requires `standby_replicas = ENABLED`, so the module fixes it on the group and the collection. Redundancy across AZs is the service default ([overview](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-overview.html)). |
| Logging (3.7) | No log group; see above. |
| Tags (12) | Mandatory tags plus `tags` on the collection and the group. The policies have no `tags` argument. Alarms get the same tags through the alarm module. |

### Security & Compliance Guardrails

- **Encryption at rest:** always the caller's customer managed key through
  `encryption_config.kms_key_arn`. `aws_owned_key` is never set. A postcondition on the collection
  fails if AWS reports any other key (for example an AWS owned key). The key cannot change after
  creation: a different `kms_key_arn` replaces the collection and deletes its data.
- **Inline key check** (`data.tf`, standard 03 section 3.3): the key must be enabled, customer
  managed, `key_spec` in `[SYMMETRIC_DEFAULT]`, `key_usage = ENCRYPT_DECRYPT`, and in the caller's
  account.
- **Encryption in transit:** AOSS enforces TLS 1.2 or later on every endpoint; there is no setting
  ([security](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-security.html)).
  AOSS policies are not IAM policies, so there is no `aws:SecureTransport` deny statement.
- **Network:** private by default. `network.allow_public = true` is an explicit opt-in.
  Dashboards are off by default (`network.dashboards`). Source services are limited to
  `bedrock.amazonaws.com`, which can reach the collection endpoint but never Dashboards.
- **Public overrides private across the account.** AWS evaluates every network policy that matches
  a collection, and a public rule wins. An existing account policy such as `collection/*` public,
  outside this module, makes this collection public. Terraform cannot list policies to detect it.
  Review account network policies before relying on private access
  ([network access](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-network.html)).
- **Least privilege data access:** reader, writer and admin tiers with explicit permissions (below),
  one statement per non-empty tier, sorted principals, same-account roles only. Model (ML)
  permissions are not granted. Index scope is `index/<collection>/*`.
- **Identity side:** without `aoss:APIAccessAll` (and `aoss:DashboardsAccessAll` for Dashboards) in
  the principal's IAM policy the principal gets 403 even with a data access grant. The module outputs
  that policy as `data_plane_policy_json` and attaches nothing.
- **No guardrails:** no SCP, RCP or deny statements are created (standard 03 section 3.4).
- **Secrets:** none in inputs, policies or state.
- AWS security best practices for the service:
  <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-security.html>

Data access permission sets (source: [data access control](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-data-access.html), [snapshots](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-snapshots.html)):

| Tier | Collection rule (`collection/<name>`) | Index rule (`index/<name>/*`) |
| --- | --- | --- |
| `reader_arns` | `aoss:DescribeCollectionItems` | `aoss:DescribeIndex`, `aoss:ReadDocument` |
| `writer_arns` | reader plus `aoss:CreateCollectionItems`, `aoss:UpdateCollectionItems` | reader plus `aoss:CreateIndex`, `aoss:UpdateIndex`, `aoss:WriteDocument` |
| `admin_arns` | writer plus `aoss:DeleteCollectionItems`, `aoss:DescribeSnapshot`, `aoss:RestoreSnapshot` | writer plus `aoss:DeleteIndex` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.9.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

Validated against `hashicorp/aws` 6.75.0 (provider docs, Go source and `terraform providers schema -json`).
`fmt`, `validate` and the unit tests ran on Terraform 1.17.3; the spec names Terraform 1.16.0 as the
test version. **Owner to confirm** which version the tests must run on. The floor is 1.9.0 because
validations compare inputs with each other. No `ephemeral` or `_wo` arguments. No `region` variable
and no provider block; the calling stack owns the Region.

Schema note: in 6.75.0 `encryption_config`, `vector_options` and `capacity_limits` are list-of-object
attributes, not blocks. The module uses attribute syntax (`encryption_config = [{ ... }]`), which
requires `aws_owned_key = null` to be written out.

## Usage Examples

### Minimal Working Example

A private `SEARCH` collection reachable through one `aoss-data` VPC endpoint, readable by one role.
The six required inputs plus one principal map: a collection with no principal is reachable by no one.

```hcl
module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "search"
  environment = "dev"
  name        = "docs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"

  collection = {
    type = "SEARCH"
  }

  network = {
    vpc_endpoint_ids = ["vpce-0123456789abcdef0"]
  }

  reader_arns = {
    app = "arn:aws:iam::111122223333:role/search-dev-app"
  }
}
```

Attach `module.search.data_plane_policy_json` to the reader role.

### Complete Production Example

Key from `security/kms`, `aoss-data` endpoint from `network/vpc`, a writer role from
`security/iam/role` that takes `data_plane_policy_json`, an owned group with explicit capacity,
private Dashboards, and alarms. Full file: `examples/complete/main.tf`.

```hcl
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "search"
  environment = "prod"
  name        = "catalog"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "search"
  environment = "prod"
  name        = "network"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.20.0.0/16"

  subnets = {
    private = { cidrs = ["10.20.0.0/20", "10.20.16.0/20", "10.20.32.0/20"] }
  }

  endpoints = {
    interface = { services = { "aoss-data" = {} } }
  }
}

module "ingest_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "search"
  environment      = "prod"
  name             = "catalog-ingest"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    aoss-data-plane = module.search.data_plane_policy_json
  }
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "search"
  environment = "prod"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  collection = {
    type        = "SEARCH"
    description = "Product catalog search"
  }

  collection_group = {
    description = "Product catalog search capacity"
    capacity = {
      min_indexing_ocu = 2
      max_indexing_ocu = 32
      min_search_ocu   = 2
      max_search_ocu   = 64
    }
  }

  network = {
    dashboards       = true
    vpc_endpoint_ids = [module.vpc.vpc_endpoint_ids["interface:aoss-data"]]
  }

  writer_arns = { ingest = module.ingest_role.arn }
  admin_arns  = { operators = var.admin_role_arn }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    disabled      = ["ingestion_latency"]
    thresholds    = { search_latency = 500 }
  }
}
```

The role is created in the same apply as the data access policy that names it. If the first apply
fails because the principal does not resolve yet, apply again (IAM eventual consistency, standard 05).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name. First part of the rendered name and the `Application` tag. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Collection name within the application. Rendered `<application>-<environment>-<name>` must be 3 to 27 characters matching `^[a-z][a-z0-9-]+$`. ForceNew. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (key ARN only; key IDs and aliases are rejected). ForceNew. | `string` | **Required** | Yes |
| `collection` | `type` (`SEARCH`, `TIMESERIES`, `VECTORSEARCH`; ForceNew), `description` (at most 1000), `vector_acceleration` (`ENABLED`, `DISABLED`, `ALLOWED`; `VECTORSEARCH` only). | `object({...})` | **Required** | Yes |
| `network` | `allow_public` (`false`), `dashboards` (`false`), `vpc_endpoint_ids` (`[]`), `source_services` (`[]`). | `object({...})` | **Required** | Yes |
| `tags` | Caller tags for the collection and the group; mandatory tags win. At most 46; keys must not start with `aws:` (any casing). | `map(string)` | `{}` | No |
| `collection_group` | `create` (`true`), `existing_name` (`null`), `description` (`null`), `capacity` (`null` = min 0, max 96 for indexing and search). | `object({...})` | `{}` | No |
| `reader_arns` | Same-account IAM role ARNs with read access. Key is a stable label. | `map(string)` | `{}` | No |
| `writer_arns` | Same-account IAM role ARNs with read and write access. | `map(string)` | `{}` | No |
| `admin_arns` | Same-account IAM role ARNs with admin access (delete, snapshot restore). | `map(string)` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). | `object({...})` | `{}` | No |

Switches: `collection_group.create` (owned group, default on), `alarms.create` (default off), and the
data access policy, which exists when any principal map is non-empty. The collection and the network
policy are always created. No default depends on `environment`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Collection ID. | No |
| `arn` | Collection ARN (`arn:<partition>:aoss:<region>:<account>:collection/<id>`). | No |
| `name` | Collection name. | No |
| `kms_key_arn` | The caller's key, read back from `data.aws_kms_key.this`. Never null. | No |
| `endpoint` | Collection endpoint for OpenSearch API calls. | No |
| `dashboard_endpoint` | OpenSearch Dashboards endpoint (exists even when `network.dashboards = false`, but is then unreachable). | No |
| `collection_group_name` | Owned or referenced group name. | No |
| `network_policy_name` | Network policy name, `<rendered>-net`. | No |
| `access_policy_name` | Data access policy name, `<rendered>-data`; null when no principal is set. | No |
| `data_plane_policy_json` | Identity policy: `aoss:APIAccessAll` on the collection, plus `aoss:DashboardsAccessAll` on `arn:<partition>:aoss:<region>:<account>:dashboards/default` when `network.dashboards = true`. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `role_arn` (no role is created) and no `backup_plan_arn` (backup exempt).

## Alarms

Created through `observability/cloudwatch/alarm` when `alarms.create = true`. Namespace `AWS/AOSS`,
period 60 seconds, 5 of 5 datapoints, `GreaterThanOrEqualToThreshold`, `treat_missing_data =
notBreaching` (error and latency metrics have no datapoints when idle). Alarm names are
`<rendered>-<key>`. Thresholds are module choices, not AWS values. Renaming a key recreates the alarm.
A `check` warns when alarms are on without `sns_topic_arn`.
Source: [Monitoring with CloudWatch](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/monitoring-cloudwatch.html).

| Key | Metric | Statistic | Default threshold | Dimensions |
| --- | --- | --- | --- | --- |
| `server_errors` | `5xx` | Sum | >= 1 | `ClientId`, `CollectionId`, `CollectionName` |
| `search_request_errors` | `SearchRequestErrors` | Sum | >= 1 | collection |
| `ingestion_request_errors` | `IngestionRequestErrors` | Sum | >= 1 | collection |
| `search_latency` | `SearchRequestLatency` (ms) | Average | >= 1000 | collection |
| `ingestion_latency` | `IngestionRequestLatency` (ms) | Average | >= 1000 | collection |
| `search_ocu` | `SearchOCU` | Sum | >= 80% of the group's `max_search_ocu` | `ClientId`, `CollectionGroupId`, `CollectionGroupName` |
| `indexing_ocu` | `IndexingOCU` | Sum | >= 80% of the group's `max_indexing_ocu` | group |

The OCU maximum comes from `collection_group.capacity` for an owned group, or from the existing
group's `capacity_limits` (96 when AWS reports none). A maximum of 0 is valid capacity (X7) but
would give threshold 0, which every datapoint meets. So with `alarms.create = true` a 0
`max_search_ocu` or `max_indexing_ocu` fails at plan (X9) unless the matching key (`search_ocu`,
`indexing_ocu`) is in `alarms.disabled`. For an existing group the same check is a postcondition on
the data source. `ClientId` is set to the caller's account ID;
the AWS page does not state its value (open question O18, sandbox S7).

## Caller key policy

The module changes no key policy. Allowed `key_spec`: `SYMMETRIC_DEFAULT` only. Allowed `key_usage`:
`ENCRYPT_DECRYPT`. Sources: [AOSS encryption](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-encryption.html)
("symmetric customer managed key"), the [key spec reference](https://docs.aws.amazon.com/kms/latest/developerguide/symm-asymm-choose-key-spec.html)
and standard 03 section 3.3. AWS does not state `key_usage` for AOSS; `ENCRYPT_DECRYPT` follows from
"symmetric" (O16). Multi-Region keys (`mrk-`) pass the ARN check; whether AOSS accepts them is
sandbox item S5.

No service-principal statement is documented: AOSS creates a KMS grant on behalf of the principal
that selects the key, so the key policy needs no `aoss.amazonaws.com` principal and the
`service_principals` input of `security/kms` is not used.

The principal that creates the collection (the Terraform apply role) needs these two statements, in
the key policy or in its own IAM policy:

```json
[
  {
    "Sid": "AossDescribeKey",
    "Effect": "Allow",
    "Action": "kms:DescribeKey",
    "Resource": "<key ARN>",
    "Condition": { "StringEquals": { "kms:ViaService": "aoss.<region>.amazonaws.com" } }
  },
  {
    "Sid": "AossCreateGrant",
    "Effect": "Allow",
    "Action": "kms:CreateGrant",
    "Resource": "<key ARN>",
    "Condition": {
      "StringEquals": { "kms:ViaService": "aoss.<region>.amazonaws.com" },
      "ForAllValues:StringEquals": { "kms:GrantOperations": ["Decrypt", "GenerateDataKey"] },
      "Bool": { "kms:GrantIsForAWSResource": "true" }
    }
  }
]
```

AOSS then creates a grant for `GenerateDataKey` and `Decrypt`. Notes:

- `security/kms` `grant_user_arns` writes `CreateGrant`, `ListGrants` and `RevokeGrant` with
  `GrantIsForAWSResource` but without the `ViaService` and `GrantOperations` conditions, and
  `key_user_arns` is broader than needed. Recommended: put both statements in the apply role's
  identity policy (the key policy's root `kms:*` statement delegates to IAM) (O17).
- The module has no roles of its own that need key actions. Data-plane principals need no KMS
  permissions: AOSS does not check user permissions on the customer managed key.
- Do not name roles created in the same apply in the key policy (IAM eventual consistency).
- Turn on automatic rotation on the key (the `security/kms` default).

## Deployer IAM

The Terraform apply role needs:

- Collection: `aoss:CreateCollection`, `aoss:UpdateCollection`, `aoss:DeleteCollection`,
  `aoss:BatchGetCollection`, `aoss:TagResource`, `aoss:UntagResource`, `aoss:ListTagsForResource`.
- Group: `aoss:CreateCollectionGroup`, `aoss:UpdateCollectionGroup`, `aoss:DeleteCollectionGroup`,
  `aoss:BatchGetCollectionGroup`, `aoss:AddCollectionToCollectionGroup`.
- Policies: `aoss:CreateSecurityPolicy`, `aoss:GetSecurityPolicy`, `aoss:UpdateSecurityPolicy`,
  `aoss:DeleteSecurityPolicy`, `aoss:ListSecurityPolicies`, `aoss:CreateAccessPolicy`,
  `aoss:GetAccessPolicy`, `aoss:UpdateAccessPolicy`, `aoss:DeleteAccessPolicy`,
  `aoss:ListAccessPolicies`.
- `iam:CreateServiceLinkedRole` for the first collection in the account (role
  `AWSServiceRoleForAmazonOpenSearchServerless`, service `observability.aoss.amazonaws.com`).
- The two KMS statements above. CloudWatch alarm actions when `alarms.create = true` (see the alarm
  module README).

Source: [Service Authorization Reference for AOSS](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazonopensearchserverless.html).

## Integrations

| Integration | Contract | Source |
| --- | --- | --- |
| IAM role clients | Put the role in `reader_arns`, `writer_arns` or `admin_arns` and attach `data_plane_policy_json` to it. | [Data access](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-data-access.html), [IAM](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/security-iam-serverless.html) |
| VPC clients | Interface endpoint for `com.amazonaws.<region>.aoss-data`, private DNS on, security group allowing TCP 443 from the clients. Pass its `vpce-` ID in `network.vpc_endpoint_ids`. Endpoints from other accounts are valid. `network/vpc` accepts `aoss-data` as an `endpoints.interface.services` key. | [PrivateLink](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-vpc.html) |
| Amazon Bedrock | `network.source_services = ["bedrock.amazonaws.com"]` (collection endpoint only); the knowledge base role goes in `writer_arns`. | [Network access](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-network.html) |
| Firehose destination | The delivery role goes in `writer_arns`. | Not read (plan row 2.19) |
| CloudWatch alarm actions | SNS topic with a policy for `cloudwatch.amazonaws.com`, owned by `integration/sns`. | alarm module README |

## Plan-time validation

| # | Check | Where |
| --- | --- | --- |
| V1 | `environment` in dev, staging, prod | `var.environment` |
| V2 | `tags` at most 46; no key starting with `aws:` in any casing (also checked by the alarm child) | `var.tags` |
| V3 | `kms_key_arn` is a key ARN | `var.kms_key_arn` |
| V4 | `collection.type` in the three values; `description` at most 1000 | `var.collection` |
| V5 | Rendered name 3 to 27 characters, `^[a-z][a-z0-9-]+$` | `var.name` |
| X1 | `allow_public = true` forbids `vpc_endpoint_ids` and `source_services` | `var.network` |
| X2 | Private needs `vpc_endpoint_ids` or `source_services` | `var.network` |
| X3 | Private Dashboards need `vpc_endpoint_ids` | `var.network` |
| X4 | `source_services` only `bedrock.amazonaws.com`; VPCE IDs match `^vpce-[0-9a-f]{8,17}$` | `var.network` |
| X5 | `vector_acceleration` only with `VECTORSEARCH` | `var.collection` |
| X6 | `create = true` forbids `existing_name`; `create = false` needs it and forbids `description` and `capacity` | `var.collection_group` |
| X7 | Capacity values 0, 2, 4, 8, 16 or a multiple of 16 up to 1696; min <= max | `var.collection_group` |
| X8 | `network.dashboards` needs at least one principal | `var.network` |
| X9 | `alarms.disabled` and `alarms.thresholds` keys exist; thresholds >= 0; with `alarms.create`, a 0 group maximum needs its OCU key in `disabled` | `var.alarms`; existing group: `data.aws_opensearchserverless_collection_group.existing` |
| X10 | Principal maps hold IAM role ARNs; path and name in IAM's character set `[\w+=,.@/-]+` (ASCII only, so L3's character count equals bytes) | `var.reader_arns`, `var.writer_arns`, `var.admin_arns` |
| L1 | Key enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account | `data.aws_kms_key.this` |
| L2 | Every principal is in the caller's account | `aws_opensearchserverless_access_policy.data` |
| L3 | Network and data policy JSON at most 10,240 characters (quota) | both policy resources |
| L4 | Existing group is NEXTGEN with standby replicas ENABLED | `data.aws_opensearchserverless_collection_group.existing` |
| L5 | The collection reports the caller key | `aws_opensearchserverless_collection.this` |

Values unknown at plan (a key or VPC endpoint from another module) skip the pattern checks and are
checked at apply.

## Ownership, lifecycle and known caveats

- **Replacement (R1):** `name`, `collection.type`, the group name, `standby_replicas` and
  `kms_key_arn` force a new collection, which deletes its data. A group `name` change replaces the
  group; policy `name` changes replace the policies. The plan shows each replacement.
- **No deletion protection (R4):** the AOSS API has `deletionProtection`, the provider 6.75.0 does
  not (issue #48570). A destroy or replace deletes the data; snapshots restore only into the
  original collection. The input will be added when the provider supports it (O4).
- **Do not import (R2):** the provider never reads `encryption_config` back, so an imported collection
  plans a replacement on the next apply.
- **Policy propagation (R7):** data access policy changes take about a minute to apply (more than
  five minutes: contact AWS Support). A role created in the same apply may not resolve; apply again.
- **Cost (R8):** a NextGen group bills its minimum OCUs even when empty. Defaults are AWS's (min 0,
  scales to zero; max 96). Set `collection_group.capacity` caps per stack.
- **Shared groups (O5):** a group holds one collection type. The module cannot read the type of an
  existing group's collections, so check it before setting `create = false`.
- **Create time (R12):** collection create and delete can take up to 20 minutes (provider timeouts,
  not exposed).
- **Region (O21):** NextGen Region availability was not found in the pages read; check the
  [endpoints page](https://docs.aws.amazon.com/general/latest/gr/opensearch-service.html) before use.
- **Failure modes:** throttling at the OCU cap shows on `search_ocu` and `indexing_ocu` and as
  rising latency; raise the group maximum. 403 errors with a valid grant mean the role lacks
  `data_plane_policy_json` or the network policy does not admit the source. 5xx errors that persist:
  check the AWS Health Dashboard.

## Quotas

Not checked at plan (standard 08 section 8.9). Source:
[OpenSearch Service quotas](https://docs.aws.amazon.com/general/latest/gr/opensearch-service.html),
Amazon OpenSearch Serverless table (the index rows are "Indexes per Amazon OpenSearch Serverless
collection" and "Index templates per Amazon OpenSearch Serverless collection", both not adjustable).

| Quota | Value |
| --- | --- |
| Encryption policies per account | 150 |
| Network policies per account | 500 |
| Data access policies per account | 500 |
| Policy document size | 10,240 bytes (checked at plan, L3) |
| Collection groups per account | 300 |
| Collections per NextGen group | 10,000 |
| Indexes per collection | 1,000 |
| Index templates per collection | 500 |
| Sum of group maxima plus account maximum | 1,700 OCUs |
| Tags per resource | 50 (module caps caller tags at 46) |

## Decisions on the spec's open questions

The spec's open questions were not answered by the owner; the recommended default applies to each.

| # | Question | Decision applied |
| --- | --- | --- |
| O1 | NextGen only, or Classic too | NextGen only. A `generation` input can be added later. |
| O2 | Direct `encryption_config` or an encryption security policy | Direct `encryption_config`, no encryption policy. Sandbox S1 checks for an `auto-<name>` policy. |
| O3 | Key change on update | Replace on change (provider and AWS docs). |
| O4 | `deletion_protection` missing from the provider | Not exposed. |
| O5 | Own a group or share one | Own one by default; `create = false` plus `existing_name` shares. |
| O6 | Capacity defaults | AWS defaults (min 0, max 96), always sent. |
| O7 | `collection.type` required or defaulted | Required, no default. |
| O8 | `vector_acceleration` on NextGen | Exposed as nullable, `VECTORSEARCH` only. Sandbox S6. |
| O9 | Principal scope | Same-account IAM roles only; no users, SAML or security config. |
| O10 | Role paths and not-yet-existing roles | Any role ARN is accepted. Sandbox S4. |
| O11 | VPC endpoint ownership | Referenced IDs, pattern check only. |
| O12 | Overlap with account-wide public policies | README warning only. |
| O13 | Dashboards exposure | Off by default. |
| O14 | `endpoint` versus `collection_endpoint` | `endpoint` (standard 04) plus `dashboard_endpoint`. |
| O15 | Names over 27 characters | Fail at plan (V5); no hash truncation. |
| O16 | Key Region, multi-Region keys, `key_usage` | Standard regex (accepts `mrk-`), `SYMMETRIC_DEFAULT` and `ENCRYPT_DECRYPT`. Sandbox S5. |
| O17 | `security/kms` cannot express the grant conditions | Apply-role IAM policy carries the two statements. |
| O18 | `ClientId` dimension value | Caller account ID. Sandbox S7. |
| O19 | Per-index scoping | Fixed `index/<name>/*`. |
| O20 | Tag character rules | 46-tag cap only. |
| O21 | NextGen Region availability | No Region precondition; endpoints page linked above. |
| O22 | Time-series retention | README only (`index.data.retention` index setting). |
| O23 | OCU alarm semantics | Sum over 60 seconds; sandbox S7 confirms. |

## Tests

- `tests/unit.tftest.hcl`: mock provider, plan only, no AWS calls. Positive runs and one
  `expect_failures` run per validation and postcondition above.
- `tests/compositions/search-key/`: plan-only composition of `security/kms`, `network/vpc` and
  `security/iam/role` with this module; unknown key, VPC endpoint and role values must plan.
- `tests/sandbox/integration.tftest.hcl`: real AWS, written and not run yet. Scenarios S1 to S8 from
  the spec; run with `terraform test -test-directory=tests/sandbox` and the `sandbox_*` variables.

## Sources

Provider `hashicorp/aws` tag `v6.75.0`: `website/docs/r/opensearchserverless_{collection,collection_group,security_policy,access_policy,vpc_endpoint,lifecycle_policy,security_config}.html.markdown`,
`website/docs/d/opensearchserverless_collection_group.html.markdown`, and the pinned provider schema.

AWS documentation (`docs.aws.amazon.com/opensearch-service/latest/developerguide/`):
[overview](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-overview.html),
[security](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-security.html),
[encryption](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-encryption.html),
[network access](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-network.html),
[data access](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-data-access.html),
[PrivateLink](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-vpc.html),
[collection groups](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-collection-groups.html),
[capacity limits](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/collection-groups-capacity-limits.html),
[scaling](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-scaling.html),
[snapshots](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-snapshots.html),
[vector search](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-vector-search.html),
[monitoring](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/monitoring-cloudwatch.html).
Quotas: [opensearch-service.html](https://docs.aws.amazon.com/general/latest/gr/opensearch-service.html).
Well-Architected: security pillar (private by default, customer managed keys, least privilege),
reliability pillar (standby replicas, documented recovery limits), cost pillar (OCU caps).
