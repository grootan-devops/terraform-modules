# AWS Neptune Module

Creates one encrypted Amazon Neptune DB cluster with a writer and `ha.reader_count` readers, Neptune
Serverless (`db.serverless`) by default or a provisioned instance class. It builds the Neptune subnet
group from caller-owned subnets, a cluster parameter group that turns on audit logging, one
KMS-encrypted log group per exported log type, and optional alarms. It is the graph database that
applications reach through `endpoint`, `reader_endpoint` and the IAM policies in
`consumer_policy_json`. Neptune Analytics (`aws_neptunegraph_*`) is a different service and is not
covered.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_neptune_cluster.this` (encrypted with `kms_key_arn`, `storage_type = "standard"`, serverless scaling when `db.serverless`) | `neptune.tf` | Always |
| `aws_neptune_cluster_instance.this["i1".."iN"]` (`i1` writer, tier 0; readers round-robin over the sorted subnet AZs at create; `availability_zone` in `ignore_changes`) | `instance.tf` | Always; `1 + ha.reader_count` instances |
| `aws_neptune_subnet_group.this` | `subnet_group.tf` | Always |
| `aws_neptune_cluster_parameter_group.this` (`neptune_enable_audit_log = 1`, `neptune_enable_slow_query_log`, `parameters`; `create_before_destroy`) | `parameter_group.tf` | Always |
| `module.log_group[<type>]` (`observability/cloudwatch/log-group`, `/aws/neptune/<cluster_identifier>/<type>`) | `log_group.tf` | One per `logging.exports` entry; created before the cluster exports to it |
| `module.alarms[0]` (`observability/cloudwatch/alarm`) | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, policy ARNs) |
| `data.aws_neptune_engine_version.this` | `data.tf` | Always (version exists, log export support, parameter group family) |
| `data.aws_neptune_orderable_db_instance.this[0]` | `data.tf` | Provisioned classes only (IAM auth and storage encryption support) |
| `data.aws_subnet.this[<label>]`, `data.aws_security_group.this[<index>]` | `data.tf` | Always (late network checks) |

There is no top-level `create`. The cluster, its instances, the subnet group and the parameter group
are always created. Optional parts have their own switch (`alarms.create`) or are empty collections
(`associated_roles`, `parameters`, `logging.exports = []`).

**Owned and referenced resources.** Owned: everything above. Referenced (inputs, never created): the
KMS key, the subnets and security groups (`network`), the alarm SNS topic and the associated IAM
roles. The module creates no KMS key, VPC, subnet, security group, IAM role, global cluster, custom
endpoint, event subscription, instance parameter group, snapshot, or AWS Backup plan or vault.

**Not managed (account-wide or Region-wide).** The RDS service-linked role, default parameter groups,
Region quotas and AWS Backup settings. No global database or cross-Region resource.

**Out of scope.** Neptune Analytics, global clusters, snapshot restore and replication sources,
I/O-Optimized storage (`iopt1`, a paid tier), dual-stack networking, public endpoints, custom
endpoints, event subscriptions, an instance-level parameter group, and mixed serverless and
provisioned instances (all instances share `capacity.instance_class`).

**Design decisions and sources.**

| Decision | Source |
| --- | --- |
| Serverless is the default class; it needs engine 1.2.0.1 or later; 1 to 128 NCUs, maximum at least 2.5 | [Neptune Serverless](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-serverless.html), [capacity scaling](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-serverless-capacity-scaling.html) |
| Writer `i1` and readers in different AZs; `multi_az = true` needs a reader | [Neptune DB clusters](https://docs.aws.amazon.com/neptune/latest/userguide/feature-overview-db-clusters.html), [failover](https://docs.aws.amazon.com/neptune/latest/userguide/feature-overview-failover.html) |
| A subnet group needs subnets in at least two AZs | [Neptune limits](https://docs.aws.amazon.com/neptune/latest/userguide/limits.html) |
| Log groups created before the cluster with key and retention (Neptune otherwise creates them with Never Expire) | [Publishing Neptune logs to CloudWatch Logs](https://docs.aws.amazon.com/neptune/latest/userguide/cloudwatch-logs.html) |
| Audit logging is a static cluster parameter; default groups cannot be changed | [Neptune parameters](https://docs.aws.amazon.com/neptune/latest/userguide/parameters.html), [audit logs](https://docs.aws.amazon.com/neptune/latest/userguide/auditing.html) |
| Parameter group family `neptune1` before 1.2.0.0, `neptune1.<minor>` after; read from the engine lookup | [Parameter groups](https://docs.aws.amazon.com/neptune/latest/userguide/parameter-groups.html) |
| One key encrypts storage, backups, snapshots and replicas | [Encrypting Neptune resources](https://docs.aws.amazon.com/neptune/latest/userguide/encrypt.html) |
| TLS 1.2 or later is always required by Neptune | [Encrypting connections](https://docs.aws.amazon.com/neptune/latest/userguide/security-ssl.html) |
| IAM database authentication and `neptune-db` data actions | [IAM auth](https://docs.aws.amazon.com/neptune/latest/userguide/iam-auth.html), [data-access policies](https://docs.aws.amazon.com/neptune/latest/userguide/iam-data-access-policies.html) |
| Native backups (continuous, PITR) | [Backing up and restoring](https://docs.aws.amazon.com/neptune/latest/userguide/backup-restore.html) |
| Metrics for alarms | [Neptune CloudWatch metrics](https://docs.aws.amazon.com/neptune/latest/userguide/cw-metrics.html) |
| Security best practices | [Neptune security best practices](https://docs.aws.amazon.com/neptune/latest/userguide/security-best-practices.html) |

### Security & Compliance Guardrails

- **Encryption at rest is mandatory.** `storage_encrypted = true` and `kms_key_arn` are fixed; each
  log group is encrypted with the same key. There is no AWS owned or AWS managed key path.
- **Inline key check** (`data.tf`, standard 03 section 3.3): the key must be enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT` and in the caller's account. Allowed `key_spec`:
  `SYMMETRIC_DEFAULT` only (the Neptune pages state no restriction; the symmetric default is chosen).
  `kms_key_arn` takes the key ARN only; key IDs and aliases are rejected. A multi-Region (`mrk-`) key
  is used as a single-Region key. The log-group child also checks that the key is in this Region.
