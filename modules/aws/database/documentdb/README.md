# AWS DocumentDB Module

Creates one encrypted, instance-based Amazon DocumentDB cluster (engine 5.0 or 8.0) with
`ha.instance_count` instances, its subnet group, a cluster parameter group that enforces TLS and sets
audit and profiler logging, a security group that admits only the caller's client security groups,
KMS-encrypted audit and profiler log groups, and optional alarms. The master password is passed
write-only and never stored in state. Applications reach the cluster through `endpoint`,
`reader_endpoint`, `port` and `security_group_id`.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_docdb_cluster.this` (`engine = "docdb"`, encrypted with `kms_key_arn`, `allow_major_version_upgrade = false`, `availability_zones` in `ignore_changes`) | `docdb.tf` | Always |
| `aws_docdb_cluster_instance.this["1".."N"]` | `instance.tf` | Always; `ha.instance_count` instances |
| `aws_docdb_subnet_group.this` | `subnet_group.tf` | Always |
| `aws_docdb_cluster_parameter_group.this` (`tls`, `audit_logs`, `profiler` plus `parameters`; `create_before_destroy`) | `parameter_group.tf` | Always |
| `aws_security_group.this` (no inline rules, no egress) and `aws_vpc_security_group_ingress_rule.this[<index>]` | `security_group.tf` | Always; one rule per `network.ingress_security_group_ids` entry |
| `module.log_group[<type>]` (`observability/cloudwatch/log-group`, `/aws/docdb/<cluster_identifier>/<type>`) | `log_group.tf` | One per `logging.exports` entry; created before the cluster |
| `module.alarms[0]` (`observability/cloudwatch/alarm`) | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check) |
| `data.aws_subnet.this[<index>]`, `data.aws_docdb_engine_version.this`, `data.aws_docdb_orderable_db_instance.this` | `data.tf` | Always (plan-time network, engine and class checks) |

There is no top-level `create`. The cluster, its instances, subnet group, parameter group and
security group are always created. Alarms have their own switch (`alarms.create`); log groups follow
`logging.exports`.

**Owned and referenced resources.** Owned: everything above. Referenced (inputs, never created): the
KMS key, the VPC and subnets, the client security groups, the alarm SNS topic and the snapshot to
restore. The module creates no KMS key, no IAM role, no Secrets Manager secret, no SNS topic, no AWS
Backup plan or vault, no event subscription and no global cluster.

**Service-linked role.** DocumentDB uses `AWSServiceRoleForRDS`, which AWS creates on first use if
it is absent. The module creates no role, so it takes no `permissions_boundary_arn`.

**Out of scope.** Elastic clusters (separate API, `AWS/DocDB-Elastic` metrics, no engine 8.0),
global clusters, Serverless (`db.serverless`), I/O-Optimized storage (`iopt1`) and NVMe-backed
`db.r6gd` classes, Performance Insights, event subscriptions and engines 3.6 and 4.0.

### Security & Compliance Guardrails

- **Encryption at rest** is mandatory: `storage_encrypted = true` with the caller's `kms_key_arn` on
  the cluster, which also covers instances, automated backups and snapshots. The log groups use the
  same key. The key is checked at plan (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, caller's account). Changing the key replaces the cluster.
- **Encryption in transit**: the `tls` cluster parameter is `tls1.2+` by default (`tls1.3+` or
  `enabled` allowed; `disabled` is rejected).
- **Network**: no public option. The module security group has no egress rule and admits TCP on
  `network.port` only from `network.ingress_security_group_ids`; no CIDR is accepted. The VPC default
  security group is never used.
- **Secrets**: `master_password` is an ephemeral, sensitive input sent through the write-only
  `master_password_wo`; it is not in plan or state. Bump `master_password_version` to rotate. No
  `master_user_secret` is output.
- **Logging**: the audit log (DDL events) is exported by default to a module log group with 365-day
  retention, encrypted with `kms_key_arn`. The log groups exist before the cluster, so DocumentDB
  never creates unencrypted, never-expiring groups.
- **Deletion**: deletion protection and a final snapshot are on by default.
- AWS references: [Security in Amazon DocumentDB](https://docs.aws.amazon.com/documentdb/latest/developerguide/security.html),
  [Encrypting data at rest](https://docs.aws.amazon.com/documentdb/latest/developerguide/encryption-at-rest.html),
  [Encrypting data in transit](https://docs.aws.amazon.com/documentdb/latest/developerguide/security.encryption.ssl.html),
  [Auditing events](https://docs.aws.amazon.com/documentdb/latest/developerguide/event-auditing.html),
  [Profiling operations](https://docs.aws.amazon.com/documentdb/latest/developerguide/profiling.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` (write-only `master_password_wo` with an ephemeral input) |
