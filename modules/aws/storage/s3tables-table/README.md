# AWS S3 Tables Table Module

Creates one Apache Iceberg table in an S3 table bucket, with its maintenance settings, an optional
Iceberg schema and an optional authoritative table policy. The table inherits the bucket's
customer managed KMS key by default, or uses its own key set through `encryption.kms_key_arn`. It
outputs identity policies for reader and writer roles and creates the PutRows commit alarm through
`observability/cloudwatch/alarm` when alarms are on. The bucket and namespace come from
`storage/s3tables`.

Validated against Terraform 1.16.0 and `hashicorp/aws` v6.75.0 (unit tests under `mock_provider`;
the sandbox test is written, not run).

### Architecture & Managed Resources

```text
storage/s3tables: table bucket (arn, kms_key_arn) and namespace (namespaces[<name>])
        |
        v
+--------------------------------------------------------------------+
| aws_s3tables_table.this  <namespace>.<name>  (as given)            |
|   format ICEBERG, optional schema (iceberg.fields)                 |
|   encryption: inherited bucket key, or encryption.kms_key_arn      |
|   compaction and snapshot management                               |
|   aws_s3tables_table_policy.this  (table_policy)                   |
+--------------------------------------------------------------------+
        |  reader_policy_json / writer_policy_json attached by the caller
        v
CloudWatch alarm putrows_commit_blocked (module.alarms, off by default)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_s3tables_table.this` | Owned | Always created, format `ICEBERG`, named exactly as given. |
| `aws_s3tables_table_policy.this["this"]` | Owned | Only when `table_policy.create = true`. Authoritative. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | Only when `alarms.create = true`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_region.current` | Read | Checks the table's effective key, and that the key and bucket are in the caller's Region and account. |
| Table bucket and namespace | Referenced | Created by `storage/s3tables`. |
| KMS keys and key policies | Referenced | Created by the caller with `security/kms`. |
| Reader and writer roles | Referenced | The module attaches nothing to any role. |

Out of scope: views, table data, schema evolution after creation (done by the query engine), Glue
and Lake Formation grants, replication (`storage/s3tables-replication`) and record expiration
(provider v6.75.0 has no argument for it).

### Security & Compliance Guardrails

- **Encryption at rest.** Every table is encrypted with SSE-KMS under a customer managed key. With
  `encryption.kms_key_arn = null` (default) the table inherits the bucket's default key and the
  module checks `kms_key_arn`, the bucket key. With a per-table key the module sets the table's
  encryption configuration and checks that key instead. Postconditions on `data.aws_kms_key.this`
  require the key to be enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the
  caller's account and in the provider's Region; a postcondition on `data.aws_region.current`
  requires the bucket in the provider's Region and the caller's account. **Sandbox-pending:** the
  symmetric-only and same-Region rules follow the AWS documentation and are not yet confirmed in a
  sandbox.
- **Inherited key is not read back.** S3 Tables records the key at table creation. With the default,
  the module trusts that `kms_key_arn` is the bucket's current key; pass `storage/s3tables`
  `kms_key_arn` so they match.
- **Encryption in transit.** S3 Tables does not support HTTP, so no TLS-only deny statement is
  written.
- **No public exposure.** S3 Tables does not support public access policies. A `*` principal in
  `table_policy.statements` is rejected.
- **Least privilege.** Readers get `s3tables:GetTableData` and `s3tables:GetTableMetadataLocation`;
  writers add `s3tables:PutTableData` and `s3tables:UpdateTableMetadataLocation`, on this table's
  ARN only. Caller statements accept only named `s3tables:` actions.
- **No roles, no guardrails.** The module creates no IAM role and adds no SCP, RCP or deny-based
  guardrail.
- **Secrets.** No input or output is secret.

#### Caller key policy statements

The key policy of the effective key (bucket key or per-table key) needs:

| # | Principal | Actions | Conditions | When |
| --- | --- | --- | --- | --- |
| KP1 | Service `maintenance.s3tables.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `StringLike kms:EncryptionContext:aws:s3:arn` = `<table bucket ARN>/*` (bucket key) or `<table ARN>` (per-table key) | Always. Without it table creation and maintenance fail. |
| KP2 | Each reader and writer role | `kms:Decrypt`, `kms:GenerateDataKey` | None | Roles in another account. Roles in this account get it from `reader_policy_json` or `writer_policy_json`. |
| KP3 | The Lake Formation service role | `kms:GenerateDataKey`, `kms:Decrypt` | None | Only with Lake Formation access control. |

- A per-table key policy cannot name the table ARN before the table exists, because the ARN holds a
  generated table ID. Use `<table bucket ARN>/*` in KP1 for a per-table key as well, or update the
  key policy after the first apply.
- **Sandbox-pending:** the KP1 condition values follow the AWS examples; no `aws:SourceAccount`
  condition is documented for this principal.