- **Encryption in transit.** Neptune accepts only HTTPS with TLS 1.2 or later; there is no TLS input
  and nothing to turn off.
- **No public exposure.** Instances are created with `publicly_accessible = false`; there is no input
  to change it. The module takes caller-owned security groups in the subnets' VPC.
- **IAM.** IAM database authentication is on by default (the Neptune default is off). With IAM auth
  off, any client that the security groups allow has full data access, because Neptune has no
  username or password. `consumer_policy_json` grants `neptune-db` actions on
  `arn:<partition>:neptune-db:<region>:<account>:<cluster_resource_id>/*`. The `/*` is required by
  the Neptune data-plane resource format (cluster resource ID followed by a path) and is the only
  wildcard the module writes. No action wildcard is used. The module never attaches the policies.
- **No secrets.** Neptune has no master user or password; the module takes no secret input.
- **Deletion protection** is on by default and the final snapshot is taken by default.
- **No guardrails.** No SCP, RCP or deny statement is written.
- **Environment is a label.** No default changes with `environment`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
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
module "neptune" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application = "social"
  environment = "dev"
  name        = "graph"
  kms_key_arn = module.kms.arn

  network = {
    subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
    security_group_ids = [aws_security_group.graph.id]
  }

  database = { engine_version = "1.4.5.0" }
}
```

The minimal example takes six inputs, one more than the standard's three to five: `engine_version`
is required so AWS never picks a version for you. See `examples/minimal`.

### Complete Production Example

```hcl
module "neptune" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application = "social"
  environment = "prod"
  name        = "graph"
  kms_key_arn = module.kms.arn
  tags        = { CostCentre = "cc-1234" }

  network = {
    subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2", c = "subnet-0ccccccccccccccc3" }
    security_group_ids = [aws_security_group.graph.id]
  }

  database    = { engine_version = "1.4.5.0", port = 8182 }
  capacity    = { instance_class = "db.serverless", serverless = { min_capacity = 2.5, max_capacity = 64 } }
  ha          = { multi_az = true, reader_count = 2, reader_promotion_tier = 1 }
  backup      = { retention_days = 35, preferred_window = "02:00-03:00" }
  maintenance = { preferred_window = "sun:04:00-sun:05:00" }
  logging     = { exports = ["audit", "slowquery"], retention_in_days = 365 }

  parameters = {
    neptune_query_timeout            = "60000"
    neptune_slow_query_log_threshold = "2000"
  }

  associated_roles = {
    bulk_loader = "arn:aws:iam::111122223333:role/social-prod-graph-loader"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { cpu_utilization = 75 }
  }
}
```

A provisioned cluster sets `capacity = { instance_class = "db.r6g.large" }` and leaves `serverless`
null. See `examples/complete` for the full runnable file.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$` | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`; a label only | `string` | **Required** | Yes |
| `name` | Component name; same pattern; rendered name at most 236 characters | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN for the cluster and its log groups; ARN only | `string` | **Required** | Yes |
| `network` | `subnets` (label to subnet ID, at least 2, one VPC, at least two AZs) and `security_group_ids` (at least one, caller-owned, in the same VPC) | `object({...})` | **Required** | Yes |
| `database` | `engine_version` (required, `^1\.[0-9]+\.[0-9]+\.[0-9]+$`), `port` (`8182`, 1150 to 65535) | `object({...})` | **Required** | Yes |
| `tags` | Caller tags; at most 46; governance tags win | `map(string)` | `{}` | No |
| `capacity` | `instance_class` (`db.serverless`), `serverless` (`null`, meaning 1 to 16 NCUs with `db.serverless`; `min_capacity` 1 to 128, `max_capacity` 2.5 to 128) | `object({...})` | `{}` | No |
| `ha` | `multi_az` (`true`), `reader_count` (`1`, 0 to 15), `reader_promotion_tier` (`1`, 0 to 15) | `object({...})` | `{}` | No |
| `backup` | `retention_days` (`7`, 1 to 35), `preferred_window` (`null`), `copy_tags_to_snapshot` (`true`), `skip_final_snapshot` (`false`) | `object({...})` | `{}` | No |
| `protection` | `deletion_protection` (`true`) | `object({...})` | `{}` | No |
| `maintenance` | `preferred_window` (`null`), `auto_minor_version_upgrade` (`true`), `allow_major_version_upgrade` (`false`), `apply_immediately` (`false`) | `object({...})` | `{}` | No |
| `access` | `iam_database_authentication` (`true`) | `object({...})` | `{}` | No |
| `associated_roles` | Caller-owned IAM role ARNs by stable key (for example the S3 bulk loader) | `map(string)` | `{}` | No |
| `logging` | `exports` (`["audit"]`; subset of `audit`, `slowquery`), `retention_in_days` (`90`) | `object({...})` | `{}` | No |
| `parameters` | Extra cluster parameters; allowed `neptune_query_timeout`, `neptune_slow_query_log_threshold` (whole milliseconds) | `map(string)` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`) | `object({...})` | `{}` | No |