| hashicorp/aws | `>= 6.75.0` |

Validated with Terraform 1.16.0 and `hashicorp/aws` 6.75.0 (mock providers only; no sandbox run yet).
No provider block and no `region` input: the calling stack owns the provider and Region.

| Child module | Used for |
| --- | --- |
| `observability/cloudwatch/log-group` | One log group per exported type |
| `observability/cloudwatch/alarm` | Alarms |

## Usage Examples

### Minimal Working Example

```hcl
module "documentdb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application     = "orders"
  environment     = "dev"
  name            = "catalog"
  kms_key_arn     = module.kms.arn
  engine_version  = "5.0.0"
  master_username = "docdbadmin"
  master_password = var.master_password # ephemeral variable

  network = {
    vpc_id     = module.vpc.vpc_id
    subnet_ids = module.vpc.private_subnet_ids
  }
}
```

The minimal example takes eight inputs, more than the standard's three to five: `engine_version` is
required so AWS never picks a version, and DocumentDB needs a master user and a network. See
`examples/minimal`.

### Complete Production Example

```hcl
module "documentdb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "catalog"
  tags        = { DataClassification = "confidential" }
  kms_key_arn = module.kms.arn

  engine_version          = "8.0.0"
  instance_class          = "db.r6g.xlarge"
  master_username         = "docdbadmin"
  master_password         = var.master_password
  master_password_version = 1

  network = {
    vpc_id                     = module.vpc.vpc_id
    subnet_ids                 = module.vpc.private_subnet_ids
    ingress_security_group_ids = [module.app.security_group_id]
  }

  ha          = { instance_count = 3 }
  backup      = { retention_days = 35, preferred_window = "03:00-04:00" }
  maintenance = { preferred_window = "sun:05:00-sun:06:00" }
  tls         = "tls1.3+"
  logging     = { exports = ["audit", "profiler"], audit_events = "ddl,dml_write", retention_in_days = 731 }
  parameters  = { profiler_threshold_ms = "200" }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { cpu_utilization = 70 }
  }
}
```

