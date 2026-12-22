# AWS Keyspaces Module

Creates one Amazon Keyspaces (for Apache Cassandra) keyspace in the provider's Region and any number
of tables in it, keyed by table name. Every table is on-demand, has point-in-time recovery on and is
encrypted with the caller's customer managed KMS key. Optional CloudWatch alarms per table. Outputs
reader and writer IAM policy JSON for the caller to attach to its own roles.

### Architecture & Managed Resources

| Resource | Owned | Created when |
| --- | --- | --- |
| `aws_keyspaces_keyspace.this` | Yes | Always. Name `<application>_<environment>_<name>`, `SINGLE_REGION` replication |
| `aws_keyspaces_table.this[<key>]` | Yes | One per `tables` entry. Table name = map key |
| `module.alarms[<table_key>]` (`observability/cloudwatch/alarm`) | Yes | `alarms.create = true`, one instance per table |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | Always (inline key check, standard 03 section 3.3) |
| `data.aws_partition.current`, `data.aws_region.current` | Read | Always (system keyspace ARN, ViaService suffix) |
| `data.aws_iam_policy_document.reader["this"]` / `.writer["this"]` | Read | `tables` is not empty |
| KMS key, key policy, grants | Referenced | Never created. Pass `kms_key_arn` |
| IAM roles | Referenced | Never created. Attach `reader_policy_json` / `writer_policy_json` to roles you build with `security/iam/role` |

Not in scope: provisioned capacity, auto scaling, multi-Region replication, client-side
timestamps, CDC streams, user-defined types, AWS Backup plans.

Encryption is set per table; the keyspace has no encryption argument. Fixed arguments:
`capacity_specification.throughput_mode = PAY_PER_REQUEST`,
`encryption_specification.type = CUSTOMER_MANAGED_KMS_KEY` with the checked key ARN,
`point_in_time_recovery.status = ENABLED`, `replication_specification.replication_strategy =
SINGLE_REGION`. The `region` and `timeouts` arguments are not used.

**Naming.** Keyspace names allow only letters, digits and underscores (at most 48 characters), so
the keyspace name is `<application>_<environment>_<name>` and `application` and `name` are
`^[a-z][a-z0-9_]*$`. The module does not truncate: a rendered name over 48 characters fails at plan.
The `Name` tag keeps the hyphenated form `<application>-<environment>-<name>` (standard 12), and
each table's `Name` tag is `<application>-<environment>-<name>-<table_key>`.

**High availability.** Keyspaces is Regional and stores three copies of each table across
Availability Zones; there is no AZ setting, so the module has no `ha` input. Multi-Region
replication is out of scope. The recovery path is PITR (below).

### Security & Compliance Guardrails

- **Encryption at rest** with the caller's customer managed key on every table, always. No AWS
  owned key fallback. The inline key check fails the plan unless the key is enabled, customer
  managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT` and in the caller's account. The module does not
  check that the key is in the provider's Region; use a key in the same Region as the tables.
- **Encryption in transit.** Keyspaces accepts only TLS connections (port 9142); there is no
  setting to turn TLS off.
- **No public exposure.** Keyspaces has no resource-based policy. Access is the IAM identity
  policy only; the module writes the policy JSON and attaches nothing.
- **Least privilege.** Readers get `cassandra:Select`; writers get `cassandra:Select` and
  `cassandra:Modify` (Modify on the module's tables only). KMS actions are explicit (no wildcards)
  and scoped with `kms:ViaService = cassandra.*.<dns suffix>`.
- **Wildcards AWS requires (standard 03 section 3.4).** The `Select` statement includes
  `arn:<partition>:cassandra:<region>:<account>:/keyspace/system*`: CQL drivers read the system
  keyspaces on every connection, and AWS documents this resource. The `kms:ViaService` value uses
  `cassandra.*` so the policy is not tied to one Region's endpoint name.
- **No guardrails** (no SCP, RCP or deny statements). No `permissions_boundary_arn`, because the
  module creates no role.
- **Logging.** Keyspaces has no service log the module can configure, so there is no log group and
  no `logging` input. Data-plane audit is CloudTrail data events for `AWS::Cassandra::Table`,
  configured on a trail the caller owns.
- **Backup (standard 03 section 3.2).** Native PITR is the control and is always on (35-day window,
  fixed by AWS). Keyspaces is not in the AWS Backup feature availability table, so the module
  creates no vault or plan.
- Security best practices:
  https://docs.aws.amazon.com/keyspaces/latest/devguide/best-practices-security.html

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3 (plan and mock tests only). The
module declares no `provider` block and no `region` input; the calling stack's provider sets the
Region. Child module: `observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "keyspaces" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "orders"
  kms_key_arn = var.kms_key_arn

  tables = {
    orders = {
      columns        = { order_id = "uuid", status = "text" }
      partition_keys = ["order_id"]
    }
  }
}
```

### Complete Production Example

```hcl
module "keyspaces" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  tags = { DataClass = "confidential" }

  tables = {
    orders = {
      columns = {
        customer_id = "uuid"
        order_time  = "timestamp"
        order_id    = "uuid"
        status      = "text"
        items       = "map<text, int>"
        customer    = "text"
      }
      partition_keys  = ["customer_id"]
      clustering_keys = [{ name = "order_time", order_by = "DESC" }, { name = "order_id" }]
      static_columns  = ["customer"]
      comment         = "Orders per customer, newest first"
    }
    sessions = {
      columns        = { session_id = "uuid", user_id = "uuid", data = "text" }
      partition_keys = ["session_id"]
      ttl            = { custom_enabled = true, default_seconds = 86400 }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { read_throttle_events = 50 }
  }
}