Plan-time checks, beyond the patterns above: `serverless` only with `db.serverless`; `db.serverless`
only with engine 1.2.0.1 or later; NCU bounds and `min_capacity <= max_capacity`; `multi_az` and
`reader_count` pairing; windows in `hh:mm-hh:mm` and `ddd:hh:mm-ddd:hh:mm` (lowercase days) of at
least 30 minutes; log retention from the log-group module's list; parameter allowlist and values;
unknown, negative or non-applicable alarm keys (`ncu_utilization` needs `db.serverless`,
`replica_lag` needs readers); tags (count, characters, `aws:` prefix, case duplicates and case variants
of governance keys). Late checks (data sources, at plan once IDs are known): the key check; subnets
in one VPC and at least two AZs (preconditions on the subnet group, because a data source
postcondition sees only its own instance); security groups in the subnets' VPC; the engine version
exists, supports log exports and can export each requested type; a provisioned class is orderable
with IAM auth (when on) and storage encryption. Not checked at plan: overlap of the backup and
maintenance windows, the security group count limit, the final snapshot name length, and quotas.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Cluster identifier | No |
| `arn` | Cluster ARN (use it to select the cluster in `storage/backup`) | No |
| `name` | Rendered name `<application>-<environment>-<name>` | No |
| `kms_key_arn` | The caller's key ARN, read back from the cluster; never null | No |
| `endpoint` | Writer (cluster) endpoint | No |
| `reader_endpoint` | Reader endpoint; with no readers it reaches the writer | No |
| `port` | Port | No |
| `cluster_resource_id` | Cluster resource ID used in `neptune-db` policy resources | No |
| `instance_ids` | Instance key (`i1` writer, `i2`.. readers) to identifier | No |
| `db_subnet_group_name` | Neptune subnet group name | No |
| `parameter_group_name` | Cluster parameter group name | No |
| `log_group_arns` | Exported log type to log group ARN; empty when nothing is exported | No |
| `alarm_arns` | Alarm key to ARN; empty when alarms are off | No |
| `consumer_policy_json` | `{ read, write }` identity policy JSON for the data plane; never attached by the module; `null` when IAM auth is off | No |