See `examples/complete` for the full runnable file.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`, not `sg` | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`; a label only | `string` | **Required** | Yes |
| `name` | Component name; same pattern; rendered name at most 227 characters | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (`SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`) for the cluster and log groups; ARN only, key IDs and aliases rejected | `string` | **Required** | Yes |
| `engine_version` | Fully qualified `5.0.x` or `8.0.x` (`^(5\|8)\.0\.[0-9]+$`) | `string` | **Required** | Yes |
| `network` | `vpc_id`; `subnet_ids` (at least 2, one VPC, at least two AZs); `ingress_security_group_ids` (`[]`); `port` (`27017`, 1150 to 65535) | `object({...})` | **Required** | Yes |
| `tags` | Caller tags; at most 46; governance tags win | `map(string)` | `{}` | No |
| `instance_class` | Class of every instance; `^db\.[a-z0-9]+\.[a-z0-9]+$`, not `db.serverless`, not `db.r6gd.*`; must be offered in the subnet AZs | `string` | `"db.r6g.large"` | No |
| `master_username` | 1 to 63 letters and digits, first a letter; required unless `restore` is set | `string` | `null` | No |
| `master_password` | Ephemeral, sensitive; 8 to 100 printable ASCII characters without `/ " @` or space; required without `restore`, null with it | `string` | `null` | No |
| `master_password_version` | Whole number >= 1; bump to send a new password | `number` | `1` | No |
| `ha` | `instance_count` 1 to 16 (`3`) | `object({...})` | `{}` | No |
| `backup` | `retention_days` 1 to 35 (`7`); `preferred_window` `hh:mm-hh:mm` UTC, at least 30 minutes (`null`) | `object({...})` | `{}` | No |
| `deletion` | `protection` (`true`), `final_snapshot` (`true`) | `object({...})` | `{}` | No |
| `maintenance` | `preferred_window` `ddd:hh:mm-ddd:hh:mm` UTC, at least 30 minutes (`null`); `apply_immediately` (`false`) | `object({...})` | `{}` | No |
| `restore` | `snapshot_identifier`: snapshot name or cluster snapshot ARN | `object({...})` | `null` | No |
| `tls` | `enabled`, `tls1.2+` or `tls1.3+` | `string` | `"tls1.2+"` | No |
| `logging` | `exports` subset of `audit`, `profiler` (`["audit"]`); `audit_events` comma list of `ddl`, `dml_read`, `dml_write`, or `all`, or `none` (`"ddl"`); `retention_in_days` from the log-group list (`365`) | `object({...})` | `{}` | No |
| `parameters` | Extra cluster parameters, name to value, `pending-reboot`; `tls`, `audit_logs`, `profiler` rejected | `map(string)` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn`, `disabled`, `thresholds`; keys in [Alarms](#alarms) | `object({...})` | `{}` | No |

Cross-input rules checked at plan (standard 08 section 8.9): `audit` is exported exactly when
`audit_events` is not `none`; `master_username` and `master_password` are set when `restore` is
null and `master_password` is null when it is set; every subnet is in `network.vpc_id` and the
subnets span at least two AZs; `logging.exports` are exportable by the engine version; the instance
class is offered in enough subnet AZs.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Cluster identifier | No |
| `arn` | Cluster ARN (select it in `storage/backup`) | No |
| `name` | Rendered name `<application>-<environment>-<name>` | No |
| `endpoint` | Cluster (writer) endpoint; always the current primary | No |
| `reader_endpoint` | Reader endpoint over the replicas | No |
| `port` | Cluster port | No |
| `security_group_id` | Module security group | No |
| `instance_arns` | Map of instance number to instance ARN | No |
| `log_group_arns` | Map of exported log type to log group ARN; empty when nothing is exported | No |
| `kms_key_arn` | The caller's key ARN, read back from the cluster; never null | No |
| `alarm_arns` | Map of alarm key to alarm ARN; empty when alarms are off | No |

## Naming

| Object | Name |
| --- | --- |
| Cluster, subnet group | `<rendered>`; above 63 characters the first 57 (trailing hyphens dropped), `-`, and 5 characters of `md5(<rendered>)` |
| Instances | `<base>-<n>`, `n` = 1 to 16; `<base>` is `<rendered>`, or above 57 characters the first 51, `-`, and the same hash (at most 60 characters) |
| Parameter group | `<cluster_identifier>-docdb5-0` or `-docdb8-0` |
| Security group | `<rendered>`; ingress rules tagged `<rendered>-ingress-<index>` |
| Log groups | `/aws/docdb/<cluster_identifier>/audit`, `/profiler` (fixed by DocumentDB) |
| Final snapshot | `<cluster_identifier>-final` |
| Alarms | `<rendered>-<key>` for cluster alarms, `<rendered>-<key>_<n>` per instance |

## Alarms

Off by default (`alarms.create = false`). Namespace `AWS/DocDB`, period 300 seconds. Thresholds are
module choices; override them by key in `alarms.thresholds` and skip keys with `alarms.disabled`.

| Key | Scope | Metric | Default |
| --- | --- | --- | --- |
| `cpu_utilization` | Each instance (`DBInstanceIdentifier`) | `CPUUtilization` Average | >= 80 percent, 3 of 3 periods |
| `freeable_memory` | Each instance | `FreeableMemory` Minimum | <= 268435456 bytes, 3 of 3 |
| `connections_used_percent` | Each instance | Metric math `100 * DatabaseConnections / DatabaseConnectionsLimit` (Maximum) | >= 80 percent, 3 of 3 |
| `free_local_storage` | Each instance | `FreeLocalStorage` Minimum | <= 5368709120 bytes, 3 of 3 |
| `low_mem_throttled` | Each instance | `LowMemNumOperationsThrottled` Sum | > 0, 1 period |
| `replica_lag` | Cluster (`DBClusterIdentifier`), only with `ha.instance_count > 1` | `DBClusterReplicaLagMaximum` Maximum | >= 1000 ms, 3 of 3 |
| `volume_bytes_used` | Cluster | `VolumeBytesUsed` Maximum, period 3600 | >= 112589990684262 bytes on 5.0 (80 percent of 128 TiB); >= 225179981368524 bytes on 8.0 (80 percent of 256 TiB) |

Instance alarms are keyed `<key>_<n>` in `alarm_arns`. Missing data is not breaching. The alarm topic
policy must allow `cloudwatch.amazonaws.com` to publish (see `integration/sns`). Each alarm
description says what to do when it fires.

## Caller key policy statements

The module never edits a key policy. Add these to the key you pass as `kms_key_arn` (account
`111122223333` as the example). Key spec `SYMMETRIC_DEFAULT`, usage `ENCRYPT_DECRYPT` only.

| # | Principal | Actions | Conditions |
| --- | --- | --- | --- |
| KP1 | The Terraform deploy role (`security/kms` `key_user_arns`) | `kms:CreateGrant`, `kms:DescribeKey` | `kms:ViaService = rds.<region>.amazonaws.com` (DocumentDB uses the RDS management API; taken from the RDS page by analogy, unverified until the sandbox run) |
| KP2 | `logs.<region>.amazonaws.com` (`security/kms` `service_principals`), one statement per exported type | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*` | `ArnEquals kms:EncryptionContext:aws:logs:arn` = `arn:aws:logs:<region>:111122223333:log-group:/aws/docdb/<cluster_identifier>/audit` (and `/profiler`) |

