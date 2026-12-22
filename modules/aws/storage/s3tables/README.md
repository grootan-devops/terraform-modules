# AWS S3 Tables Table Bucket Module

Creates one Amazon S3 table bucket encrypted by default with the caller's customer managed KMS key
(SSE-KMS), its namespaces, and an optional authoritative table bucket policy for reader and writer
roles. It outputs identity policies for reader and writer roles and creates the PutRows commit alarm
through `observability/cloudwatch/alarm` when alarms are switched on. Tables are created with
`storage/s3tables-table`, and replication with `storage/s3tables-replication`.

Validated against Terraform 1.16.0 and `hashicorp/aws` v6.75.0 (unit tests under `mock_provider`;
the sandbox test is written, not run).

### Architecture & Managed Resources

```text
reader and writer roles (reader_policy_json / writer_policy_json attached by the caller)
        |  s3tables:GetTableData, GetTableMetadataLocation (+ PutTableData, UpdateTableMetadataLocation)
        v
+-------------------------------------------------------------+
| aws_s3tables_table_bucket.this  <application>-<env>-<name>  |
|   SSE-KMS with kms_key_arn (default for new tables)         |
|   unreferenced file removal (3 / 10 days)                   |
|   aws_s3tables_namespace.this[<namespace>]  (as given)      |
|   aws_s3tables_table_bucket_policy.this  (bucket_policy)    |
+-------------------------------------------------------------+
        |  tables: storage/s3tables-table      replication: storage/s3tables-replication
        v
CloudWatch alarm putrows_commit_blocked (module.alarms, off by default)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_s3tables_table_bucket.this` | Owned | Always created. Name `<application>-<environment>-<name>`. Encryption and maintenance are always set. |
| `aws_s3tables_namespace.this[<namespace>]` | Owned | One per `namespaces` entry, named exactly as given. Namespaces take no tags. |
| `aws_s3tables_table_bucket_policy.this["this"]` | Owned | Only when `bucket_policy.create = true`. Authoritative. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | Only when `alarms.create = true`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_region.current` | Read | The inline key check (standard 03 section 3.3) and the key Region check. |
| Tables | Referenced | Created by `storage/s3tables-table`. |
| Replication configurations and the replication role | Referenced | Created by `storage/s3tables-replication`. |
| KMS key and key policy | Referenced | Created by the caller with `security/kms`. This module creates no key, alias, grant or key policy. |
| Reader and writer roles | Referenced | The module attaches nothing to any role. |

Out of scope: tables, Glue Data Catalog and Lake Formation integration, S3 Metadata tables, server
access logging (`PutTableBucketLogging`), request metrics (`PutTableBucketMetricsConfiguration`) and
storage class settings. Provider v6.75.0 has no resource for the last three.

### Security & Compliance Guardrails

- **Encryption at rest.** The table bucket's default encryption is always SSE-KMS with
  `kms_key_arn`. There is no SSE-S3 (`AES256`) fallback, and S3 Tables does not accept AWS managed
  keys. The module checks the key at plan time with postconditions on `data.aws_kms_key.this`:
  enabled, customer managed, key spec `SYMMETRIC_DEFAULT`, key usage `ENCRYPT_DECRYPT`, and in the
  caller's account. A sixth postcondition requires the key to be in the bucket's Region
  (`data.aws_region.current`). **Sandbox-pending:** the symmetric-only rule and the same-Region rule follow the
  AWS KMS and S3 Tables documentation but are not yet confirmed against S3 Tables in a sandbox.
- **Key ARN only.** S3 Tables takes `kmsKeyArn`, so `kms_key_arn` accepts a key ARN only; key IDs
  and aliases fail validation.
- **Encryption in transit.** S3 Tables does not support HTTP: requests over HTTP are redirected to
  HTTPS. The module therefore writes no TLS-only deny statement.
- **No public exposure.** S3 Tables does not support public access policies. The module also
  rejects a `*` principal in `bucket_policy.statements`.
- **Least privilege.** Readers get `s3tables:GetTableData` and `s3tables:GetTableMetadataLocation`;
  writers add `s3tables:PutTableData` and `s3tables:UpdateTableMetadataLocation`, all on
  `<bucket ARN>/table/*` (the actions in the AWS resource policy examples). Caller statements accept
  only `s3tables:` actions and reject `*` and `s3tables:*`. Engines that need more actions (for
  example `GetTable` or `ListTables` through the Iceberg REST endpoint) get them through a caller
  statement.
- **No roles, no guardrails.** The module creates no IAM role, so `permissions_boundary_arn` does
  not apply. It adds no SCP, RCP or deny-based guardrail.
- **Secrets.** No input or output is secret.
- AWS references: [S3 Tables security](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-security-overview.html),
  [security limitations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-restrictions.html).

#### Caller key policy statements

The caller adds these to the key policy when it creates the key with `security/kms`. The bucket
ARN is deterministic, `arn:<partition>:s3tables:<region>:<account>:bucket/<application>-<environment>-<name>`,
so the key policy can name it before the bucket exists and there is no dependency cycle.

| # | Principal | Actions | Conditions | When |
| --- | --- | --- | --- | --- |
| KP1 | Service `maintenance.s3tables.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `StringLike kms:EncryptionContext:aws:s3:arn` = `<bucket ARN>/*` | Always. Without it `CreateTable` fails and maintenance stops. |
| KP2 | Each reader and writer role | `kms:Decrypt`, `kms:GenerateDataKey` | None | Roles in another account. A role in this account gets it from `reader_policy_json` or `writer_policy_json`. |
| KP3 | The Lake Formation service role (for example `service-role/S3TablesRoleForLakeFormation`) | `kms:GenerateDataKey`, `kms:Decrypt` | None | Only when Lake Formation access control is on. |
| KP4 | Service `metadata.s3.amazonaws.com` (with KP1's principal) | `kms:GenerateDataKey`, `kms:Decrypt` | As KP1 | Only when S3 Metadata tables use this bucket. |

Example KP1 statement:

```json
{
  "Sid": "AllowS3TablesMaintenance",
  "Effect": "Allow",
  "Principal": { "Service": "maintenance.s3tables.amazonaws.com" },
  "Action": ["kms:GenerateDataKey", "kms:Decrypt"],
  "Resource": "*",
  "Condition": {
    "StringLike": {
      "kms:EncryptionContext:aws:s3:arn": "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/*"
    }
  }
}
```

- **Sandbox-pending.** The KP1 condition is the one in the AWS example. AWS documents no
  `aws:SourceAccount` or `aws:SourceArn` condition for this principal, so none is listed. The module
  cannot read the key policy, so a missing KP1 shows only when the first table is created.
- **Applying identity.** The identity that applies the module needs `kms:DescribeKey` on the key,
  `s3tables:CreateTableBucket`, `s3tables:PutTableBucketEncryption`,
  `s3tables:PutTableBucketMaintenanceConfiguration`, `s3tables:CreateNamespace`,
  `s3tables:PutTableBucketPolicy` (with a policy) and `s3tables:TagResource` (with tags).
- **Changing the key.** A new key applies only to tables created afterwards. Keep the old key
  enabled until every table that uses it is deleted or copied; a disabled key breaks reads, writes,
  maintenance and PutRows commits.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input; the calling stack owns the provider and
the Region.

| Child module | Purpose |
| --- | --- |
| `observability/cloudwatch/alarm` | Creates the `putrows_commit_blocked` alarm. |

## Usage Examples

### Minimal Working Example

```hcl
module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "lake"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

```hcl
module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn

  table_bucket = {
    force_destroy = false
    maintenance = {
      unreferenced_file_removal = {
        status            = "enabled"
        unreferenced_days = 3
        non_current_days  = 10
      }
    }
  }

  namespaces = ["sales", "web_events"]

  bucket_policy = {
    create = true
    readers = {
      analyst = module.analyst_role.arn
    }
    writers = {
      etl = module.etl_role.arn
    }
    statements = {
      Steward = {
        actions = ["s3tables:PutTableBucketMaintenanceConfiguration"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-prod-steward"]
          },
        ]
        resources = ["bucket"]
      }
    }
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

Attach `module.lake.writer_policy_json` to the ETL role and `reader_policy_json` to the analyst role
in their own role modules. Create tables with `storage/s3tables-table`, passing `module.lake.arn`,
`module.lake.namespaces["sales"]` and `module.lake.kms_key_arn`. Runnable copies are in
`examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of the bucket name and the `Application` tag. `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it. | `string` | **Required** | Yes |
| `name` | Bucket name part. Same characters as `application`. The rendered name is validated, not truncated: 3 to 63 characters, no reserved prefix or suffix (table below). | `string` | **Required** | Yes |
| `kms_key_arn` | ARN of the customer managed key that is the bucket's default encryption key. Key ARN only. Not nullable. | `string` | **Required** | Yes |
| `table_bucket` | `force_destroy` and `maintenance.unreferenced_file_removal`. See the table below. | `object({...})` | `{}` | No |
| `namespaces` | Namespaces created in the bucket, named exactly as given. | `set(string)` | `[]` | No |
| `bucket_policy` | Optional authoritative bucket policy. See the table below. | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Only key: `putrows_commit_blocked`. | `object({...})` | `{}` | No |
| `tags` | Caller tags, merged under the four mandatory tags. At most 46; no `aws:` prefix. | `map(string)` | `{}` | No |

`table_bucket` fields:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `force_destroy` | `bool` | `false` | `true` deletes every namespace and table when the bucket is destroyed. It takes effect only after an apply that sets it. |
| `maintenance.unreferenced_file_removal.status` | `string` | `"enabled"` | `enabled` or `disabled`. |
| `maintenance.unreferenced_file_removal.unreferenced_days` | `number` | `3` | Whole number, at least 1. |
| `maintenance.unreferenced_file_removal.non_current_days` | `number` | `10` | Whole number, at least 1. Non-current objects are deleted permanently after this many days. |

`bucket_policy` fields:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `create` | `bool` | `false` | `true` needs at least one reader, writer or statement; `false` needs none. |
| `readers` | `map(string)` | `{}` | IAM role ARNs. One `Readers` statement. |
| `writers` | `map(string)` | `{}` | IAM role ARNs. One `Writers` statement. |
| `statements` | `map(object({...}))`, key = Sid | `{}` | Key `^[A-Za-z][A-Za-z0-9]{0,63}$`, not `Readers` or `Writers`. |
| `statements[*].effect` | `string` | `"Allow"` | `Allow` or `Deny`. |
| `statements[*].actions` | `list(string)` | Required | At least one; each `s3tables:<Action>`; no `*` or `s3tables:*`. |
| `statements[*].principals` | `list(object({ type = string, identifiers = list(string) }))` | Required | At least one; type `AWS` or `Service`; no `*`. |
| `statements[*].resources` | `set(string)` | `["tables"]` | `bucket` (the bucket ARN) and/or `tables` (`<bucket ARN>/table/*`). |
| `statements[*].conditions` | `list(object({ test = string, variable = string, values = list(string) }))` | `[]` | Each `test` and `variable` pair once. |

Namespace names: 1 to 255 characters `^[a-z0-9]([a-z0-9_]*[a-z0-9])?$`, not starting with `aws`.
Hyphens are not allowed, which is why namespaces are not rendered from the identity inputs.

Plan-time checks:

| Rule | Fails on |
| --- | --- |
| Rendered name at most 63 characters | `name` |
| No reserved prefix `xn--`, `sthree-`, `amzn-s3-demo-`, `aws` | `name` |
| No reserved suffix `-s3alias`, `--ol-s3`, `--x-s3`, `--table-s3` | `name` |
| Namespace characters, length and `aws` prefix | `namespaces` |
| Maintenance days whole numbers of at least 1; status `enabled` or `disabled` | `table_bucket` |
| Policy switch, role ARNs, statement keys, actions, principals, resources, conditions | `bucket_policy` |
| Key enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account, provider's Region | `data.aws_kms_key.this` postconditions |
| Rendered bucket policy at most 20480 bytes | `aws_s3tables_table_bucket_policy.this` precondition |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Table bucket ARN (the resource has no separate ID). | No |
| `arn` | Table bucket ARN. | No |
| `name` | Table bucket name. | No |
| `kms_key_arn` | ARN of the bucket's default key, read back from the key. Never null. | No |
| `namespaces` | Map of namespace name to namespace name, read from the created namespaces, so a table that references an entry waits for its namespace. | No |
| `owner_account_id` | Account ID that owns the bucket. | No |
| `reader_policy_json` | IAM policy JSON for reader roles: the two read actions on every table and `kms:Decrypt`, `kms:GenerateDataKey` on the key. | No |
| `writer_policy_json` | IAM policy JSON for writer roles: the four write actions on every table and the two key actions. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. Empty when alarms are off. | No |

There is no `endpoint` output: clients use the Regional S3 Tables endpoint
(`s3tables.<region>.amazonaws.com`) or the table's `warehouse_location`. Outputs never read the
bucket policy, so a role module can consume `writer_policy_json` without a cycle.

## Alarms

Alarms are off by default. `alarms.create = true` creates them, `alarms.disabled` skips a key and
`alarms.thresholds` overrides a threshold. With alarms on and `alarms.sns_topic_arn` null, a `check`
block warns that the alarms notify no one.

| Key | Metric | Query | Default threshold | Settings | What to do |
| --- | --- | --- | --- | --- | --- |
| `putrows_commit_blocked` | `AWS/S3/Tables` `PutRowsCommitBlocked` | Metrics Insights `SELECT MAX("PutRowsCommitBlocked") FROM "AWS/S3/Tables" WHERE "TableBucketName" = '<bucket>'` | `1` | Period 300, 1 evaluation period, `GreaterThanOrEqualToThreshold`, missing data `notBreaching` (no data is reported while commits succeed) | Call `GetChannel` on the affected table; for a KMS error code re-enable the key or restore S3 Tables access to it. |

The alarm is named `<application>-<environment>-<name>-putrows_commit_blocked`. The query covers
every table and channel in the bucket without depending on the dimension combinations S3 Tables
publishes. `storage/s3tables-table` has the same alarm for a single table.

Metrics not alarmed, and why:

| Metric | Reason |
| --- | --- |
| Request metrics (`4xxErrors`, `5xxErrors`, `FirstByteLatency`, `TotalRequestLatency` and the request counts) | Published only when request metrics are turned on for the bucket, and provider v6.75.0 has no resource to turn them on. |
| Daily storage metrics ("Total Bucket Storage", "Total number of files") | The AWS page gives display names, not metric names, and a size has no failure threshold. |
| `CompactionBytesProcessed`, `CompactionObjectsCount` | Daily maintenance volume; no failure threshold. Maintenance failures are read with `GetTableMaintenanceJobStatus`. |
| Replication metrics | Owned by `storage/s3tables-replication`. |

## Backup, Recovery and High Availability

- **Backup exemption.** The AWS Backup supported-resource pages do not list S3 Tables, so the module
  creates no vault or plan (standard 03 section 3.2). This is to be revisited when AWS Backup adds
  S3 Tables.
- **Native recovery.** Snapshot management keeps Iceberg snapshots for time travel (per table,
  `storage/s3tables-table` `maintenance.snapshot_management`). Unreferenced file removal marks
  unreferenced objects non-current after `unreferenced_days` and deletes them permanently after
  `non_current_days` (default 10). Raise `non_current_days` for a longer recovery window.
- **Restore procedure.** Roll back a table to an earlier snapshot with the query engine (Iceberg
  `rollback_to_snapshot`) while the snapshot is retained, or read from a replica created by
  `storage/s3tables-replication` and disassociate it to make it writable.
- **High availability.** S3 Tables is a Regional service with no AZ setting, so there is no `ha`
  input. The HA controls are replication to another Region or account and the retention settings.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| Table buckets | 100 per account and Region (adjustable) | [S3 Tables quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-regions-quotas.html) |
| Namespaces | 10,000 per bucket (adjustable) | Same |
| Tables | 100,000 per bucket (adjustable) | Same |
| Bucket and table policy size | 20 KB | [Security limitations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-restrictions.html) |
| Bucket name | 3 to 63 characters, unique per account and Region | [Naming rules](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-buckets-naming.html) |
| Tags | 50 per bucket; the module takes at most 46 caller tags | Standard 12 |

Account quotas are not checked at plan time.

## Lifecycle and Known Caveats

- **Recreation deletes data.** Changing `application`, `environment` or `name` replaces the bucket.
  With `force_destroy = false` (default) the delete fails while tables exist; with `true` every
  table is deleted and cannot be recovered. Record recreations in `CHANGELOG.md`.
- **`force_destroy`.** It takes effect only after a successful apply that sets it; setting it in the
  same apply that replaces or destroys the bucket has no effect.
- **Namespaces.** Removing a namespace from `namespaces` deletes it; S3 Tables rejects the delete
  while the namespace holds tables.
- **Authoritative bucket policy.** Statements added outside Terraform are removed on the next apply.
- **Drift.** Encryption and maintenance are always set, so changes made outside Terraform are
  reverted.
- **IAM eventual consistency.** A bucket policy or key policy that names a role created in the same
  apply can fail with an invalid-principal error. Run the apply again once the role exists.
- **Region.** The bucket is created in the provider's Region. The provider's per-resource `region`
  argument is not exposed (standard 06).

## References

- Provider docs (v6.75.0): `s3tables_table_bucket`, `s3tables_namespace`,
  `s3tables_table_bucket_policy`, `kms_key`, `caller_identity` and `region` (data sources).
- [SSE-KMS for table buckets](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-encryption.html),
  [KMS permissions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-permissions.html),
  [specifying SSE-KMS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-specify.html)
- [Resource-based policies](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-resource-based-policies.html)
- [Table bucket maintenance](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-table-buckets-maintenance.html)
- [CloudWatch metrics and dimensions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-metrics-dimensions.html),
  [PutRows monitoring](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-putrows-monitoring.html)
- [Quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-regions-quotas.html),
  [naming rules](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-buckets-naming.html)
