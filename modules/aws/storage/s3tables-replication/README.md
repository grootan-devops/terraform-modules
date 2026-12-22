# AWS S3 Tables Replication Module

Replicates Apache Iceberg tables from one S3 table bucket to up to five destination table buckets
in any account or Region. It writes an optional bucket-level replication configuration, any number
of table-level configurations, and the replication role that S3 Tables assumes (through
`security/iam/role`). It creates the replication failure alarm through
`observability/cloudwatch/alarm` when alarms are on. Source and destination buckets come from
`storage/s3tables`, and tables from `storage/s3tables-table`.

Validated against Terraform 1.16.0 and `hashicorp/aws` v6.75.0 (unit tests under `mock_provider`;
the sandbox test is written, not run).

### Architecture & Managed Resources

```text
source table bucket (storage/s3tables)          destination table buckets (1 to 5)
  key: kms_key_arn                                 any account or Region, own key each
        |                                                   ^
        |  aws_s3tables_table_bucket_replication.this       |
        |  aws_s3tables_table_replication.this[<key>]       |
        +---------- role <application>-<env>-<name>-replication (module.role)
                    trust: replication.s3tables.amazonaws.com
CloudWatch alarm replication_failed (module.alarms, source Region, off by default)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `module.role` (`security/iam/role`) | Owned child | Always created. Trusts `replication.s3tables.amazonaws.com`; one inline policy `s3tables-replication`. |
| `aws_s3tables_table_bucket_replication.this["this"]` | Owned | Only when `bucket_replication.create = true`. One rule, 1 to 5 destinations. |
| `aws_s3tables_table_replication.this[<key>]` | Owned | One per `table_replications` entry. Overrides the bucket rule for that table. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | Only when `alarms.create = true`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current` | Read | Source key check, source bucket Region and account check, partition DNS suffix for the `kms:ViaService` condition. |
| Source and destination buckets, tables, keys | Referenced | Created by `storage/s3tables`, `storage/s3tables-table` and `security/kms`. |
| Destination bucket policies and key policies | Referenced | Owned by whoever owns each destination; statements listed below. |

Replication configurations take no tags. Out of scope: replica promotion (disassociating a
replica), replication metrics configuration (provider v6.75.0 has no `metrics` argument), and
the destination side's policies.

### Security & Compliance Guardrails