The one key covers the cluster, instances, backups, snapshots and logs, and cannot be changed later
(a change replaces the cluster). If the key is disabled or scheduled for deletion, the cluster
becomes inaccessible and, after 7 days, cannot be recovered. The inline check blocks a disabled key
at plan; use deletion protection on the key in `security/kms`. No alarm here can detect key loss.

## Backup and recovery

Native DocumentDB automated backups (standard 03 section 3.2): continuous, point-in-time recovery to
any second within `backup.retention_days` (default 7, 1 to 35). On delete the module takes the final
snapshot `<cluster_identifier>-final`. Backups and snapshots use the cluster key. No AWS Backup plan
or vault is created and no `backup_plan_arn` is output; cross-Region copies and longer retention come
from `storage/backup` selecting this cluster by `arn`.

**Restore.** Point-in-time: `aws docdb restore-db-cluster-to-point-in-time` into a new identifier,
then import or call the module with a new `name`. From a snapshot: set
`restore = { snapshot_identifier = "<snapshot>" }` with `master_password = null` and, optionally, the
snapshot's `master_username`. The restored cluster keeps the snapshot's master user and password. To
change the password afterwards, set `restore = null`, pass the snapshot's `master_username` and a new
`master_password` (the provider ignores the removed `snapshot_identifier`; a different username
replaces the cluster). Schedule a restore test at least each quarter.

## Integration

| Consumer | What to use |
| --- | --- |
| Application tasks, functions or hosts | Put their security group in `network.ingress_security_group_ids`; connect to `endpoint` (writes) or `reader_endpoint` (reads) on `port` with TLS and the AWS CA bundle |
| Credentials | Keep the master password in `security/secrets-manager` under the same key and pass it as the ephemeral `master_password`; the module output carries no secret |
| `storage/backup` | Select the cluster by `arn` |

## Known caveats and recreation risks

- `engine_version`, `master_username`, `network.port`, `kms_key_arn`, the subnet group and
  `restore.snapshot_identifier` (when set) are replace-on-change. An engine version change is an
  outage; a major version change (5.0 to 8.0) is not supported in place because
  `allow_major_version_upgrade` is fixed `false`.
- The final snapshot name is fixed: destroying a second cluster with the same name fails while
  `<cluster_identifier>-final` exists. Delete or rename the old snapshot first.
- With deletion protection on, `terraform destroy` fails until an apply sets
  `deletion.protection = false`.
- Removing an entry from the middle of `network.ingress_security_group_ids` replaces the ingress
  rules after it (the rules are keyed by list position so unknown group IDs still plan); clients
  can lose access for seconds.
- Parameters use `pending-reboot`: changes to `tls` or `parameters` take effect after the instances
  reboot.
- DocumentDB places instances across the subnet group's AZs itself; the module sets no
  `availability_zone`.
- The KMS key's Region is not checked at plan (the standard's five checks); a key in another Region
  fails at apply.
- `backup.preferred_window` and `maintenance.preferred_window` must not overlap; AWS rejects an
  overlap at apply.

## Quotas and limits

Up to 16 instances per cluster (one primary, 15 replicas), 128 TiB cluster volume on 5.0 and 256 TiB on 8.0, connection and
cursor limits per instance class. See
[Amazon DocumentDB quotas and limits](https://docs.aws.amazon.com/documentdb/latest/developerguide/limits.html)
and [instance classes](https://docs.aws.amazon.com/documentdb/latest/developerguide/db-instance-classes.html).
Account quotas (clusters, instances, parameter groups, snapshots per Region) are not checked at plan.