No `role_arn` (the module creates no role) and no `backup_plan_arn` (native backups, no plan).

## Naming

| Object | Name |
| --- | --- |
| Cluster identifier | `<application>-<environment>-<name>`; above 63 characters, the first 57 (trailing hyphens dropped) plus `-` and a 5-character MD5 of the full name |
| Instance identifier | `<rendered_name>-<key>` (`i1`..`iN`); above 63 characters, a prefix plus `-<hash>-<key>` (63 in total) |
| Subnet group | The cluster identifier |
| Cluster parameter group | `<cluster_identifier>-<family>`, the family with `.` turned into `-` (for example `-neptune1-4`) |
| Final snapshot | `<cluster_identifier>-final` |
| Log groups | `/aws/neptune/<cluster_identifier>/<type>` (fixed by AWS) |
| Alarms | `<rendered_name>-<key>` |

Tags: the four governance tags on every taggable resource; instances override only `Name`.

## Alarms

All alarms are off until `alarms.create = true`; `disabled` skips keys and `thresholds` overrides
defaults. Namespace `AWS/Neptune`, period 300 seconds, 3 evaluation periods, `treat_missing_data =
notBreaching`. Thresholds are module choices (AWS publishes none).

| Key | Metric | Statistic | Dimensions | Created when | Default threshold |
| --- | --- | --- | --- | --- | --- |
| `cpu_utilization` | `CPUUtilization` | Average | `DBClusterIdentifier`, `Role=WRITER` | Always | `>= 80` percent |
| `freeable_memory` | `FreeableMemory` | Minimum | `DBClusterIdentifier`, `Role=WRITER` | Always | `<= 268435456` bytes |
| `volume_bytes_left` | `VolumeBytesLeftTotal` | Minimum | `DBClusterIdentifier` | Always | `<= 10995116277760` bytes (10 TiB) |
| `replica_lag` | `ClusterReplicaLagMaximum` | Maximum | `DBClusterIdentifier` | `ha.reader_count >= 1` | `>= 1000` ms |
| `ncu_utilization` | `NCUUtilization` | Maximum | `DBClusterIdentifier` | `db.serverless` | `>= 90` percent |
| `main_request_queue` | `MainRequestQueuePendingRequests` | Sum | `DBClusterIdentifier` | Always | `>= 100` requests |

A key that does not apply to the cluster is rejected in `thresholds` and `disabled`. Each alarm's
description says what to do when it fires. The `Role` dimension per metric is confirmed by the
sandbox `list-metrics` step. The alarm topic policy must allow `cloudwatch.amazonaws.com` to publish
(see `integration/sns`).