module "ingest_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "orders-ingest"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { keyspaces-write = module.keyspaces.writer_policy_json }
}
```

The full stack, with the key from `security/kms` and a reader role, is in `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the keyspace name and the `Application` tag. `^[a-z][a-z0-9_]*$`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the keyspace name `<application>_<environment>_<name>` (at most 48 characters in total). `^[a-z][a-z0-9_]*$`. ForceNew for the keyspace and all its tables. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (ARN only, no key ID or alias) in the caller's account. Encrypts every table. | `string` | **Required** | Yes |
| `tables` | Table name (`^[a-z][a-z0-9_]{0,47}$`) to `{ columns = map(string), partition_keys = list(string), clustering_keys = optional(list({ name, order_by = "ASC" }), []), static_columns = optional(set(string), []), comment = optional(string), ttl = optional({ custom_enabled = false, default_seconds = null }) }`. See [Tables](#tables). | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Keys in [Alarms](#alarms). Unknown keys fail. | `object({...})` | `{}` | No |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags; no `aws:` prefix. Governance tags win. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Keyspace name (the provider `id`). | No |
| `name` | Keyspace name `<application>_<environment>_<name>`. | No |
| `arn` | Keyspace ARN. | No |
| `kms_key_arn` | The caller's key, read back by the inline key check. Never null. | No |
| `table_arns` | Table key to table ARN; `{}` when `tables = {}`. | No |
| `reader_policy_json` | Identity policy JSON: `cassandra:Select` on the tables and `system*`, `kms:Decrypt` and `kms:DescribeKey` through Keyspaces. `null` when `tables = {}`. | No |
| `writer_policy_json` | Reader statements plus `cassandra:Modify` on the tables and `kms:Encrypt`, `ReEncryptFrom`, `ReEncryptTo`, `GenerateDataKey`, `GenerateDataKeyWithoutPlaintext` through Keyspaces. `null` when `tables = {}`. | No |
| `alarm_arns` | `<table_key>/<alarm_key>` to alarm ARN; `{}` when alarms are off. | No |

## Tables

- `columns`: column name (`^[0-9a-z_]{1,48}$`) to CQL type matching
  `^[0-9a-z]+(<[0-9a-z]+(, *[0-9a-z]+){0,1}>)?$` (for example `text`, `uuid`, `list<text>`,
  `map<text, int>`). Every partition, clustering and static column must be listed. Nested types
  such as `frozen<list<text>>` are rejected (the provider pattern).
- `partition_keys`: at least one column, in order.
- `clustering_keys`: `{ name, order_by }` in order; `order_by` is `ASC` (default) or `DESC`.
- `static_columns`: non-key columns shared by a partition; only on a table with a clustering key.
- `ttl.custom_enabled = true` turns on custom TTL for the table. **It cannot be turned off**:
  setting it back to `false` leaves TTL on in AWS (the provider sends no update) and every later
  plan shows a diff on `ttl`. Keep it `true` once applied. `ttl.default_seconds` (1 to 630720000) sets the
  table default TTL; it is independent of `custom_enabled`.

Plan-time checks (standard 08 section 8.9): table key, column name and type patterns; at least one
partition key; `order_by` values; every key and static column in `columns`; no static column that
is a key column; no duplicate key columns; static columns need a clustering key; `default_seconds`
range; the rendered keyspace name length. Each has a negative test in `tests/unit.tftest.hcl`.

## Caller key policy statements

The module creates no key policy. Create the key with `security/kms` and add these statements
(`security/kms` writes the account root statement, so roles that attach this module's policy JSON
can also use the key through IAM). `<via>` is `"StringLike": { "kms:ViaService": "cassandra.*.amazonaws.com" }`.

| Id | Principal | Actions | Condition |
| --- | --- | --- | --- |
| KP1 | The role that applies Terraform (creates and updates tables) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey`, `kms:CreateGrant` | `<via>` |
| KP2 | Writer roles (when not granted through IAM) | Same as KP1 | `<via>` |
| KP3 | Reader roles (when not granted through IAM) | `kms:Decrypt`, `kms:DescribeKey` | `<via>` |
| KP4 | Key administrators | `kms:Describe*`, `kms:Get*`, `kms:List*`, `kms:RevokeGrant` | None |

Optional: scope KP1 to KP3 further with `kms:EncryptionContext:aws:cassandra:keyspaceName`,
`kms:EncryptionContext:aws:cassandra:tableName` or `kms:EncryptionContext:aws:cassandra:subscriberId`.
No service principal statement is needed (none is in the AWS key policy example). Whether
`security/kms` `key_user_arns` can carry the `kms:ViaService` condition is an owner decision; until
then, `key_user_arns` grants KP1's actions without it.

IAM eventual consistency (standard 05): if the key policy names a role created in the same apply,
the first apply can fail with an invalid-principal error. Create the role first, or re-run the
apply.

## Integration

Keyspaces has no resource-based policy and the module takes no role inputs. Attach
`reader_policy_json` or `writer_policy_json` to roles you build (for example
`security/iam/role` `inline_policies`). The policy resources are the table ARNs AWS returns, so the
JSON is known after the tables exist.

## Alarms

Off by default. Namespace `AWS/Cassandra`, dimensions `Keyspace`, `TableName` and `Operation`.
Each alarm sums the metric over `Operation` in `SELECT`, `INSERT`, `UPDATE`, `DELETE` with metric
math (`SUM([...])`), statistic `Sum`, period 300 seconds, 1 evaluation period, missing data
`notBreaching`, comparison `>=`. Alarm names are
`<application>-<environment>-<name>-<table_key>-<alarm_key>`; `alarm_arns` keys are
`<table_key>/<alarm_key>`. `disabled` and `thresholds` take the alarm keys below and apply to
every table.

| Key | Metric | Default threshold | Action |
| --- | --- | --- | --- |
| `system_errors` | `SystemErrors` | `>= 1` | Retry with backoff; check AWS Health and open a support case if it persists |
| `read_throttle_events` | `ReadThrottleEvents` | `>= 10` | Ramp traffic gradually; spread reads across partition keys |
| `write_throttle_events` | `WriteThrottleEvents` | `>= 10` | Ramp traffic gradually; spread writes across partition keys |
| `storage_partition_throughput_exceeded` | `StoragePartitionThroughputCapacityExceeded` | `>= 10` | Redesign the partition key (hot partition) |

Metrics: https://docs.aws.amazon.com/keyspaces/latest/devguide/metrics-dimensions.html

## Backup and recovery

PITR is always on; AWS keeps continuous backups for 35 days. Restore procedure:

1. Restore to a **new** table name in the same keyspace (console, `aws keyspaces restore-table`,
   or CQL `RESTORE TABLE`), choosing a timestamp in the last 35 days.
2. Check the restored table: schema, row counts, encryption type and key, and PITR status.
3. Add the restored table to `tables` with the same schema and import it into
   `module.<name>.aws_keyspaces_table.this["<table_key>"]`; the module then enforces PITR and the key.
4. Point clients at the restored table, then remove the old entry.

Schedule a restore test per environment. Source:
https://docs.aws.amazon.com/keyspaces/latest/devguide/PointInTimeRecovery.html

## Known caveats and failure modes

| What fails | Effect | Operator action |
| --- | --- | --- |
| A column removed or a key column, `order_by` or static column changed | The table is **replaced** (data lost). A new table with the same name makes the old PITR backup unrestorable | Review every plan that touches `tables`; record it in `CHANGELOG.md`; restore to a new name before replacing |
| `application`, `environment` or `name` changed | The keyspace and every table are replaced | Do not rename; migrate data instead |
| `terraform destroy` or removing the module | Deletes the keyspace and all its tables | Blast radius is the whole keyspace; restore from PITR within 35 days |
| Key disabled or scheduled for deletion | Keyspaces makes the table inaccessible and deletes it after 7 days (a restorable backup is kept for 35 days) | Re-enable the key; the inline key check fails the next plan while the key is disabled |
| Key policy lacks KP1 | Table create or update fails with an access error | Add KP1 and re-apply |
| More than 4 key changes per table in 24 hours | AWS rejects the change | Wait 24 hours |
| Throttling | Alarms `read_throttle_events`, `write_throttle_events`, `storage_partition_throughput_exceeded` | See [Alarms](#alarms) |

## Quotas and limits

- 256 keyspaces and 256 tables per Region per account (adjustable). Not checked at plan.
- Keyspace and table names: at most 48 characters.
- Default TTL: 1 to 630720000 seconds.
- 50,000 grants per KMS key; 4 customer managed key changes per table per 24 hours.

Quotas: https://docs.aws.amazon.com/keyspaces/latest/devguide/quotas.html

## Sources

- Provider `hashicorp/aws` 6.75.0: `aws_keyspaces_keyspace`, `aws_keyspaces_table`,
  `internal/service/keyspaces`.
- Encryption at rest: https://docs.aws.amazon.com/keyspaces/latest/devguide/EncryptionAtRest.html
- Capacity modes: https://docs.aws.amazon.com/keyspaces/latest/devguide/ReadWriteCapacityMode.html
- TTL: https://docs.aws.amazon.com/keyspaces/latest/devguide/TTL.html
- IAM examples: https://docs.aws.amazon.com/keyspaces/latest/devguide/security_iam_id-based-policy-examples.html
- AWS Backup feature availability: https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html