- The applying identity needs `kms:DescribeKey`, `s3tables:CreateTable`,
  `s3tables:PutTableEncryption` (per-table key), `s3tables:PutTableMaintenanceConfiguration`,
  `s3tables:PutTablePolicy` (with a policy) and `s3tables:TagResource`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input.

| Child module | Purpose |
| --- | --- |
| `observability/cloudwatch/alarm` | Creates the `putrows_commit_blocked` alarm. |

## Usage Examples

### Minimal Working Example

```hcl
module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-table?ref=<version>"

  application      = "shop"
  environment      = "dev"
  name             = "orders"
  namespace        = module.lake.namespaces["sales"]
  table_bucket_arn = module.lake.arn
  kms_key_arn      = module.lake.kms_key_arn
}
```

Six inputs are required because a table needs its bucket, namespace and the key it inherits.

### Complete Production Example

```hcl
module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-table?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  namespace        = module.lake.namespaces["sales"]
  table_bucket_arn = module.lake.arn
  kms_key_arn      = module.lake.kms_key_arn

  # A per-table key. Changing it later replaces the table and deletes its data.
  encryption = {
    kms_key_arn = module.orders_kms.arn
  }

  maintenance = {
    compaction = {
      status              = "enabled"
      target_file_size_mb = 256
    }
    snapshot_management = {
      status                 = "enabled"
      min_snapshots_to_keep  = 3
      max_snapshot_age_hours = 168
    }
  }

  iceberg = {
    fields = [
      { name = "order_id", type = "string", required = true },
      { name = "order_date", type = "timestamp", required = true },
      { name = "total_amount", type = "decimal(10,2)" },
    ]
  }

  table_policy = {
    create  = true
    readers = { analyst = module.analyst_role.arn }
    writers = { etl = module.etl_role.arn }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts_topic.arn
  }

  tags = {
    Team = "orders"
  }
}
```

