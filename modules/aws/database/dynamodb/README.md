# AWS DynamoDB Table Module

Creates one Amazon DynamoDB table encrypted with the caller's customer managed KMS key, with
point-in-time recovery always on, deletion protection on by default and on-demand capacity by
default. Optional parts: provisioned capacity with fixed units, global and local secondary
indexes, Time to Live, DynamoDB Streams, a Kinesis Data Streams destination, Contributor Insights,
a table resource-based policy generated from reader and writer role maps, CloudWatch alarms, and
global table replicas (version 2019.11.21) in other Regions, each encrypted with the caller's key
for that Region. It is the stateful store other modules read and write through `arn`,
`index_arns`, `stream_arn`, `replica_arns` and `replica_stream_arns`.

### Architecture & Managed Resources

![database/dynamodb architecture: caller inputs, owned resources in the table's Region and the replica Regions, outputs](docs/architecture.svg)

| Resource | File | Created when |
| --- | --- | --- |
| `aws_dynamodb_table.this` (SSE with `kms_key_arn`, PITR on, attribute set derived from the keys, inline GSIs with `key_schema`, LSIs, TTL, stream, table class, warm throughput) | `dynamodb.tf` | Always |
| `aws_dynamodb_table.this` `replica` blocks, one per `replicas` key (replica SSE with that replica's key, deletion protection, PITR, tags copied from the table) | `dynamodb.tf` | `replicas` is non-empty |
| `data.aws_kms_key.replica["<region>"]` (inline key check of each replica key, read in the replica's Region) | `data.tf` | One per `replicas` key |
| `aws_dynamodb_resource_policy.this[0]` | `policy.tf` | `reader_role_arns` or `writer_role_arns` is non-empty |
| `aws_dynamodb_kinesis_streaming_destination.this[0]` | `kinesis.tf` | `kinesis.enabled = true` |
| `aws_dynamodb_contributor_insights.this["table"]`, `["<gsi name>"]` | `insights.tf` | `contributor_insights.enabled = true` (table always; each `gsi_names` entry) |
| `module.alarms` (`observability/cloudwatch/alarm`), `check.alarm_notifications` | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, ARN checks) |

There is no top-level `create`. The table is always created. Each optional part has its own switch
(`stream.enabled`, `kinesis.enabled`, `contributor_insights.enabled`, `alarms.create`) or appears
when its input is set (`ttl.attribute_name`, the role maps, the index maps, `replicas`). PITR and
encryption have no switch. With `replicas = {}` (the default) the module plans exactly as a
single-Region table: no `replica` block and no replica key check.

**Owned and referenced resources.** Owned: everything above, including the replica tables, which
the table resource creates and deletes through `UpdateTable` in the table's Region. Referenced
(inputs, never created): the KMS key (`kms_key_arn`), one KMS key per replica Region
(`replicas[*].kms_key_arn`), the reader and writer IAM roles, the Kinesis data stream, the alarm
SNS topic. Not created: a KMS key, key policy, alias or grant (also none in a replica Region); an
IAM role or policy; a Kinesis stream; an S3 bucket; an AWS Backup vault or plan; an Application
Auto Scaling target or policy; a DAX cluster (DAX cannot use a customer managed key); a global
table witness or a multi-Region strong consistency (MRSC) global table; legacy (2017.11.29)
global tables; restores, S3 imports or exports; table items.

**Account-wide and Region-wide settings are not managed**: DynamoDB account throughput quotas
(Service Quotas), `aws_backup_region_settings`, `aws_backup_global_settings`, and the
service-linked roles AWS creates itself (`AWSServiceRoleForDynamoDBKinesisDataStreamsReplication`
on the first Kinesis destination; the Application Auto Scaling role).

**Design answers (standard 08).**

- **Resources (8.1).** One primary resource, `aws_dynamodb_table.this`. The `attribute` set is
  derived from `key`, the GSI keys and the LSI keys: the provider rejects an attribute no key uses
  and a key without an attribute. GSIs are inline with `key_schema` (the inline `hash_key` and
  `range_key` of an index are deprecated; the standalone `aws_dynamodb_global_secondary_index` is
  experimental). Replicas are inline `replica` blocks on the table (provider 6.75.0), one per
  `replicas` key through `dynamic` `for_each`: the table resource is the only one that exports
  each replica's `stream_arn`, and it needs no provider alias per Region. Not used:
  `aws_dynamodb_global_table` (legacy 2017.11.29 version, no customer managed key),
  `aws_dynamodb_table_replica` (cannot be combined with inline `replica` blocks, exports no replica
  stream ARN, and would need the table to ignore `replica` changes), `global_table_witness` and
  `consistency_mode = "STRONG"` (MRSC, out of scope), `aws_dynamodb_tag` (perpetual diff with the
  table's own tags, and with `propagate_tags` on replicas), `aws_dynamodb_table_item` (item data
  would sit in state), `aws_dynamodb_table_export` (a one-shot data job).
- **Integration (8.2).** `reader_role_arns` and `writer_role_arns` are maps of static labels to
  same-account role ARNs, validated by pattern; the module writes the table resource policy from
  them (section Integration). `kinesis.stream_arn` is validated as a Kinesis data stream ARN; the static `kinesis.enabled`
  switch keeps the destination's `count` known when the stream is created in the same apply.
- **HA (8.4).** DynamoDB is regional by design and replicates across Availability Zones; it has no
  AZ setting, so there is no `ha` object. The HA controls are PITR, deletion protection, the
  restore procedure below and, across Regions, the optional `replicas` (global tables,
  multi-Region eventual consistency). Replicas are off by default (`{}`), the same in every
  environment.
- **Backup (8.5).** Native PITR, always on for the table (standard 03 section 3.2), and on by
  default for each replica (`point_in_time_recovery`, 35-day window; PITR is not synchronized
  across replicas). No AWS Backup vault and no `backup` input (see Backup and recovery).
- **Resilience (8.6).** Failure modes are in Known caveats; quotas in Quotas and limits.

### Security & Compliance Guardrails

- **Encryption at rest.** The table, its indexes and its stream are encrypted with `kms_key_arn`
  (`server_side_encryption { enabled = true, kms_key_arn = <checked key ARN> }` always). The AWS
  owned key and the `aws/dynamodb` AWS managed key are never used. The input accepts a key ARN only
  (`key/<id>` or `key/mrk-<id>`) because the provider accepts an ARN only; key IDs and aliases fail
  at plan. The module never creates a key, key policy, alias or grant.
  **Replica keys:** a KMS key serves one Region, so each replica is encrypted with
  `replicas["<region>"].kms_key_arn`, a required, non-null customer managed key ARN in that Region
  (for example the replica of a multi-Region `security/kms` key). AWS requires every replica to use
  the same key type as the table, so there is no AWS owned or AWS managed fallback for a replica
  either.
  **Single exemption:** Contributor Insights data sent to CloudWatch is encrypted by AWS with an AWS
  owned key; the insights resource has no key argument. Contributor Insights is off by default.
- **Inline key check** (`data.tf`, standard 03 section 3.3). Postconditions on
  `data.aws_kms_key.this`: enabled; `key_manager = CUSTOMER`; `key_spec` in `["SYMMETRIC_DEFAULT"]`
  (DynamoDB supports only symmetric keys); `key_usage = ENCRYPT_DECRYPT`; key in the caller's
  account; and, for this module, the key's partition and Region equal the provider's (DynamoDB calls
  `DescribeKey` in the table's Region). The checked ARN is the ARN the table uses.
  `data.aws_kms_key.replica["<region>"]` runs the same five checks on each replica key, read with
  the data source's `region` argument in the replica's Region (KMS answers `DescribeKey` only
  there); the key ARN's Region is checked against the map key at plan (V25) and its partition
  before the read (L8). The checked ARN is the ARN the replica uses. No data source returns a key
  policy, so the module cannot verify the statements below.
- **Resource-based policy.** Written only from `reader_role_arns` and `writer_role_arns`:
  `Version = "2012-10-17"`, explicit role principals, never `Principal "*"`, never `dynamodb:*`,
  never an `index/*` wildcard. Readers get `dynamodb:GetItem`, `BatchGetItem`, `Query`, `Scan` on
  the table ARN and each explicit index ARN; writers get `dynamodb:PutItem`, `UpdateItem`,
  `DeleteItem`, `BatchWriteItem` on the table ARN only. DynamoDB runs Block Public Access when the
  policy is put. A policy attached outside the module is overwritten on the first apply that sets
  either map.
- **No cross-account access.** Role values must be IAM role ARNs (no `*`, `:root`, user or
  assumed-role ARN); a role in another account or partition fails at plan (L1, L2). There is no
  external-principal input, no `Principal "*"` and no `aws:PrincipalOrgID` condition;
  cross-account access is deferred to Wave 6. The Kinesis stream must be in the table's account
  and Region (L4).
- **IAM.** The module creates no role, so `permissions_boundary_arn` and `role_arn` do not apply.
  Same-account principals need only the resource policy; an identity policy is optional. An
  unconditional identity-policy allow bypasses attribute conditions; the module writes none. No
  guardrails (SCP, RCP or deny statements) are added.
- **Encryption in transit.** DynamoDB endpoints are HTTPS. No TLS-only deny is written to the
  resource policy (spec O17).
- **Secrets.** The module takes no secrets. The policy holds ARNs only. Items are never written by
  Terraform. Contributor Insights reports show partition and sort key values. Key and index
  attribute names are visible to anyone allowed `DescribeTable`, and key values can appear in
  CloudTrail and other logs: keep sensitive data out of key names and values (AWS security best
  practices).
- **Plan-time validation** (standard 08 section 8.9). Each rule fails at plan with a message naming
  the values given and the allowed values, and each has an `expect_failures` test except where
  noted: V1 `environment`; V2 `application` and `name` 1 to 64 characters from `A-Z a-z 0-9 _ . -`
  (tested), plus the rendered name 3 to 255 characters (no truncation; standard 12). The rendered
  length part cannot fail: the shortest rendered name is 7 characters (`a-dev-b`) and the longest
  137 (64 + 1 + 7 + 1 + 64), so it has no `expect_failures` test; V3 at most 42 caller tags (46 with governance); V4 `kms_key_arn` key ARN form; V5 key
  types `S`, `N`, `B`, non-empty names, one type per attribute name across the table and index
  keys; V6 capacity mode and units per mode, `on_demand_max_*` only on-demand and `-1` or 1 or more;
  V7 warm throughput at least 12000 read and 4000 write; V8 GSI units per mode; V9 GSI names 3 to
  255, 1 to 4 `hash_keys`, at most 4 `range_keys`, GSI and LSI names unique; V10 projection types,
  `INCLUDE` needs attributes and other types none, at most 100 projected attributes over all
  indexes; V11 at most 5 LSIs and their names, LSIs only with a table sort key (`key.range`); V12 table class, PITR 1 to 35 days; V13 stream view
  type; V14 TTL attribute name non-empty; V15 insights mode, `gsi_names` are GSIs of this table and
  not `table`; V16 role labels and role ARN form; V17 `kinesis.enabled` with a `stream_arn` (and none without), Kinesis stream ARN form; V18 alarm keys known
  and valid for the capacity mode, SNS topic ARN; V19 replica Region names (lowercase AWS Region
  format); V20 no Region twice (case and spacing ignored; see the note below); V21 replicas need
  `stream.enabled = true` with `view_type = "NEW_AND_OLD_IMAGES"`; V22 replicas need
  `capacity.mode = "on_demand"`; V23 every replica `kms_key_arn` non-null; V24 replica
  `kms_key_arn` key ARN form; V25 replica key in the replica's Region. Late checks (preconditions
  and postconditions, still plan time): L1 role accounts, L2 role partitions, L3 policy at most
  20,000 characters, L4 stream account, Region and partition, L6 key Region and partition, L7 no
  replica in the table's own Region, L8 replica key partition, and the replica key check above.
  Apply-time check: the table ARN equals the formula the policy, `index_arns` and `replica_arns`
  use. V20 note: `replicas` is a map keyed by Region, so a key cannot repeat; V20 catches keys that
  differ only in case or spacing, which V19 also rejects, so its test fails both rules.
- **AWS references.** DynamoDB security best practices
  <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/best-practices-security.html>;
  encryption at rest <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/encryption.usagenotes.html>
  and <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/encryption.howitworks.html>;
  resource-based policies <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/access-control-resource-based.html>
  and <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/rbac-considerations.html>;
  Block Public Access <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/rbac-bpa-rbp.html>;
  PITR <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/PointInTimeRecovery_Howitworks.html>;
  backup and restore <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/Backup-and-Restore.html>;
  Kinesis Data Streams for DynamoDB <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/kds.html>;
  metrics <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/metrics-dimensions.html>;
  quotas <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/ServiceQuotas.html>;
  naming rules <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/HowItWorks.NamingRulesDataTypes.html>;
  global tables: how they work and settings synchronization
  <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/V2globaltables_HowItWorks.html>,
  MREC and its streams <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/global-tables-mrec.html>,
  security, IAM and KMS <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/globaltables-security.html>,
  best practices <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/V2globaltables_reqs_bestpractices.html>,
  tutorial <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/V2globaltables.tutorial.html>,
  `UpdateTable` `ReplicaUpdates` <https://docs.aws.amazon.com/amazondynamodb/latest/APIReference/API_UpdateTable.html>
  (read on 2026-12-21).
  The security best practices page and its preventative and detective sub-pages
  (`best-practices-security-preventative.html`, `best-practices-security-detective.html`) were read
  on 2026-12-17. Coverage: encryption at rest with a customer managed key (mandatory input); access
  by IAM role ARNs only; no sensitive data in key names or values (Secrets above). Left to the
  caller or account: IAM condition keys for fine-grained access, VPC endpoints and
  `aws:SourceVpce`, client-side encryption, CloudTrail data events, AWS Config rules (Account-wide
  and Region-wide settings are not managed). No design change resulted.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (GSI `key_schema`, Contributor Insights `mode`, warm throughput, `replica` `consistency_mode`, data source `region` argument) |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3. The unit tests use run
`state_key` (added in Terraform 1.11.0) and so need Terraform 1.11 or later; the module itself
needs 1.9. The module declares no
`provider` block, no `region` input and no provider alias; the calling stack's provider sets the
table's Region, and the replica Regions are the keys of `replicas` (see Global tables). Child module:
`observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "dynamodb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "orders"
  kms_key_arn = module.kms.arn

  key = {
    hash = { name = "pk", type = "S" }
  }
}
```

### Complete Production Example

```hcl
module "dynamodb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  tags        = { DataClass = "confidential" }

  key = {
    hash  = { name = "pk", type = "S" }
    range = { name = "sk", type = "S" }
  }

  global_secondary_indexes = {
    by_status = {
      hash_keys  = [{ name = "status", type = "S" }]
      range_keys = [{ name = "created_at", type = "N" }]
    }
    by_customer = {
      hash_keys          = [{ name = "tenant_id", type = "S" }, { name = "customer_id", type = "S" }]
      projection_type    = "INCLUDE"
      non_key_attributes = ["total", "currency"]
    }
  }

  local_secondary_indexes = {
    by_updated = { range_key = { name = "updated_at", type = "N" }, projection_type = "KEYS_ONLY" }
  }

  capacity             = { mode = "on_demand", on_demand_max_read_units = 4000, on_demand_max_write_units = 2000 }
  table                = { table_class = "STANDARD", deletion_protection = true, pitr_recovery_days = 35 }
  stream               = { enabled = true, view_type = "NEW_AND_OLD_IMAGES" }
  ttl                  = { attribute_name = "expires_at" }
  contributor_insights = { enabled = true, gsi_names = ["by_status"] }

  reader_role_arns = { api = var.reader_role_arn }
  writer_role_arns = { ingest = var.writer_role_arn }
  kinesis          = { enabled = true, stream_arn = var.kinesis_stream_arn }

  # Global table replica; its key is the us-west-2 replica of a multi-Region security/kms key.
  replicas = {
    "us-west-2" = { kms_key_arn = module.kms.replica_arn }
  }

  alarms = { create = true, sns_topic_arn = var.alarm_topic_arn }
}
```

Runnable copies, including the `security/kms` key with the statements below, live in
`examples/minimal` and `examples/complete`. Replace `<version>` with the release tag your stack
pins.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the table name and the `Application` tag. 1 to 64 characters from `A-Z a-z 0-9 _ . -`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the table name `<application>-<environment>-<name>`. 1 to 64 characters from `A-Z a-z 0-9 _ . -`. ForceNew. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (ARN only) in the caller's account, Region and partition. Encrypts the table, indexes and stream. | `string` | **Required** | Yes |
| `key` | `hash = { name, type }`, `range = { name, type }` (optional). `type` is `S`, `N` or `B`. ForceNew. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 42 (46 with the 4 governance tags). Governance tags win. | `map(string)` | `{}` | No |
| `kinesis` | `enabled` (`false`; static switch for the streaming destination), `stream_arn` (Kinesis data stream ARN in this account and Region; required when enabled, `null` otherwise; may be unknown at plan). | `object({...})` | `{}` | No |
| `reader_role_arns` | Label (`^[a-z][a-z0-9_-]{0,31}$`) to same-account IAM role ARN; read actions on the table and its indexes. | `map(string)` | `{}` | No |
| `writer_role_arns` | Same shape; write actions on the table. | `map(string)` | `{}` | No |
| `global_secondary_indexes` | Map keyed by index name of `{ hash_keys (1 to 4 { name, type }), range_keys ([], at most 4), projection_type ("ALL"), non_key_attributes ([]; INCLUDE only), read_units, write_units (provisioned only), on_demand_max_read_units, on_demand_max_write_units (on-demand only; null, -1 or 1+) }`. | `map(object({...}))` | `{}` | No |
| `local_secondary_indexes` | Map keyed by index name of `{ range_key = { name, type }, projection_type ("ALL"), non_key_attributes ([]) }`. At most 5; needs a table sort key (`key.range`). Create-time only. | `map(object({...}))` | `{}` | No |
| `capacity` | `mode` (`"on_demand"` or `"provisioned"`), `read_units`, `write_units` (provisioned, 1+), `on_demand_max_read_units`, `on_demand_max_write_units` (on-demand; null, -1 or 1+), `warm_read_units` (12000+), `warm_write_units` (4000+). All units `null` by default. | `object({...})` | `{}` | No |
| `table` | `table_class` (`"STANDARD"` or `"STANDARD_INFREQUENT_ACCESS"`), `deletion_protection` (`true`), `pitr_recovery_days` (`35`, 1 to 35). | `object({...})` | `{}` | No |
| `stream` | `enabled` (`false`), `view_type` (`"NEW_AND_OLD_IMAGES"`; `KEYS_ONLY`, `NEW_IMAGE`, `OLD_IMAGE`). | `object({...})` | `{}` | No |
| `ttl` | `attribute_name` (`null` = off), `enabled` (`true`; set `false` with the name to turn TTL off on a live table). | `object({...})` | `{}` | No |
| `contributor_insights` | `enabled` (`false`), `mode` (`"THROTTLED_KEYS"` or `"ACCESSED_AND_THROTTLED_KEYS"`), `gsi_names` (`[]`; GSI names, not `table`). | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (set of keys), `thresholds` (key to number). Keys in the Alarms table. | `object({...})` | `{}` | No |
| `replicas` | Map keyed by AWS Region name (not the table's Region) of `{ kms_key_arn (required, non-null customer managed key ARN in that Region and account), deletion_protection (true), point_in_time_recovery (true) }`. Needs `stream.enabled = true` with `NEW_AND_OLD_IMAGES` and `capacity.mode = "on_demand"`. | `map(object({...}))` | `{}` | No |

Not inputs: `billing_mode` (from `capacity.mode`), `attribute` (derived), `server_side_encryption`,
`point_in_time_recovery.enabled` (fixed `true`), `region`, `timeouts`,
`permissions_boundary_arn` (no role), `backup` (native PITR), `ha` (regional service). For
replicas: `propagate_tags` (fixed `true`), `consistency_mode` (fixed `EVENTUAL`),
`global_table_witness`, a per-replica table class and per-replica tags (not supported by the
provider's inline `replica` block; see Global tables).

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Table name (the provider `id`). | No |
| `arn` | Table ARN. | No |
| `name` | Rendered table name `<application>-<environment>-<name>`. | No |
| `kms_key_arn` | The caller's key, read back by the inline key check. Never null. | No |
| `stream_arn` | Latest DynamoDB Streams ARN, for `compute/lambda` `event_sources`; `null` when `stream.enabled = false`. Changes whenever the stream is turned off and on. | No |
| `index_arns` | Secondary index name (GSI and LSI) to `<arn>/index/<name>`, known at plan; `{}` without indexes. Beyond the plan contract, so consumers do not build index ARNs. | No |
| `replica_arns` | Replica Region to replica table ARN `arn:<partition>:dynamodb:<region>:<account>:table/<name>`, known at plan; `{}` without replicas. Beyond the baseline, for identity policies in replica Regions. | No |
| `replica_stream_arns` | Replica Region to that replica's latest stream ARN (each replica has its own stream), known after apply; `{}` without replicas. Beyond the baseline, for stream consumers in replica Regions. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `endpoint` (clients use the regional DynamoDB endpoint), no `role_arn` (no role) and no
`backup_plan_arn` (native PITR). `stream_label` is not exported (a changing label, not an
identifier).

## Caller key policy statements

The module never changes the key policy. DynamoDB uses the key on behalf of the principal that
selects it (the applying role) and decrypts with the identity of the principal that reads the
table. Add these when you create the key with `security/kms`. `<account>` is the account ID.

| # | Principal | Actions | Conditions | How to add it |
| --- | --- | --- | --- | --- |
| KP1 | The role that runs Terraform (selects the key at create and update) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey`, `kms:CreateGrant` | AWS example: `StringLike kms:ViaService = dynamodb.*.amazonaws.com`. Optional narrowing: `StringEquals kms:EncryptionContext:aws:dynamodb:subscriberId = <account>` (unverified in a key policy, spec O4) | The applying role's IAM policy scoped to the key ARN (the `security/kms` root statement delegates to IAM), or `key_user_arns` (no `ViaService` condition, broader) |
| KP2 | Service `dynamodb.amazonaws.com` | None documented for a customer managed key | n/a | Not added (spec O5; the sandbox run confirms) |
| KP3 | Each `reader_role_arns` role | `kms:Decrypt` | Recommended in the role's IAM policy: `kms:ViaService = dynamodb.<region>.amazonaws.com` | `decrypt_only_arns = { <label> = <role arn> }`, or the role's IAM policy |
| KP4 | Each `writer_role_arns` role | `kms:Decrypt` (whether writes need `kms:GenerateDataKey` is not documented, spec O6) | As KP3 | As KP3; add `kms:GenerateDataKey` if the sandbox run shows a denial |
| KP5 | Stream readers (for example a Lambda role) | None documented (spec O6) | n/a | Not added |
| KP6 | Each replica key (`replicas["<region>"].kms_key_arn`) | KP1 for the role that runs Terraform (`kms:ViaService = dynamodb.<replica region>.amazonaws.com`), plus KP3 and KP4 for the roles that read and write the replica in that Region; `kms:DescribeKey` for the deployer is needed for the inline check | As KP1 and KP3, with the replica's Region | A multi-Region `security/kms` key with `replica.create = true` carries the primary's statements to the replica; otherwise create a key per Region with the same statements. No statement for the replication service-linked role is documented (unverified; the sandbox run confirms) |

DynamoDB creates table-specific grants bound by the encryption context (`aws:dynamodb:tableName`,
`aws:dynamodb:subscriberId`); do not revoke them. `aws:SourceAccount` and `aws:SourceArn` are not
documented for DynamoDB's use of the key. Do not name roles in the key policy in the same apply
that creates them (IAM eventual consistency, standard 05): a first apply can fail with an invalid
principal error; re-run `terraform apply`. A Kinesis stream's own key belongs to the Kinesis
module.

**Key lifecycle.** Disabling the key or scheduling its deletion makes the table inaccessible; after
seven days AWS archives it (a backup is made and the table removed). The inline check catches a
disabled key at plan only. Create the key with `deletion_window_in_days = 30` in `security/kms`. A
key change is an in-place update: keep the old key enabled until the table's `SSEDescription`
shows the new key as ENABLED, and keep retired keys enabled until on-demand backups made with them
age out. A replica key follows the same rules in its Region, and more strictly: DynamoDB needs the
replica's key to delete the replica, and an MREC replica whose key stays inaccessible for more
than 20 hours is converted to a single-Region table. Remove the replica first, wait for the table
to be `ACTIVE`, then disable the key. Changing a replica's `kms_key_arn` deletes and recreates that
replica (provider behaviour), and key changes are blocked while a replica is being added.

## Integration

| Contract | Source | Used for |
| --- | --- | --- |
| `kms_key_arn` | `security/kms` `arn` | Encryption |
| `reader_role_arns`, `writer_role_arns` | Role ARNs, for example `compute/lambda` `role_arn` or `security/iam/role` `arn` | Table resource-based policy |
| `kinesis.stream_arn` | Any same-account, same-Region Kinesis data stream, also one created in the same apply (the `analytics/kinesis` module is not built yet) | Streaming destination |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Alarm actions |
| `stream_arn` (output) | Consumed by `compute/lambda` `event_sources` | Stream processing |
| `arn`, `index_arns` (outputs) | Consumed by identity policies of other modules | Table and index access |
| `replicas[*].kms_key_arn` | `security/kms` `replica_arn` (multi-Region key) or a `security/kms` key created with the replica Region's provider | Replica encryption |
| `replica_arns`, `replica_stream_arns` (outputs) | Identity policies and stream consumers in replica Regions | Replica access, replica stream processing |

- Use static labels in the role maps (`{ worker = module.lambda.role_arn }`): the label is the map
  key, so an unknown role ARN never makes an unknown key.
- `stream_arn` is unknown until the stream exists (AWS assigns its label). `compute/lambda`
  currently cannot plan with an unknown stream ARN in `event_sources` (its generated role policy
  set becomes unknown). Until that is fixed in `compute/lambda`, create the table with the stream
  on first, then wire `stream_arn` into the function in a second apply.
- Readers get the table and each explicit index ARN in one statement, as the PutResourcePolicy
  documentation asks. Renaming a role label only edits the policy.
- The policy applies eventually consistent; AWS blocks a second policy update within 15 seconds
  of the previous one. One resource writes it, so a normal apply does not hit this; two applies in
  quick succession can.
- No resource policy is attached to the stream (it cannot be attached while the stream is created,
  and `stream_arn` changes with the stream). Stream readers use their own identity policy, for
  example the `compute/lambda` event-source policy scoped to `stream_arn`.
- A table has one Kinesis destination at a time; a second one enabled outside the module fails the
  apply (L5).
- Resource policies cover the table and stream actions. PartiQL, `Transact*` and
  `ConditionCheckItem` actions are not granted (spec O7); add them through the role's identity
  policy if needed.

**Deployer permissions** (read from the provider source and AWS pages, not the service
authorization reference; spec O12): `dynamodb:CreateTable`, `DescribeTable`, `UpdateTable`,
`DeleteTable`, `ListTagsOfResource`, `TagResource`, `UntagResource`, `DescribeContinuousBackups`,
`UpdateContinuousBackups`, `DescribeTimeToLive`, `UpdateTimeToLive`, `PutResourcePolicy`,
`GetResourcePolicy`, `DeleteResourcePolicy`, `EnableKinesisStreamingDestination`,
`DescribeKinesisStreamingDestination`, `DisableKinesisStreamingDestination`,
`DescribeContributorInsights`, `UpdateContributorInsights`; `kinesis:ListStreams`,
`kinesis:PutRecords`, `kinesis:DescribeStream`; `iam:CreateServiceLinkedRole` for
`kinesisreplication.dynamodb.amazonaws.com` on the first Kinesis destination; the KMS actions of
KP1; and the CloudWatch alarm actions of the alarm child when alarms are on. The resource policy
need not name the deployer: same-account identity policies grant access on their own. With
`replicas` (AWS global tables security page): `dynamodb:UpdateTable` on the table; in each replica
Region `dynamodb:CreateTable`, `CreateTableReplica`, `Query`, `Scan`, `UpdateItem`, `PutItem`,
`GetItem`, `DeleteItem`, `BatchWriteItem`, and to remove a replica `DeleteTable` and
`DeleteTableReplica`; `DescribeTable`, `DescribeContinuousBackups`, `UpdateContinuousBackups`,
`ListTagsOfResource`, `TagResource` and `UntagResource` in each replica Region (the provider reads
and sets PITR, deletion protection and tags there); `kms:DescribeKey` on each replica key (inline
check); and `iam:CreateServiceLinkedRole` for `replication.dynamodb.amazonaws.com`
(`AWSServiceRoleForDynamoDBReplication`) on the first global table in the account.

## Validation placement and spec deviations

Terraform rejects a cycle between two variables' validations, so each cross-variable rule sits on
one variable, and the test's `expect_failures` names that variable:

| Rule | Variable that carries it |
| --- | --- |
| One type per attribute name across the table, GSI and LSI keys (V5); LSIs only with a table sort key (V11) | `key` |
| GSI and LSI names unique (V9); at most 100 projected attributes over GSIs and LSIs (V10); GSI units per capacity mode (V8) | `global_secondary_indexes` |
| `gsi_names` are GSIs of this table (V15) | `contributor_insights` |
| Alarm keys valid for the capacity mode (V18) | `alarms` |
| Replicas need the stream with `NEW_AND_OLD_IMAGES` (V21) and on-demand capacity (V22) | `replicas` |
| No replica in the table's Region (L7), replica key partition (L8) | `data.aws_kms_key.replica` preconditions (they need the provider's Region and partition, and run before the cross-Region key read) |

Deviations from the discovery spec, each recorded in the spec:

- `kinesis_stream_arn` became `kinesis = { enabled, stream_arn }`: a `count` driven by an ARN that is
  unknown at plan (a stream created in the same stack) fails with "Invalid count argument". The
  `dynamodb-key` composition plans with a same-stack stream.
- `ttl.enabled` (default `true`) was added: AWS needs the attribute name to disable TTL.
- Two validations were added: GSI and LSI names are unique, and `contributor_insights.gsi_names`
  may not contain `table` (the key of the table-level insights entry).
- The policy and `index_arns` use the naming-formula table ARN, so they are known at plan; a table
  postcondition checks it against the ARN AWS returns (tested at apply).
- Partition tests are split: a non-AWS partition (`arn:gcp:...`) fails the input patterns (V4,
  V16); an `aws-cn` ARN passes them and fails the partition checks (L2, L6).
- Cross-account test values use account `000000000000` instead of the spec's former cross-account value.

Standard deviations for `replicas`, each forced by AWS or the provider:

- **Standard 03 section 3.3 (one key).** A KMS key serves one Region, so each replica takes its own
  required key ARN (`replicas[*].kms_key_arn`) instead of `kms_key_arn`. Each replica key gets the
  full inline key check; no key is created.
- **Standard 06 (Region and providers).** The replica Regions are map keys sent to `UpdateTable` by
  the table in its own Region; no provider alias is declared, because one `aws.replica` alias
  cannot serve a map of Regions. The replica key check reads each key with the data source's
  `region` argument (`data.aws_kms_key.replica`); there is no `region` variable and no `provider`
  block.
- **Standard 12 (tags on every resource).** Replicas take the table's full tag set
  (`propagate_tags = true`, fixed), so the governance tags, `tags` and the stack's `default_tags`
  reach every replica, within the same tag count as the table. Per-replica tags are not offered:
  the inline `replica` block has no `tags` argument, and `aws_dynamodb_tag` on a replica conflicts
  with `propagate_tags` (the provider rewrites the replica's tags to the table's whenever the
  table's tags change).

## Global tables (replicas)

`replicas` turns the table into a global table, version 2019.11.21, with multi-Region eventual
consistency (MREC). Each key is a Region; the table in the provider's Region is the replica the
module manages, and the others are created, updated and deleted through it.

| Requirement (AWS) | How the module meets it |
| --- | --- |
| Same table name and primary key schema in every Region | One table resource; replicas keep its name, keys, GSIs and capacity mode |
| Streams on with new and old images (the tutorial and the provider examples; MREC replicates through Streams, which cannot be turned off on a replica) | V21 |
| Provisioned global tables need write auto scaling | V22 rejects `provisioned` with replicas (the module has no autoscaling) |
| Every replica uses the same key type | V23 to V25, L8 and the replica key check: a customer managed key in each Region |
| Deletion protection and PITR are not synchronized; enable deletion protection on each replica | `deletion_protection` and `point_in_time_recovery` per replica, both `true` by default |
| Tags are not synchronized | `propagate_tags = true` on every replica |

Synchronized by AWS (set once on the table): capacity mode, write capacity, key schema, GSIs, SSE
type, warm throughput, on-demand maximum write throughput, TTL (MREC), table class (a replica
override exists in the API but not in the provider's inline block, so replicas use the table's
class). Not synchronized and set only on the table in the provider's Region: the resource-based
policy (`reader_role_arns`, `writer_role_arns`), Contributor Insights, the Kinesis destination and
the alarms. Callers in replica Regions use identity policies on `replica_arns`.

Each replica has its own stream (`replica_stream_arns`). Stream records differ between replicas
(MREC can combine rapid changes to one item). Store the originating Region in an item attribute if
a consumer must process only local writes.

## Capacity and autoscaling

Defaults: on-demand (`PAY_PER_REQUEST`) with no maximum. `capacity.mode = "provisioned"` writes
fixed `read_units` and `write_units` for the table, and every GSI states its own units (a GSI does
not inherit the table's). Terraform owns these numbers.

**Autoscaling is not in this release.** `management/auto-scaling` does not exist yet, so the module
has no `autoscaling` input. Do not attach Application Auto Scaling to this table outside the
module: the next apply resets the capacity (the provider recommends `ignore_changes` on
`read_capacity` and `write_capacity` once a scaling policy exists, and a module cannot make
`lifecycle` conditional). Use on-demand mode if load varies.

The contract stays additive. When `management/auto-scaling` is validated, a later minor release
adds, without changing existing callers:

1. A variable `autoscaling` (default `null`) with `table_read` and `table_write`
   (`{ min, max, target_utilization }`), applied through `module "autoscaling"` with
   `resource_id = "table/<name>"`, `scalable_dimension = "dynamodb:table:ReadCapacityUnits"` or
   `"dynamodb:table:WriteCapacityUnits"` and `service_namespace = "dynamodb"`.
2. Validations: `autoscaling` needs `capacity.mode = "provisioned"`; `min <= max`;
   `read_units` and `write_units` become the initial values.
3. A file `autoscaling.tf` and outputs `autoscaling_target_ids` and `autoscaling_policy_arns`
   (empty maps when `autoscaling` is null).
4. A second table address `aws_dynamodb_table.autoscaled` (same arguments, `ignore_changes =
   [read_capacity, write_capacity]`), with `this` guarded by `count`. Existing callers keep
   `this`; a caller who turns autoscaling on for an existing table runs `terraform state mv`
   (documented in that release's migration notes; no `moved` block, standard 05) or accepts
   recreation.
5. Index-level targets (`dynamodb:index:*`) stay rejected until the standalone GSI resource is no
   longer experimental: inline GSI capacity cannot be partly ignored.

## Alarms

Off by default (`alarms.create = false`). Created through `observability/cloudwatch/alarm`, named
`<application>-<environment>-<name>-<key>`. All alarms: namespace `AWS/DynamoDB`, dimension
`TableName`, period 300 seconds, 3 of 3 datapoints, `GreaterThanOrEqualToThreshold`,
`treat_missing_data = "notBreaching"`. Default thresholds are design choices; AWS gives none.
`thresholds` overrides by key; `disabled` skips keys; unknown keys and keys that do not exist for
the capacity mode fail at plan. Renaming a key is a breaking change. A `check` warns when
`create = true` and `sns_topic_arn` is null.

| Key | Metric (statistic) | Default threshold | Present when | Action in the description |
| --- | --- | --- | --- | --- |
| `read_provisioned_throttle` | `ReadProvisionedThroughputThrottleEvents` (Sum) | `>= 1` | `capacity.mode = "provisioned"` | Raise read units |
| `write_provisioned_throttle` | `WriteProvisionedThroughputThrottleEvents` (Sum) | `>= 1` | provisioned | Raise write units |
| `read_max_on_demand_throttle` | `ReadMaxOnDemandThroughputThrottleEvents` (Sum) | `>= 1` | on-demand with `on_demand_max_read_units` 1 or more | Raise the maximum or reduce load |
| `write_max_on_demand_throttle` | `WriteMaxOnDemandThroughputThrottleEvents` (Sum) | `>= 1` | on-demand with `on_demand_max_write_units` 1 or more | Same, writes |
| `read_key_range_throttle` | `ReadKeyRangeThroughputThrottleEvents` (Sum) | `>= 1` | Always | Find the hot key (Contributor Insights) and spread access |
| `write_key_range_throttle` | `WriteKeyRangeThroughputThrottleEvents` (Sum) | `>= 1` | Always | Same, writes |
| `read_capacity_utilization` | Metric math `m1 / (m2 * 300) * 100`: `ConsumedReadCapacityUnits` (Sum) over `ProvisionedReadCapacityUnits` (Average) | `>= 80` percent | provisioned | Raise read units before throttling |
| `write_capacity_utilization` | Same with write metrics | `>= 80` percent | provisioned | Raise write units |

Not alarmed: `SystemErrors` and `ThrottledRequests` (published with an `Operation` dimension, so a
`TableName`-only alarm stays INSUFFICIENT_DATA); `UserErrors` (account and Region wide); account
limit throttles and `AccountProvisioned*` (a Service Quotas matter); the Kinesis destination
metrics (their `DelegatedOperation` value is unconfirmed, spec O15; keys reserved for a later
release); per-index alarms (additive later).

## Backup and recovery

- **Native PITR, always on** (`point_in_time_recovery.enabled = true`), window
  `table.pitr_recovery_days` (1 to 35, default 35). PITR is billed by table and LSI size, not by
  the window. Newly enabled PITR can take about 10 minutes.
- **No AWS Backup vault.** Native recovery satisfies standard 03 section 3.2, so there is no
  `backup` input and no `backup_plan_arn` output. A caller who wants long-term or cross-Region
  copies runs `storage/backup` with a selection on this module's `arn`.
- **Restore procedure.** A restore always creates a new table. (1) Restore to a new name with the
  console or `aws dynamodb restore-table-to-point-in-time`, choosing the same customer managed key
  (`kms_key_arn`). (2) Verify item counts and samples. (3) Point consumers at the restored table.
  (4) Bring it under Terraform: `terraform import` it into a module instance whose name renders to
  the restored table name, or copy the data back into the module's table. Restored tables keep
  encryption but lose tags, the resource policy, TTL, streams and alarms; the module re-applies
  them. Deleting a table with PITR on leaves a system backup `<table>$DeletedTableBackup` for 35
  days. Schedule a restore test (standard 08 section 8.5).
- On-demand backups use the key at backup time; an old backup needs the old key enabled.
- **Replicas.** Each replica has its own PITR (`replicas[*].point_in_time_recovery`, default on,
  35-day window; the provider's inline block has no window setting). A restore from any replica
  creates a new single-Region table in that Region; choose that Region's key. A replica is not a
  backup: deletes and overwrites replicate to every Region.

## Known caveats and recreation risks

- **Identity (R1).** `application`, `environment`, `name`, `key` and every LSI are ForceNew:
  changing them replaces the table and its data. Deletion protection (on by default) makes the
  replacement fail safely. A rename is a data migration, not an edit.
- **Index names (R2)** are `for_each` keys: renaming a GSI drops and rebuilds it (a backfill).
- **Destroy (R6).** Set `table.deletion_protection = false`, apply, then destroy.
- **Stream (R7).** Turning the stream off and on gives a new `stream_arn`; Lambda event-source
  mappings on it are replaced. The view type of a live stream cannot be edited in place: turn the
  stream off, apply, change the view type and turn it on.
- **TTL.** AWS needs the attribute name to disable TTL. Keep `ttl.attribute_name` and set
  `ttl.enabled = false`; setting `attribute_name = null` on a table with TTL on fails at apply.
- **Capacity switches (R16).** Provisioned to on-demand is allowed at most 4 times per rolling 24
  hours; provisioned decreases are rate-limited per day. Not checked at plan.
- **Warm throughput (R18).** Leave `warm_*` null unless raising; it cannot be decreased and setting
  the default values causes a perpetual diff.
- **LSI without a sort key (O9).** An LSI needs a table sort key. A `key` validation fails at plan
  when `local_secondary_indexes` is set and `key.range` is null (V11).
- **Resource policy (R10, R11).** A role created in the same apply can fail with an invalid
  principal error; re-run. A role deleted and recreated with the same name is a different
  principal: re-apply the module.
- **Replicas not in `replicas`.** The module owns the table's replica set. Replicas added outside
  the module (console, CLI or `aws_dynamodb_table_replica`) are removed on the next apply; add them
  to `replicas` instead. Removing a key from `replicas` deletes that replica and its data in that
  Region (its deletion protection must be off first).
- **Replica key change.** Changing `replicas["<region>"].kms_key_arn` deletes and recreates that
  replica; the data is copied again from the other replicas. Plan for the copy time and cost.
- **Stream with replicas.** With replicas the stream cannot be turned off or its view type changed
  (V21). To change the view type, remove all replicas first.
- **Destroy with replicas.** Set `deletion_protection = false` on the table and on every replica,
  apply, then destroy. The provider deletes the replicas before the table.
- **Disabling a replica Region.** AWS converts the replica in a disabled Region to a single-Region
  table after 20 hours.

## Cost

PITR (always on), on-demand requests or provisioned units, warm throughput (charged when raised),
GSI storage and writes, Contributor Insights (per rule and event), the Kinesis destination (change
data capture units plus the stream) and alarms all bill. Each replica bills its storage,
replicated writes, PITR and stream in its Region, plus cross-Region data transfer. Defaults:
on-demand, PITR 35 days, no insights, no Kinesis destination, no warm throughput, no alarms, no
replicas.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/ServiceQuotas.html>.

| Quota | Value |
| --- | --- |
| Table and index names | 3 to 255 characters (index names checked, V9; the rendered table name always fits, V2) |
| GSIs per table | 20 (adjustable; not checked) |
| LSIs per table | 5 (fixed; checked, V11) |
| Projected non-key attributes | 100 summed over all indexes (checked, V10) |
| Resource-based policy size | 20 KB (checked, L3) |
| Tags per resource | 50; the module caps caller tags at 42 so the total is 46 with governance tags (checked, V3) |
| Table read and write throughput per account | Service Quotas; not checked |
| Provisioned to on-demand switches | 4 per rolling 24 hours; not checked |
| Kinesis destinations per table | 1 (L5; the module writes one) |
| Global table replica Regions | Any Region where DynamoDB is available, within the table's partition (Region format V19, partition of the key L8; whether a Region is enabled is checked when its key is read) |