## Caller key policy statements

The module never edits a key policy. Add these to the key you pass as `kms_key_arn` (account
`111122223333` as the example):

| # | Principal | Actions | Conditions |
| --- | --- | --- | --- |
| KP1 | The cluster creator: the Terraform apply role (`security/kms` `key_user_arns`, or an identity policy with root delegation) | `kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKey`, `kms:ReEncryptTo`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:CreateGrant`, `kms:ReEncryptFrom`, `kms:DescribeKey` | `kms:ViaService = rds.<region>.amazonaws.com`; optional `Bool kms:GrantIsForAWSResource = true` on `kms:CreateGrant`. The apply role also needs `kms:DescribeKey` without the `ViaService` condition for the inline key check |
| KP2 | `logs.<region>.amazonaws.com` (`security/kms` `service_principals`) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*` | `ArnLike kms:EncryptionContext:aws:logs:arn = arn:aws:logs:<region>:111122223333:log-group:/aws/neptune/<cluster_identifier>/*` |
| KP3 | Data-plane consumers (roles with `consumer_policy_json`) | None | Neptune decrypts on their behalf |

If alarms notify an SNS topic encrypted with
the same key, add `cloudwatch.amazonaws.com` with `kms:Decrypt` and `kms:GenerateDataKey` scoped by
`aws:SourceAccount`. Pre-created log groups encrypted with this key are assumed to receive Neptune
exports (spec open question 4); the sandbox run confirms it.

Key rules: changing `kms_key_arn` replaces the cluster (rotate key material instead); if Neptune
loses access to the key (disabled, deleted, or a grant revoked) the cluster becomes inaccessible and
can end terminal, recoverable only from a backup. Use key deletion protection in `security/kms`; no
alarm here can detect it.

## Backup and recovery

Native Neptune automated backups: continuous, point-in-time recovery to any second within
`backup.retention_days` (default 7, 1 to 35; backups cannot be turned off). On delete the module
takes the final snapshot `<cluster_identifier>-final` unless `backup.skip_final_snapshot = true`.
**Automated backups are deleted with the cluster** (Neptune has no retain option); only manual and
final snapshots survive. Backups and snapshots use the cluster key. No AWS Backup plan or vault is
created and no `backup_plan_arn` is exported; for longer retention or cross-Region copies, select the
cluster by its `arn` output in `storage/backup`.

Restore procedure: restore to a point in time (`aws neptune restore-db-cluster-to-point-in-time`) or
from the final snapshot (`aws neptune restore-db-cluster-from-snapshot`) into a new cluster
identifier with the same key, subnet group and security groups. A restored cluster has no instances
and uses default parameter groups: add instances, attach a parameter group with
`neptune_enable_audit_log = 1`, reboot, then point the application at the new endpoint, or import it
into a stack that calls this module with a new `name`. Schedule a restore test at least each quarter
and record the time it takes.

## Integration

| Consumer or producer | What to use |
| --- | --- |
| Applications (IAM auth) | Attach `consumer_policy_json.read` or `.write` to the application role; sign requests with SigV4 (`neptune-db`) to `endpoint` or `reader_endpoint` on `port` |
| S3 bulk loader | Pass the caller-owned role (trusts `rds.amazonaws.com`, reads the bucket) in `associated_roles`; the cluster needs an S3 gateway endpoint in its VPC |
| `network/vpc` | Pass private subnet IDs as `network.subnets`; create the Neptune security group in the stack |
| `integration/sns` | Pass its `arn` as `alarms.sns_topic_arn`; add the alarm ARNs as `publishers` |
| `storage/backup` | Select the cluster by `arn` for vault copies |

## Known caveats and recreation risks

- **Replaces the cluster (ForceNew):** `kms_key_arn`, `database.port`, the storage encryption flag
  (fixed), and `name`, `application` or `environment` (they form the cluster identifier and the
  subnet group name). Subnet ID changes update the subnet group in place. Deletion protection blocks
  a replacement until it is turned off in a prior apply. `CHANGELOG.md` records these.