Runnable copies are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. `Application` tag and alarm names. `^[a-z0-9]([a-z0-9-]*[a-z0-9])?$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Table name, used as given for the table and its `Name` tag. 1 to 255 of `[a-z0-9_]`, starting and ending with a letter or digit; no hyphens. A change renames the table in place. | `string` | **Required** | Yes |
| `namespace` | Namespace, used as given. Same characters as `name`, not starting with `aws`. Pass `storage/s3tables` `namespaces[<name>]`. A change moves the table in place. | `string` | **Required** | Yes |
| `table_bucket_arn` | Table bucket ARN, in the caller's account and Region. A change replaces the table. | `string` | **Required** | Yes |
| `kms_key_arn` | The bucket's key ARN (`storage/s3tables` `kms_key_arn`). Checked when the table inherits it. Key ARN only; not nullable. | `string` | **Required** | Yes |
| `encryption` | `kms_key_arn` (`null`): `null` inherits the bucket key; a key ARN encrypts this table with its own key. | `object({...})` | `{}` | No |
| `maintenance` | `compaction` {`status` `"enabled"`, `target_file_size_mb` `512`} and `snapshot_management` {`status` `"enabled"`, `min_snapshots_to_keep` `1`, `max_snapshot_age_hours` `120`}. | `object({...})` | `{}` | No |
| `iceberg` | `fields` (list of {`name`, `type`, `required` `false`}, default `[]`; `type` is a lowercase Iceberg primitive type: `boolean`, `int`, `long`, `float`, `double`, `decimal(P,S)`, `date`, `time`, `timestamp`, `timestamptz`, `string`, `uuid`, `fixed[L]`, `binary`) and `properties` (`map(string)`, default `{}`). Empty `fields` creates the table without a schema. | `object({...})` | `{}` | No |
| `table_policy` | `create` (`false`), `readers`, `writers` (maps of key to role ARN) and `statements` (key = Sid; `effect` `"Allow"`, `actions`, `principals`, `conditions` `[]`). Resource is always the table ARN. | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Only key: `putrows_commit_blocked`. | `object({...})` | `{}` | No |
| `tags` | Caller tags under the four mandatory tags. At most 46; no `aws:` prefix. | `map(string)` | `{}` | No |

Plan-time checks:

| Rule | Fails on |
| --- | --- |
| Name and namespace characters and length; namespace not starting with `aws` | `name`, `namespace` |
| Bucket ARN and key ARN format | `table_bucket_arn`, `kms_key_arn`, `encryption` |
| Maintenance status values; target file size 64 to 512 MB; snapshot numbers whole and at least 1 | `maintenance` |
| Properties only with fields; non-empty field names and types; types from the Iceberg primitive set; unique field names | `iceberg` |
| Policy switch, role ARNs, Sid keys, effect, actions, principals, conditions | `table_policy` |
| Alarm keys, positive thresholds, SNS topic ARN | `alarms` |
| Effective key enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account, provider's Region | `data.aws_kms_key.this` postconditions |
| Bucket in the provider's Region and the caller's account | `data.aws_region.current` postcondition |
| Rendered table policy at most 20480 bytes (rendered at plan with a placeholder table ID of the real length) | `aws_s3tables_table_policy.this` precondition |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Table ARN (no separate ID). | No |
| `arn` | Table ARN. Pass it to `storage/s3tables-replication` `table_replications`. | No |
| `name` | Table name, as given. | No |
| `namespace` | Namespace, as given. | No |
| `table_bucket_arn` | Table bucket ARN. | No |
| `kms_key_arn` | The effective key: `encryption.kms_key_arn` when set, otherwise the inherited bucket key. Never null. | No |
| `warehouse_location` | S3 URI Iceberg clients read and write. | No |
| `reader_policy_json` | IAM policy JSON for reader roles on this table and its key. | No |
| `writer_policy_json` | IAM policy JSON for writer roles on this table and its key. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. Empty when alarms are off. | No |

## Alarms

Alarms are off by default; `alarms.create = true` creates them. With alarms on and no
`sns_topic_arn`, a `check` block warns.

| Key | Metric | Query | Default threshold | Settings | What to do |
| --- | --- | --- | --- | --- | --- |
| `putrows_commit_blocked` | `AWS/S3/Tables` `PutRowsCommitBlocked` | `SELECT MAX("PutRowsCommitBlocked") FROM "AWS/S3/Tables" WHERE "TableBucketName" = '<bucket>' AND "Namespace" = '<namespace>' AND "TableName" = '<name>'` | `1` | Period 300, 1 evaluation period, `GreaterThanOrEqualToThreshold`, missing data `notBreaching` | Call `GetChannel` on the table; for a KMS error re-enable the key or restore S3 Tables access to it. |

The alarm is named `<application>-<environment>-<bucket>-<namespace>-<name>-putrows_commit_blocked`.
The query covers every channel of the table. **Sandbox-pending:** the Metrics Insights form for this
metric is not yet confirmed against live data.

Not alarmed: request metrics (need a bucket metrics configuration the provider cannot set), storage
metrics (no documented metric names) and the daily compaction metrics (no failure threshold).
Maintenance failures are read with `GetTableMaintenanceJobStatus`.

## Backup, Recovery and High Availability

- **Backup exemption.** AWS Backup does not list S3 Tables, so no vault or plan is created
  (standard 03 section 3.2).
- **Native recovery.** Snapshot management keeps at least `min_snapshots_to_keep` snapshots and
  snapshots younger than `max_snapshot_age_hours`. Roll back with the engine's Iceberg
  `rollback_to_snapshot`. Raise both values for a longer window.
- **Replicas.** `storage/s3tables-replication` keeps read-only replicas in other buckets.
- **High availability.** S3 Tables is Regional with no AZ setting; there is no `ha` input.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| Tables per bucket | 100,000 (adjustable) | [S3 Tables quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-regions-quotas.html) |
| Table and namespace names | 1 to 255 characters | [Naming rules](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-buckets-naming.html) |
| Table policy size | 20 KB | [Security limitations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-restrictions.html) |
| Compaction target file size | 64 to 512 MB | [Table maintenance](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-maintenance.html) |
| Tags | 50 per table; at most 46 caller tags | Standard 12 |

## Lifecycle and Known Caveats

- **Per-table key change replaces the table.** Setting, changing or removing a value in
  `encryption.kms_key_arn` on an existing table forces replacement (the provider marks the encryption
  configuration `RequiresReplace`), and the table's data is deleted. Plan the change as a migration:
  create a new table, copy the data, then switch readers and writers. Setting the value back to
  `null` does not move the table to the bucket key: the provider keeps the key in state, so the table
  keeps its current key until it is replaced.
- **Inheritance is fixed at creation.** A table that inherits the bucket key keeps the key that was
  the bucket default when it was created. Changing the bucket key in `storage/s3tables` affects only
  new tables; keep the old key enabled while existing tables use it.
- **Schema changes replace the table.** Any change to `iceberg` replaces the table and deletes its
  data. Evolve the schema with the query engine instead and leave `iceberg` unchanged.
- **Renames are in place.** Changing `name` or `namespace` renames or moves the table without data
  loss. A change to `table_bucket_arn` replaces it.
- **Authoritative table policy.** Statements added outside Terraform are removed on the next apply.
- **IAM eventual consistency.** A table policy that names a role created in the same apply can fail
  with an invalid-principal error; run the apply again.
- **Deleting.** Destroying the module deletes the table and its data.

## References

- Provider docs (v6.75.0): `s3tables_table`, `s3tables_table_policy`, `kms_key`, `region`,
  `caller_identity`.
- [Tables](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-tables.html),
  [table maintenance](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-maintenance.html)
- [SSE-KMS for tables](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-encryption.html),
  [KMS permissions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-kms-permissions.html)
- [Resource-based policies](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-resource-based-policies.html)
- [CloudWatch metrics](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-metrics-dimensions.html)