- **Encryption.** The source key passed in `kms_key_arn` is checked at plan time with the five
  postconditions of standard 03 section 3.3 (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, caller's account) and must be in the source bucket's Region. Each destination
  names its own key, which must be in its bucket's Region (plan-time validation); S3 Tables
  encrypts replicas with the destination bucket's key. Destination keys in other accounts cannot be
  read, so they are not checked beyond their format. **Sandbox-pending:** the symmetric-only rule.
- **Least privilege role.** The inline policy grants, per the S3 Tables replication setup guide:
  - `ReadSourceTables`: `s3tables:GetTable`, `GetTableData`, `GetTableMaintenanceConfiguration`,
    `GetTableMetadataLocation` on `<source>/table/*`.
  - `ListSourceTables`: `s3tables:ListTables` on the source bucket.
  - `CreateReplicaTables`: `s3tables:CreateNamespace`, `CreateTable` on each destination bucket.
  - `WriteReplicaTables`: `s3tables:GetTableData`, `PutTableData`,
    `PutTableMaintenanceConfiguration`, `UpdateTableMetadataLocation` on `<destination>/table/*`.
  - `UseSourceKeys`: `kms:Decrypt`, `kms:GenerateDataKey` on the source key and
    `role.source_kms_key_arns`, with `kms:ViaService = s3.<source region>.<dns suffix>` and
    `kms:EncryptionContext:aws:s3:arn` like `<source>/table/*`.
  - `UseDestinationKey<key>`: `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey` on each
    destination key, with the same conditions for that destination.

  **Sandbox-pending:** the `kms:ViaService` value `s3.<region>` and the encryption-context ARN
  pattern follow the AWS replication guide and are not yet confirmed in a sandbox.
- **Trust.** The role trusts only `replication.s3tables.amazonaws.com`. AWS documents no
  `aws:SourceAccount` or `aws:SourceArn` condition for this principal, so the trust policy has none
  (sandbox-pending; add one when AWS documents it).
- **Permissions boundary.** `role.permissions_boundary_arn` is passed to the role.
- **Encryption in transit.** S3 Tables is HTTPS-only.
- **No guardrails.** The module adds no SCP, RCP or deny-based guardrail.
- **Secrets.** No input or output is secret.

#### Caller key policy and destination bucket policy statements

| # | Where | Principal | Actions | Conditions | When |
| --- | --- | --- | --- | --- | --- |
| R1 | Source key policy | `role_arn` | `kms:Decrypt`, `kms:GenerateDataKey` | None needed; the role policy carries the conditions | When the key policy does not delegate to IAM in the source account. |
| R2 | Each destination key policy | `role_arn` | `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey` | None needed | Always for a destination in another account; in the same account only when the key policy does not delegate to IAM. |
| R3 | Each destination key policy | Service `maintenance.s3tables.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `kms:EncryptionContext:aws:s3:arn` like `<destination ARN>/*` | Always (KP1 of `storage/s3tables`). |
| R4 | Destination table bucket policy | `role_arn` | `s3tables:CreateNamespace`, `s3tables:CreateTable` on the bucket; `s3tables:GetTableData`, `PutTableData`, `PutTableMaintenanceConfiguration`, `UpdateTableMetadataLocation` on `<bucket>/table/*` | None | Destination in another account. Add it with `storage/s3tables` `bucket_policy.statements`. |

The role ARN is deterministic (`arn:<partition>:iam::<account>:role/<application>-<environment>-<name>-replication`,
hash-truncated above 64 characters), so the destination side can name it before the role exists.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input. It runs in the source Region.

| Child module | Purpose |
| --- | --- |
| `security/iam/role` | The replication role and its inline policy. |
| `observability/cloudwatch/alarm` | The `replication_failed` alarm. |

## Usage Examples

### Minimal Working Example

```hcl
module "lake_replication" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-replication?ref=<version>"

  application             = "shop"
  environment             = "dev"
  name                    = "lake"
  kms_key_arn             = module.lake.kms_key_arn
  source_table_bucket_arn = module.lake.arn

  destinations = {
    dr = {
      table_bucket_arn = module.lake_dr.arn
      kms_key_arn      = module.lake_dr.kms_key_arn
    }
  }

  bucket_replication = {
    create       = true
    destinations = ["dr"]
  }
}
```

Seven inputs are required because replication needs a source, a key, a destination and a rule.

### Complete Production Example

```hcl
module "lake_replication" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-replication?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "lake"
  kms_key_arn             = module.lake.kms_key_arn
  source_table_bucket_arn = module.lake.arn

  destinations = {
    dr = {
      table_bucket_arn = module.lake_dr.arn
      kms_key_arn      = module.lake_dr.kms_key_arn
    }
    eu = {
      table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake-eu"
      kms_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/4444abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  # Every table goes to dr. The orders table goes to dr and eu instead.
  bucket_replication = {
    create       = true
    destinations = ["dr"]
  }

  table_replications = {
    orders = {
      table_arn    = module.orders.arn
      destinations = ["dr", "eu"]
    }
  }

  role = {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
    source_kms_key_arns      = [module.orders.kms_key_arn]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts_topic.arn
  }

  tags = {
    Team = "data"
  }
}
```

`module.lake_dr` runs with a provider for the destination Region. Runnable copies are in
`examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. Role and alarm names, `Application` tag. `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name part of the role (`<application>-<environment>-<name>-replication`) and the alarms. Same characters as `application`. | `string` | **Required** | Yes |
| `kms_key_arn` | Source bucket's key ARN (`storage/s3tables` `kms_key_arn`). Key ARN only; not nullable. | `string` | **Required** | Yes |
| `source_table_bucket_arn` | Source table bucket ARN, in the caller's account and Region. | `string` | **Required** | Yes |
| `destinations` | Map keyed by `^[A-Za-z][A-Za-z0-9]{0,63}$` of {`table_bucket_arn`, `kms_key_arn`}. At least one; distinct buckets; not the source; key in its bucket's Region; every destination used by a rule. | `map(object({...}))` | **Required** | Yes |
| `bucket_replication` | `create` (`false`) and `destinations` (`[]`, 1 to 5 keys of `destinations` when `create = true`). | `object({...})` | `{}` | No |
| `table_replications` | Map keyed by `^[a-z][a-z0-9_]{0,63}$` of {`table_arn` (a table in the source bucket, each once), `destinations` (1 to 5 keys)}. | `map(object({...}))` | `{}` | No |
| `role` | `permissions_boundary_arn` (`null`) and `source_kms_key_arns` (`[]`, keys of source tables with their own key). | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Only key: `replication_failed`. | `object({...})` | `{}` | No |
| `tags` | Caller tags for the role and alarms. At most 46; no `aws:` prefix; no case variant of a mandatory tag key. | `map(string)` | `{}` | No |

At least one of `bucket_replication.create` or `table_replications` must replicate something.

Plan-time checks:

| Rule | Fails on |
| --- | --- |
| ARN formats for buckets, tables, keys, boundary and topic | the matching input |
| Destination key in its bucket's Region; distinct destination buckets; no destination equal to the source | `destinations` |
| Every destination used by the bucket rule or a table rule | `destinations` |
| `create` and `destinations` consistent; 1 to 5 destinations; keys exist | `bucket_replication` |
| Table in the source bucket; each table once; 1 to 5 destinations; keys exist | `table_replications` |
| Something to replicate | `table_replications` |
| Source key enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account, provider's Region | `data.aws_kms_key.this` postconditions |
| Source bucket in the provider's Region and the caller's account | `data.aws_region.current` postcondition |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Source table bucket ARN. The replication configurations have no ID of their own. | No |
| `arn` | Source table bucket ARN. | No |
| `name` | Replication role name. | No |
| `role_arn` | Replication role ARN. Name it in destination bucket and key policies. | No |
| `kms_key_arn` | Source key ARN, read back from the key. Never null. | No |
| `destination_table_bucket_arns` | Map of destination key to bucket ARN. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. Empty when alarms are off. | No |

## Alarms

Alarms are off by default; `alarms.create = true` creates them. With alarms on and no
`sns_topic_arn`, a `check` block warns.

| Key | Metric | Query | Default threshold | Settings | What to do |
| --- | --- | --- | --- | --- | --- |
| `replication_failed` | `AWS/S3/Tables` `TableReplicationFailed` (source Region) | `SELECT MAX("TableReplicationFailed") FROM "AWS/S3/Tables" WHERE "SourceRegion" = '<region>' AND "TableBucketName" = '<source bucket>'` | `1` | Period 300, 1 evaluation period, `GreaterThanOrEqualToThreshold`, missing data `missing` | Call `GetTableReplicationStatus` on the source tables; check the role's KMS permissions, the destination key policy and the destination bucket policy. |

- **Replication metrics are opt-in.** S3 Tables publishes replication metrics only when `metrics`
  is enabled on each destination of the replication configuration, and provider v6.75.0 cannot set
  it. Until it is enabled out of band (`PutTableBucketReplication` or `PutTableReplication` with
  `metrics.status = Enabled`), the alarm stays `INSUFFICIENT_DATA`, and an apply by this module may
  turn the metrics off again. **Sandbox-pending:** whether an apply resets the setting.
- **Not alarmed:** `TableReplicationLatency` and `TableUpdatesPendingReplication` are published in
  the destination Region, and this module runs with the source Region's provider. Alarm on them in
  the destination stack.

## Backup, Recovery and High Availability

- **Backup exemption.** AWS Backup does not list S3 Tables; no vault or plan is created (standard
  03 section 3.2).
- **This module is the HA control.** Replicas in another Region or account are read-only and track
  the source. For recovery, disassociate the replica from replication to make it writable, then
  point readers and writers at it.
- **Deletes.** Deleting a source table does not delete its replicas.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| Destinations per rule | 5 | [Replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-replication-tables.html) |
| Rules per configuration | 1 | Provider schema |
| Role name | 64 characters (the role module truncates with a hash) | IAM quotas |

## Lifecycle and Known Caveats

- **Authoritative configurations.** Each configuration replaces the bucket's or table's replication
  settings, including destinations added outside Terraform.
- **Recreation.** Changing `source_table_bucket_arn` replaces the configurations. Changing
  `application`, `environment` or `name` replaces the role; destination policies that name the old
  role ARN must be updated.
- **Existing data.** Replication starts with the table's current state; very large tables take
  time to appear in the destination.
- **Destination keys.** A replica is encrypted with the destination bucket's key at creation;
  changing a destination's key affects new replicas only.
- **IAM eventual consistency.** The first apply can fail while the new role propagates; run the
  apply again.
- **Region.** The configurations and the role are created with the caller's provider, which must be
  in the source Region.

## References

- Provider docs (v6.75.0): `s3tables_table_bucket_replication`, `s3tables_table_replication`,
  `kms_key`, `partition`, `region`, `caller_identity`.
- [Replicating tables](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-replication-tables.html),
  [setting up replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-replication-setting-up.html)
- [Replication metrics](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-metrics-dimensions.html)
- [KMS permissions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-permissions.html)