- **Instances use stable keys `i1..iN`.** Lowering `ha.reader_count` removes the highest keys first.
  The module does not set the instance `engine_version` argument (the cluster owns the version).
- **Instance placement is fixed at create.** Each instance gets the AZ at index `n mod <AZ count>` of
  the sorted AZs of `network.subnets`; `availability_zone` is in `ignore_changes`, so subnet changes
  never move or replace an existing instance. To rebalance, replace one instance at a time
  (`terraform apply -replace='module.<name>.aws_neptune_cluster_instance.this["i2"]'`).
- **IAM authentication** changes restart the engine; change `access.iam_database_authentication` in
  a maintenance window.
- **Audit logging** is static: the module sets it in its own parameter group before any instance
  exists. `neptune_query_timeout` is also static; both apply at the next reboot. Slow-query
  parameters are dynamic and apply immediately.
- **`apply_immediately = false`** (default) can leave cluster and instance changes pending until
  the next maintenance window; the plan shows them as applied.
- **Engine upgrades:** a major upgrade needs `maintenance.allow_major_version_upgrade = true`; the
  parameter group is replaced create-before-destroy because its family and name change. With
  `auto_minor_version_upgrade = true`, AWS may move the engine ahead of `database.engine_version`;
  update the input to match.
- **Serverless to provisioned:** changing `capacity.instance_class` away from `db.serverless`
  removes the scaling block; plan it as a cluster change with instance replacements.
- **Final snapshot names** are fixed: recreating a cluster with the same name fails while the old
  `<cluster_identifier>-final` snapshot exists. Delete it or change `name`.
- **`terraform destroy`** fails while deletion protection is on.
- **Log groups** are created by the module before the cluster exports to them. Removing a type from
  `logging.exports` deletes its log group and data.

## Quotas and limits

[Neptune limits](https://docs.aws.amazon.com/neptune/latest/userguide/limits.html): a cluster has one
writer and up to 15 read replicas; the cluster volume grows to 128 TiB; a subnet group needs subnets
in at least two AZs (three recommended); DB clusters, instances and parameter groups count against
the shared RDS quotas of the account and Region (Service Quotas, `rds`). The number of IAM roles per
cluster and security groups per cluster are also limited. Quotas are not checked at plan.

## Deployer permissions

Derived from the provider calls (not yet checked against the Service Authorization Reference):
`rds:CreateDBCluster`, `rds:ModifyDBCluster`, `rds:DeleteDBCluster`, `rds:DescribeDBClusters`,
`rds:CreateDBInstance`, `rds:ModifyDBInstance`, `rds:DeleteDBInstance`, `rds:DescribeDBInstances`,
`rds:CreateDBSubnetGroup`, `rds:ModifyDBSubnetGroup`, `rds:DeleteDBSubnetGroup`,
`rds:DescribeDBSubnetGroups`, `rds:CreateDBClusterParameterGroup`,
`rds:ModifyDBClusterParameterGroup`, `rds:DeleteDBClusterParameterGroup`,
`rds:DescribeDBClusterParameterGroups`, `rds:DescribeDBClusterParameters`, `rds:AddRoleToDBCluster`,
`rds:RemoveRoleFromDBCluster`, `rds:DescribeDBEngineVersions`,
`rds:DescribeOrderableDBInstanceOptions`, `rds:AddTagsToResource`, `rds:RemoveTagsFromResource`,
`rds:ListTagsForResource`; `ec2:DescribeSubnets`, `ec2:DescribeSecurityGroups`; `kms:DescribeKey`
and the KP1 actions; `iam:PassRole` on each associated role; plus what
`observability/cloudwatch/log-group` and `observability/cloudwatch/alarm` list.

## Cost

Serverless bills per NCU-hour from `min_capacity`; each reader is a full instance (serverless readers
bill their own NCUs). Exported logs, alarms, backups beyond the free allowance and snapshots kept
after deletion are charged. The module never selects I/O-Optimized storage or a global database.
