# AWS Aurora Module

Creates one encrypted Amazon Aurora cluster (`aurora-postgresql` by default, or `aurora-mysql` 8.x)
with a writer and `ha.reader_count` readers, Serverless v2 (`db.serverless`) by default or a
provisioned instance class. It builds the DB subnet group from caller-owned subnets, a cluster
parameter group that enforces TLS, one KMS-encrypted log group per exported log type, an Enhanced
Monitoring role, and optional alarms and role associations. The master password is managed by RDS
in Secrets Manager (default) or passed write-only. Optionally it makes the cluster the primary of an
Aurora global database (created by the module or an existing one) and adds read-only secondary
clusters in up to 10 other Regions. It is the relational database other modules and applications
reach through `endpoint`, `reader_endpoint`, `global_endpoint`, `regional_endpoints`,
`master_user_secret_arn` and `consumer_policy_json`.

### Architecture & Managed Resources

![database/rds/aurora architecture: caller inputs, owned resources per Region, outputs](docs/architecture.svg)

| Resource | File | Created when |
| --- | --- | --- |
| `aws_rds_cluster.this` (`engine_mode = "provisioned"`, encrypted with `kms_key_arn`, Serverless v2 scaling when `db.serverless`) | `aurora.tf` | Always |
| `aws_rds_cluster_instance.this["i1".."iN"]` (`i1` writer, tier 0; readers round-robin over the sorted subnet AZs at create; `availability_zone` in `ignore_changes`) | `aurora.tf` | Always; `1 + ha.reader_count` instances |
| `aws_db_subnet_group.this` | `subnet_group.tf` | Always |
| `aws_rds_cluster_parameter_group.this` (TLS parameters plus `parameters`, `create_before_destroy`) | `parameter_group.tf` | Always |
| `aws_rds_cluster_role_association.this[<key>]` | `role_association.tf` | One per `associated_roles` entry |
| `module.monitoring_role[0]` (`security/iam/role`, trusts `monitoring.rds.amazonaws.com`, `AmazonRDSEnhancedMonitoringRole`) | `iam.tf` | `monitoring.enhanced.enabled = true` (default) |
| `module.log_group[<type>]` (`observability/cloudwatch/log-group`, `/aws/rds/cluster/<cluster_identifier>/<type>`) | `log_group.tf` | One per exported log type; created before the cluster exports to it |
| `module.alarms[0]` (`observability/cloudwatch/alarm`) | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, ARNs) |
| `data.aws_rds_engine_version.this` | `data.tf` | Always (version prefix, parameter group family, exportable log types, global support) |
| `data.aws_subnet.this[<label>]`, `data.aws_security_group.this[<index>]` | `data.tf` | Always (late network checks) |
| `aws_rds_global_cluster.this[0]` (`<rendered_name>-global`, `source_db_cluster_identifier` = the primary, `force_destroy = true`, deletion protection from `protection`) | `global_cluster.tf` | `global.cluster = "create"` |
| `data.aws_rds_global_cluster.this[0]` (engine, version, encryption and per-Region member checks), `check.global_primary` (warning) | `data.tf` | `global.cluster = "existing"` |
| `aws_rds_cluster.secondary[<region>]` (read-only, joins the global cluster, `source_region` = the primary's Region, encrypted with the secondary's `kms_key_arn`) | `secondary.tf` | One per `global.secondaries` entry |
| `aws_rds_cluster_instance.secondary["<region>/i1".."iN"]` | `secondary.tf` | `instance_count` per secondary (0 = headless) |
| `aws_db_subnet_group.secondary[<region>]`, `aws_rds_cluster_parameter_group.secondary[<region>]` (same family, TLS parameters and `parameters` as the primary) | `secondary.tf` | One per secondary |
| `aws_cloudwatch_log_group.secondary["<region>/<type>"]` (secondary key, `logging.retention_in_days`, `STANDARD`) | `secondary.tf` | One per secondary and exported log type |
| `data.aws_caller_identity.secondary[0]`, `data.aws_kms_key.secondary[<region>]`, `data.aws_rds_engine_version.secondary[<region>]`, `data.aws_subnet.secondary[...]`, `data.aws_security_group.secondary[...]` (through `aws.secondary`) | `data.tf` | With secondaries (same account, inline key check, version and network checks per Region) |

There is no top-level `create`. The cluster, its instances, the subnet group and the parameter group
are always created. Optional parts have their own switch (`monitoring.enhanced.enabled`,
`alarms.create`, `global.cluster`) or are empty collections (`associated_roles`,
`logging.exports = []`, `global.secondaries`).

**Owned and referenced resources.** Owned: everything above. Referenced (inputs, never created): the
KMS key, the subnets and security groups (`network`), the alarm SNS topic, the permissions boundary,
the associated IAM roles, an existing global cluster (`global.cluster = "existing"`), and the
secondary Regions' keys, subnets and security groups. The module creates no KMS key, no security
group, no Secrets Manager secret of its own, no SNS topic, no AWS Backup plan or vault, no RDS Proxy
and no Application Auto Scaling resource.

**Not managed (account-wide or Region-wide).** `aws_rds_certificate` (the Region default CA), the
`RDSOSMetrics` log group (account and Region level, 30-day default retention), the RDS and
Application Auto Scaling service-linked roles, AWS Backup opt-in and default Region encryption
settings. Cross-account resources are out of scope: every secondary is in the primary's account.

**Out of scope.** Multi-AZ DB clusters (`mysql`/`postgres` engines), Serverless v1, Limitless, parallel
query, backtrack, Kerberos, restore and import paths (`snapshot_identifier`,
`restore_to_point_in_time`, `s3_import`), custom endpoints, event subscriptions, zero-ETL, the Data
API, database activity streams, a separate instance parameter group, and mixed Serverless v2 and
provisioned instances (all instances share `capacity.instance_class`). For global databases: write
forwarding, the RPO setting (`rds.global_db_rpo`; set it through `parameters` if needed), headless
promotion, cross-account members, alarms and role associations in secondary Regions, and Aurora
Auto Scaling on secondaries (AWS does not support it).

**Design decisions and sources.**

| Decision | Source |
| --- | --- |
| Serverless v2 is the default class; Serverless v1 is not offered | [Aurora Serverless v2](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-serverless-v2.how-it-works.html) |
| Writer `i1` and readers in different AZs; `multi_az = true` needs a reader | [Aurora high availability](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Concepts.AuroraHighAvailability.html) |
| Instance AZ set at create, then in `ignore_changes`, so a new subnet never replaces an instance | Provider `aws_rds_cluster_instance` docs (`availability_zone` forces replacement) |
| Log groups created before the cluster, with CMK and retention | [Publishing Aurora logs to CloudWatch Logs](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/AuroraMySQL.Integrating.CloudWatch.html) |
| Managed master password in Secrets Manager with `kms_key_arn` | [Password management with Secrets Manager](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-secrets-manager.html) |
| Monitoring and Performance Insights set on the cluster | [Enhanced Monitoring](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/USER_Monitoring.OS.Enabling.html), [Performance Insights](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/USER_PerfInsights.html) |
| `database_insights_mode` is always set (`standard` unless `advanced` is asked for) | Provider `aws_rds_cluster` docs; the console defaults to Advanced, which costs more |
| One Region key for storage, backups, snapshots, PI and logs | [Encrypting Aurora resources](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Overview.Encryption.html) |
| Backups are native (continuous, PITR) | [Backing up and restoring Aurora](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Managing.Backups.html) |
| Global databases: up to 10 secondary Regions, one cluster per Region, Secrets Manager managed passwords not supported, no Aurora Auto Scaling on secondaries, auto minor upgrades have no effect on members | [Aurora global databases](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database.html) |
| Memory-optimized classes; cluster names unique across Regions (secondaries append the Region); primary readers at most 15 minus the number of secondaries; secondaries up to 16 instances | [Configuration requirements](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database.configuration.requirements.html) |
| Same engine and engine version in every Region; `source_region` = the primary's Region for an encrypted secondary | [Adding an AWS Region](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database-attaching.html) |
| Engine and version support per Region (checked by the engine lookup in each Region) | [Supported Regions and engines](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Concepts.Aurora_Fea_Regions_DB-eng.Feature.GlobalDatabase.html) |
| Switchover needs the same major and minor version (patch level depends on the engine); failover to a headless MySQL secondary needs an instance first | [Switchover and failover](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database-disaster-recovery.html) |
| Global upgrades run on the global cluster (`modify-global-cluster`); individual minor upgrades go secondaries first | [Upgrading a global database](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database-upgrade.html) |
| Global cluster from the existing primary (`source_db_cluster_identifier`, `force_destroy`), `ignore_changes` on `global_cluster_identifier`, `replication_source_identifier` and secondary `engine_version` | Provider `aws_rds_global_cluster` and `aws_rds_cluster` docs (6.75.0) |
| One `aws.secondary` provider for every secondary Region, each resource with its own `region` argument | Provider 6.x resource-level `region` argument; Terraform cannot pick a provider per `for_each` instance |
| Security best practices | [Security in Aurora](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/UsingWithRDS.html) |

### Security & Compliance Guardrails

- **Encryption at rest is mandatory.** `storage_encrypted = true`; `kms_key_id`,
  `master_user_secret_kms_key_id` and `performance_insights_kms_key_id` are all `kms_key_arn`; each
  log group is encrypted with it too. There is no AWS owned or AWS managed key path.
- **Inline key check** (`data.tf`): the key must be enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, in the caller's account, and in the caller's partition and Region. Each global
  secondary's `kms_key_arn` gets the same six checks in its own Region (through `aws.secondary`),
  and its ARN must name that Region and the account and partition of `kms_key_arn` at validation. Allowed
  `key_spec`: `SYMMETRIC_DEFAULT` only (AWS-integrated services use symmetric keys; the Aurora pages
  do not say so explicitly). `kms_key_arn` takes the key ARN only, because the provider requires an
  ARN for `kms_key_id` and `performance_insights_kms_key_id`; a multi-Region (`mrk-`) key is accepted
  and used as a single-Region key.
- **Encryption in transit is enforced.** aurora-postgresql: `rds.force_ssl = 1`. aurora-mysql:
  `require_secure_transport = ON` and `tls_version` from `access.tls_min_version` (`TLSv1.2` gives
  `TLSv1.2,TLSv1.3`; `TLSv1.3` gives `TLSv1.3`). These parameters cannot be overridden through
  `parameters`. On aurora-postgresql only `TLSv1.2` is accepted until `ssl_min_protocol_version` is
  confirmed in the sandbox.
- **No public exposure.** Instances are created with `publicly_accessible = false`; there is no input
  to change it. The module takes caller-owned security groups and rejects the VPC default group.
- **Secrets.** No plain `master_password`. `master_password_wo` is an ephemeral, sensitive input sent
  as a write-only argument and never stored in plan or state; rotate it by bumping
  `master_user.password_wo_version`. With the default managed password only the secret ARN leaves the
  module. The module never reads a secret value.
- **IAM.** The Enhanced Monitoring role trusts `monitoring.rds.amazonaws.com` with
  `aws:SourceAccount` and gets the AWS managed `AmazonRDSEnhancedMonitoringRole`, whose log actions
  are on `arn:aws:logs:*:*:log-group:RDS*` (an AWS-written wildcard; the module writes none).
  `aws:SourceArn` is not set: the source ARN for cluster-level Enhanced Monitoring is not documented.
  `permissions_boundary_arn` is passed to the role. `consumer_policy_json` grants only the managed
  secret, `kms:Decrypt` through `secretsmanager.<region>.<dns_suffix>`, and `rds-db:connect` on
  named database users; it contains no `*`. The module never attaches it.
- **Deletion protection** is on by default and the final snapshot is taken by default. The created
  global cluster and every secondary follow `protection.deletion_protection`; a secondary may turn
  it on alone but never off while the primary has it on (a secondary can become the writer).
- **Global database key loss.** AWS skips the recoverable state for global members: a disabled or
  deleted key puts the cluster straight into terminal `inaccessible-encryption-credentials`.
- **No guardrails.** No SCP, RCP or deny statement is written.
- **Environment is a label.** No default changes with `environment`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` (write-only `master_password_wo` with an ephemeral input) |
| hashicorp/aws | `>= 6.75.0`, configuration aliases: `aws.secondary` |

Validated with Terraform 1.17.3 and `hashicorp/aws` 6.75.0 (mock providers only; no sandbox run yet).
No provider block and no top-level `region` input: the calling stack owns the provider and the
primary's Region.

#### Provider passing (`aws.secondary`)

The module declares `configuration_aliases = [aws.secondary]`, so every caller passes both
providers. `aws.secondary` manages all `global.secondaries` resources; each of them sets its own
`region` argument from `global.secondaries[*].region`, so one configuration serves every secondary
Region and its own Region does not matter. It must work in the primary's account (checked at plan).
Without secondaries nothing uses it; map the default provider:

```hcl
providers = {
  aws           = aws
  aws.secondary = aws
}
```

Map a separate alias only when the secondaries need other credentials (for example another role
in the same account). A caller that omits `aws.secondary` fails at `terraform init` with "Missing
required provider configuration". Standalone `terraform validate` inside this module directory
fails with "Provider configuration not present" because no configuration exists for the alias (the
same as every module that declares configuration aliases, for example `security/kms`); validate
through `examples/`, which pass both providers.

| Child module | Used for |
| --- | --- |
| `security/iam/role` | Enhanced Monitoring role |
| `observability/cloudwatch/log-group` | One log group per exported type |
| `observability/cloudwatch/alarm` | Alarms |

## Usage Examples

### Minimal Working Example

```hcl
module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  providers = { aws = aws, aws.secondary = aws }

  application = "orders"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = module.kms.arn

  network = {
    subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
    security_group_ids = [aws_security_group.database.id]
  }

  database = { engine_version = "16.4" }
}
```

The minimal example takes six inputs, one more than the standard's three to five: `engine_version`
is required so AWS never picks a version for you (no upgrade churn, a known parameter group
family). The `providers` map is not an input; it is required by `configuration_aliases`. See
`examples/minimal`.

### Complete Production Example

```hcl
module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  providers = { aws = aws, aws.secondary = aws }

  application = "orders"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = module.kms.arn
  tags        = { CostCentre = "cc-1234" }

  network = {
    subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2", c = "subnet-0ccccccccccccccc3" }
    security_group_ids = [aws_security_group.database.id]
  }

  database    = { engine = "aurora-postgresql", engine_version = "16.4", database_name = "ledger" }
  master_user = { username = "ledgeradmin" }
  capacity    = { instance_class = "db.serverless", serverless = { min_acu = 2, max_acu = 64 }, storage_type = "aurora-iopt1" }
  ha          = { multi_az = true, reader_count = 2 }
  backup      = { retention_days = 35, preferred_window = "02:00-03:00" }
  maintenance = { preferred_window = "sun:04:00-sun:05:00" }
  monitoring  = { enhanced = { interval_seconds = 30 }, insights = { retention_days = 31 } }
  logging     = { exports = ["instance", "postgresql", "iam-db-auth-error"], retention_in_days = 365 }
  access      = { iam_db_users = ["ledger_app"] }

  parameters = {
    "log_min_duration_statement" = { value = "1000", apply_method = "immediate" }
  }

  associated_roles = {
    s3_import = { role_arn = "arn:aws:iam::111122223333:role/orders-prod-ledger-s3-import", feature_name = "s3Import" }
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { cpu_utilization = 75 }
  }
}
```

Write-only password instead of the managed secret (required for a global database):

```hcl
module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  # ...
  master_user        = { manage_password = false, password_wo_version = 1 }
  master_password_wo = ephemeral.random_password.master.result
}
```

See `examples/complete` for the full runnable file.

### Global Database Example

The module creates the global cluster `orders-prod-ledger-global` from the primary in the stack's
Region and a secondary `orders-prod-ledger-us-west-2` with two instances. Use
`cluster = "existing"` with `identifier` to join a global cluster created elsewhere (at create only).

```hcl
provider "aws" {
  alias  = "secondary"
  region = "us-east-1" # not used: every secondary resource sets its own region
}

module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  providers = { aws = aws, aws.secondary = aws.secondary }

  application        = "orders"
  environment        = "prod"
  name               = "ledger"
  kms_key_arn        = module.kms.arn
  network            = { subnets = var.private_subnet_ids, security_group_ids = [aws_security_group.database.id] }
  database           = { engine_version = "16.4" }
  master_user        = { manage_password = false, password_wo_version = 1 }
  master_password_wo = var.master_password
  capacity           = { instance_class = "db.r6g.large" }

  global = {
    cluster = "create"
    secondaries = [{
      region         = "us-west-2"
      kms_key_arn    = module.kms_us_west_2.arn
      network        = { subnets = var.us_west_2_subnet_ids, security_group_ids = [var.us_west_2_database_sg_id] }
      instance_count = 2
    }]
  }
}
```

See `examples/global` for the runnable file.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$` | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`; a label only | `string` | **Required** | Yes |
| `name` | Component name; same pattern; rendered name at most 237 characters | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN for everything the module encrypts; ARN only | `string` | **Required** | Yes |
| `network` | `subnets` (label to subnet ID, 2 to 20, one VPC, at least two AZs) and `security_group_ids` (1 to 5 caller-owned, not the VPC default) | `object({...})` | **Required** | Yes |
| `database` | `engine` (`aurora-postgresql` or `aurora-mysql`; standard RDS engines rejected), `engine_version` (required; full version or prefix; aurora-mysql must start `8.`), `database_name`, `port` (1150 to 65535) | `object({...})` | **Required** | Yes |
| `tags` | Caller tags; at most 46 tags together with the 4 governance tags; governance tags win | `map(string)` | `{}` | No |
| `master_password_wo` | Write-only master password (ephemeral, sensitive); 8 to 41 printable characters without `/ ' " @` or space; only with `master_user.manage_password = false` | `string` | `null` | No |
| `permissions_boundary_arn` | Permissions boundary for the Enhanced Monitoring role | `string` | `null` | No |
| `master_user` | `username` (`dbadmin`), `manage_password` (`true`), `password_wo_version` (`null`; a whole number >= 1 when `manage_password = false`) | `object({...})` | `{}` | No |
| `capacity` | `instance_class` (`db.serverless`), `serverless` (`min_acu = 0.5`, `max_acu = 16`, `seconds_until_auto_pause = null`), `storage_type` (`aurora`) | `object({...})` | `{}` | No |
| `ha` | `multi_az` (`true`), `reader_count` (`1`, 0 to 14), `reader_promotion_tier` (`1`, 0 to 15) | `object({...})` | `{}` | No |
| `backup` | `retention_days` (`7`, 1 to 35), `preferred_window` (`null`), `copy_tags_to_snapshot` (`true`), `skip_final_snapshot` (`false`), `retain_automated_backups` (`true`) | `object({...})` | `{}` | No |
| `protection` | `deletion_protection` (`true`) | `object({...})` | `{}` | No |
| `maintenance` | `preferred_window` (`null`), `auto_minor_version_upgrade` (`true`), `allow_major_version_upgrade` (`false`), `apply_immediately` (`false`) | `object({...})` | `{}` | No |
| `monitoring` | `enhanced` (`enabled = true`, `interval_seconds = 60`), `insights` (`enabled = true`, `mode = "standard"`, `retention_days = 7`) | `object({...})` | `{}` | No |
| `logging` | `exports` (`null` = engine default; `[]` = none), `retention_in_days` (`90`) | `object({...})` | `{}` | No |
| `access` | `iam_auth_enabled` (`true`), `iam_db_users` (`[]`), `tls_min_version` (`TLSv1.2`) | `object({...})` | `{}` | No |
| `parameters` | Extra cluster parameters: name to `{ value, apply_method = "pending-reboot" }`; TLS parameters are reserved | `map(object({...}))` | `{}` | No |
| `associated_roles` | Caller-owned roles in this account: key to `{ role_arn, feature_name }`; at most 5 | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`) | `object({...})` | `{}` | No |
| `global` | `cluster` (`none`, `create` or `existing`), `identifier` (`null`; required with `existing`), `secondaries` (`[]`; at most 10 of `{ region, kms_key_arn, network = { subnets, security_group_ids }, instance_count = 1, deletion_protection = null }`) | `object({...})` | `{}` | No |

Plan-time checks, beyond the patterns above: engine-specific `database_name` patterns and log types;
`password_wo_version` and `master_password_wo` only with `manage_password = false` (the password part
is a precondition on the cluster because the input is ephemeral); a global database (G1 to G21 in
`variables.tf` and `data.tf`) needs `manage_password = false`, a non-`db.t*` class, an engine
version that supports global databases in every Region, `identifier` only with `existing`,
secondaries only with a global cluster, at most 10 secondaries in distinct valid Regions other than
the primary's, a key ARN per secondary in its Region and the account and partition of
`kms_key_arn`, a valid network and `instance_count` (0 to 16) per secondary, no secondary with
deletion protection off while the primary has it on, and `ha.reader_count <= 15 - <secondaries>`;
an existing global cluster must have the same engine, the same engine version and encryption, and
no other member in a Region the module adds a cluster to; `aws.secondary` must be in the primary's
account;
`serverless` only with `db.serverless`; ACUs in steps of 0.5 with `min_acu <= max_acu`, `max_acu` 1 to
256; auto-pause (300 to 86400 seconds) only with `min_acu = 0`; windows of at least 30 minutes;
Performance Insights retention 7, 31 x months (1 to 23) or 731, and `advanced` mode only with 465 days;
log retention from the log-group module's list; IAM users only with IAM auth; alarm keys that do not
apply to the cluster are rejected. Late checks (data sources, at plan once IDs are known): subnets in
one VPC and at least two AZs, no VPC default security group and groups in the subnets' VPC (for the
primary and each secondary), an engine version match with a parameter group family, exportable log
types, associated roles in the caller's account. Not checked at plan: overlap of the backup and maintenance windows, engine reserved words,
the minimum engine version for Serverless v2 and auto-pause, and quotas (AWS rejects them at apply).

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Cluster identifier | No |
| `arn` | Cluster ARN | No |
| `name` | Rendered name `<application>-<environment>-<name>` | No |
| `kms_key_arn` | The caller's key ARN, read back from the cluster | No |
| `endpoint` | Writer (cluster) endpoint; always the current primary | No |
| `reader_endpoint` | Reader endpoint; with no readers it reaches the writer and allows writes | No |
| `port` | Port | No |
| `cluster_resource_id` | `DbClusterResourceId` for `rds-db:connect` policies | No |
| `master_user_secret_arn` | Managed secret ARN; `null` with `manage_password = false` | No |
| `role_arn` | Enhanced Monitoring role ARN; `null` when Enhanced Monitoring is off | No |
| `instance_ids` | Instance key to identifier (module-created instances only); never null | No |
| `db_subnet_group_name` | DB subnet group name | No |
| `parameter_group_name` | Cluster parameter group name | No |
| `log_group_arns` | Exported log type to log group ARN; empty when nothing is exported | No |
| `consumer_policy_json` | Identity policy for consumer roles (secret read, `kms:Decrypt` via Secrets Manager, `rds-db:connect`); `null` when nothing to grant | No |
| `reader_autoscaling_target` | `{ service_namespace = "rds", scalable_dimension = "rds:cluster:ReadReplicaCount", resource_id = "cluster:<id>" }`; `null` with `db.serverless` | No |
| `alarm_arns` | Alarm key to ARN; empty when alarms are off | No |
| `global_cluster_id` | Global cluster identifier (`<rendered_name>-global` or `global.identifier`); `null` without a global database | No |
| `global_cluster_arn` | Global cluster ARN; `null` without a global database | No |
| `global_endpoint` | Global writer endpoint, which follows the primary across switchovers and failovers; `null` without a global database | No |
| `regional_endpoints` | Region to `{ cluster_id, cluster_arn, endpoint, reader_endpoint }` for the primary and every secondary; never null | No |

## Naming

| Object | Name |
| --- | --- |
| Cluster identifier | `<application>-<environment>-<name>`; above 63 characters, the first 57 (trailing hyphens dropped) plus `-` and a 5-character MD5 of the full name |
| Instance identifier | `<rendered_name>-<key>` (`i1`..`iN`); above 63 characters, a prefix plus `-<hash>-<key>` (63 in total) |
| Subnet group | The cluster identifier |
| Cluster parameter group | `<cluster_identifier>-<family>`, the family with `.` turned into `-` (for example `-aurora-mysql8-0`) |
| Final snapshot | `<cluster_identifier>-final` |
| Log groups | `/aws/rds/cluster/<cluster_identifier>/<type>` (fixed by AWS) |
| Enhanced Monitoring role | `<rendered_name>-monitoring` (truncated by `security/iam/role` above 64) |
| Alarms | `<rendered_name>-<key>` |
| Global cluster (`create`) | `<rendered_name>-global` |
| Secondary cluster, subnet group, final snapshot | `<rendered_name>-<region>` (AWS requires cluster names unique across Regions); above 63 characters a prefix plus `-<hash>-<region>`; final snapshot `<secondary>-final` |
| Secondary instance | `<rendered_name>-<region>-<key>`; above 63 characters a prefix plus `-<hash>-<region>-<key>` |
| Secondary parameter group, log groups | `<secondary>-<family>`; `/aws/rds/cluster/<secondary>/<type>` |

Tags: the four governance tags on every taggable resource; instances, the global cluster and the
secondary resources override only `Name`. At most 46 tags reach a resource (caller tags plus the
governance tags), leaving 4 for the stack's `default_tags`.

## Alarms

All alarms are off until `alarms.create = true`; `disabled` skips keys and `thresholds` overrides
defaults. Namespace `AWS/RDS`, period 300 seconds, 3 evaluation periods, `treat_missing_data =
notBreaching`. Thresholds are design choices (AWS publishes none).

| Key | Metric | Statistic | Dimensions | Created when | Default threshold |
| --- | --- | --- | --- | --- | --- |
| `cpu_utilization` | `CPUUtilization` | Average | `DBClusterIdentifier`, `Role=WRITER` | Always | `>= 80` percent |
| `freeable_memory` | `FreeableMemory` | Minimum | `DBClusterIdentifier`, `Role=WRITER` | Always | `<= 268435456` bytes |
| `replica_lag` | `AuroraReplicaLagMaximum` | Maximum | `DBClusterIdentifier` | `ha.reader_count >= 1` | `>= 1000` ms |
| `acu_utilization` | `ACUUtilization` | Maximum | `DBClusterIdentifier`, `Role=WRITER` | `db.serverless` | `>= 90` percent |
| `volume_bytes_left` | `AuroraVolumeBytesLeftTotal` | Minimum | `DBClusterIdentifier` | `aurora-mysql` | `<= 107374182400` bytes |

Alarms watch the primary Region only. Secondary clusters and global replication
(`AuroraGlobalDBReplicationLag`, `AuroraGlobalDBRPOLag`) are not alarmed: those metrics publish in
the secondary Regions and `observability/cloudwatch/alarm` has no Region input; create those alarms
in a stack per Region. A key that does not apply to the cluster is rejected in `thresholds` and
`disabled`. Not alarmed:
`DatabaseConnections` (class dependent), `FreeLocalStorage` (per instance; autoscaled instances are
unknown to the module), `Deadlocks`, RDS events (no event subscription). The `Role` dimension per
metric is confirmed by the sandbox `list-metrics` step. The alarm topic policy must allow
`cloudwatch.amazonaws.com` to publish (see `integration/sns`).

## Caller key policy statements

The module never edits a key policy. Add these to the key you pass as `kms_key_arn` (account
`111122223333` as the example):

| # | Principal | Actions | Conditions |
| --- | --- | --- | --- |
| KP1 | The Terraform deploy role (`security/kms` `key_user_arns`, or an identity policy with root delegation) | `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt`, `kms:GenerateDataKey` | Optional `kms:ViaService = rds.<region>.amazonaws.com`. Aurora creates a grant at create time with the caller's identity; no RDS service principal statement is documented |
| KP2 | `logs.<region>.amazonaws.com` (`security/kms` `service_principals`), one statement per exported type | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:111122223333:log-group:/aws/rds/cluster/<cluster_identifier>/<type>` |
| KP3 | Consumer roles that read the managed secret | `kms:Decrypt` | `kms:ViaService = secretsmanager.<region>.amazonaws.com` (already in `consumer_policy_json`; the key policy needs root delegation or the role) |
| KP4 | Operators who view Performance Insights | `kms:Decrypt`, `kms:GenerateDataKey` | `kms:ViaService = rds.<region>.amazonaws.com` |

Each global secondary's `kms_key_arn` needs KP1, KP2 (with `logs.<secondary region>.amazonaws.com`
and the log group ARNs `/aws/rds/cluster/<rendered_name>-<region>/<type>` in that Region) and KP4,
in its own Region. The Region of a secondary key is fixed: it must be in the secondary's Region
(a multi-Region replica key qualifies).

If alarms notify an SNS topic encrypted with the same key, add `cloudwatch.amazonaws.com` with
`kms:Decrypt` and `kms:GenerateDataKey` scoped by `aws:SourceAccount`. The Enhanced Monitoring role
needs no key access. Whether the RDS service-linked role needs a key statement for managed-secret
rotation is not documented (`AmazonRDSServiceRolePolicy` has no `kms:` actions); the sandbox step
confirms it.

Key rules: the key cannot change after create (changing `kms_key_arn` replaces the cluster; rotate
key material instead); the managed secret's key cannot change once RDS manages the secret; a disabled
or deleted key puts the cluster in `inaccessible-encryption-credentials-recoverable` for 7 days and
then terminal. Use key deletion protection in `security/kms`; no alarm here can detect it.

## Backup and recovery

Native Aurora automated backups: continuous, point-in-time recovery to any second within
`backup.retention_days` (default 7, 1 to 35; backups cannot be turned off). On delete the module
takes the final snapshot `<cluster_identifier>-final` and keeps automated backups
(`retain_automated_backups = true` sets `delete_automated_backups = false`; retained backups count
against the Region quota of 40 and are charged). Backups and snapshots use the cluster key. No AWS
Backup plan or vault is created and no `backup_plan_arn` is exported; cross-Region copies and longer
retention come later from `storage/backup` selecting this cluster by `arn`.

Global secondaries hold a full copy of the data in another Region (the cross-Region recovery path)
and use the same backup settings with their own key; each takes its own final snapshot
`<rendered_name>-<region>-final`. Recovery from a Regional outage is a managed failover
(`aws rds failover-global-cluster --allow-data-loss`); a planned move is a switchover
(`aws rds switchover-global-cluster`). Rehearse both.

Restore procedure: restore to a point in time (`aws rds restore-db-cluster-to-point-in-time`) or from
the final snapshot (`aws rds restore-db-cluster-from-snapshot`) into a new cluster identifier with the
same key, subnet group and security groups; create instances in it; point the application at the new
endpoint, or import it into a stack that calls this module with a new `name`. Schedule a restore
test at least each quarter and record the time it takes.

## Integration

| Consumer or producer | What to use |
| --- | --- |
| Applications reading the master secret | Attach `consumer_policy_json` to the application role; read `master_user_secret_arn` |
| Applications using IAM database authentication | List the database users in `access.iam_db_users`; create them in the database (`GRANT rds_iam` on PostgreSQL, `AWSAuthenticationPlugin` on MySQL); attach `consumer_policy_json` |
| `network/vpc` | Pass private subnet IDs as `network.subnets`; create the database security group in the stack |
| `integration/sns` | Pass its `arn` as `alarms.sns_topic_arn`; add the alarm ARNs as `publishers` |
| RDS Proxy (`database/rds/proxy`) | Use `master_user_secret_arn` and `id` |
| Associated roles | Each role trusts `rds.amazonaws.com`; `feature_name` per feature (aurora-postgresql: `s3Import`, `s3Export`, `Lambda`, ...; aurora-mysql uses cluster parameters and no feature name) |

**Reader Auto Scaling (later, additive).** The module creates no Application Auto Scaling resource.
`reader_autoscaling_target` carries the scalable target. When `management/auto-scaling` ships, an
optional `reader_autoscaling` input (`create = false` by default, `min_capacity`, `max_capacity`,
`predefined_metric` `RDSReaderAverageCPUUtilization` or `RDSReaderAverageDatabaseConnections`,
`target_value`, cooldowns) and an output `reader_autoscaling_policy_arns` will be added in a minor
release with no change to existing inputs. Constraints: `min_capacity >= ha.reader_count`; autoscaled
replicas get the writer's class and promotion tier 15 and are not in Terraform state; one policy per
metric; not for global secondaries; not for Serverless v2.

## Known caveats and recreation risks

- **Replaces the cluster (ForceNew):** `kms_key_arn`, `master_user.username`, `database.database_name`,
  `database.engine`, and `name`, `application` or `environment` (they form the identifier and the
  subnet group name). Subnet ID changes update the subnet group in place. Deletion protection blocks
  a replacement until it is turned off in a prior apply.
- **Instance placement is fixed at create.** Each instance gets the AZ at index `n mod <AZ count>` of
  the sorted AZs of `network.subnets` (`i1` writer at index 0) when it is created. Adding a subnet in a
  new AZ changes that list for every index, the writer included (a new AZ that sorts first moves
  `i1`), and `availability_zone` is ForceNew. The module therefore lists `availability_zone` in
  `ignore_changes`: subnet changes never move or replace an existing instance; only instances
  created later use the new list. To rebalance, replace one instance at a time
  (`terraform apply -replace='module.<name>.aws_rds_cluster_instance.this["i2"]'`). Do not remove the
  last subnet of an AZ that still holds an instance (AWS is expected to reject the subnet group
  change; not yet confirmed in the sandbox). This `ignore_changes` is a
  deviation from the spec (R1 does not list it); see `CHANGELOG.md`.
- **Serverless to provisioned:** changing `capacity.instance_class` away from `db.serverless` leaves the
  Serverless v2 scaling block in AWS; plan it as a replacement.
- **Engine versions:** a version prefix is resolved by the lookup; the provider ignores a configured
  version older than the running one (auto minor upgrades do not cause a diff). A major upgrade needs
  `maintenance.allow_major_version_upgrade = true`; the parameter group is replaced
  create-before-destroy because its family and name change. Give a full version (`16.4`) if your
  Region does not accept a prefix at create.
- **Parameter group replacement plus a reader removal and an export removal cycles.** An apply that
  does all three together (a change that replaces the parameter group, that is a major version
  upgrade, which changes the family, or a `database.engine` switch; plus `ha.reader_count` down; plus
  a type removed from `logging.exports`) fails with `Error: Cycle: aws_rds_cluster.this,
  module.log_group["<type>"]...(destroy), aws_rds_cluster_instance.this["iN"] (destroy)`. The plan
  succeeds; only the apply fails, before any change is made. In a mock-provider probe any two of
  the three apply without a cycle; only all three cycle. The advice here is deliberately
  conservative: apply the upgrade or switch alone first, then the reader or export removal in a
  later apply, because the graph has not been checked against live AWS. A cluster replacement that
  keeps the parameter group (for example `master_user.username`) applies with the same shrink
  without a cycle.
- **Global: joining an existing global cluster** (`existing`) works at create only;
  `global_cluster_identifier` is in `ignore_changes`, so setting it on an existing cluster does
  nothing. Use `create` to turn an existing cluster into a global primary without replacement (the
  global cluster is built from it). If the global cluster already has a writer, AWS adds this
  cluster as a secondary; `check "global_primary"` warns at plan but cannot block it.
- **Global: switchover and failover** change which cluster writes; Terraform state keeps the
  module's names. `replication_source_identifier` is ignored on the primary and on secondaries so
  a plan after a switchover never promotes a cluster out of the global database. Switchovers need
  the same major and minor version in every Region (patch level per engine); a headless secondary
  (`instance_count = 0`) needs an instance before a switchover, and on aurora-mysql before a
  failover. Use `global_endpoint` for writes so clients follow the writer.
- **Global: engine upgrades** run on the global cluster (`aws rds modify-global-cluster
  --engine-version ... [--allow-major-version-upgrade]` in the primary's Region), not through this
  module: the secondaries ignore `engine_version`, and Terraform would update the primary before the
  secondaries, the opposite of the AWS order. After the upgrade, set `database.engine_version` to
  the new version so the plan is clean. Auto minor upgrades have no effect on members.
- **Global: destroy order.** Terraform removes secondaries first, then the global cluster
  (`force_destroy` removes the primary from it), then the primary. Deletion protection on any of
  them blocks it until a prior apply turns it off. Removing a secondary from `global.secondaries`
  deletes that cluster (after a final snapshot unless `skip_final_snapshot`).
- **Global: changing `global.cluster`** from `create` to `none` destroys the global cluster
  (detaching the primary), and fails while secondaries remain. Moving between `create` and
  `existing` is not supported in place.
- **Final snapshot names** are fixed: recreating a cluster with the same name fails while the old
  `<cluster_identifier>-final` snapshot exists. Delete it or change `name`.
- **`terraform destroy`** fails while deletion protection is on, and may fail while Auto Scaling
  readers exist; scale in and remove the policy first.
- **Parameters** default to `pending-reboot`: reboot the instances to apply them. Turning TLS
  enforcement on for an existing PostgreSQL 16 or older cluster cuts non-TLS clients.
- **Enhanced Monitoring role** (IAM eventual consistency): the provider retries "IAM role ARN value is
  invalid" for about two minutes on create; if it still fails, apply again. Do not name the role in
  the key policy in the same apply.
- **Write-only password:** Terraform cannot detect drift; bump `password_wo_version` to set a new one.

## Standard deviations

| Standard | Deviation and reason |
| --- | --- |
| 06 Region and providers ("nothing else is region-aware") | `global.secondaries[*].region` is a Region input. Terraform cannot choose a provider configuration per `for_each` instance, so one `aws.secondary` alias (declared in `configuration_aliases`) serves every secondary and each resource sets the provider 6.x `region` argument. There is still no top-level `region` variable and no provider block. |
| 06 / 07 standalone `terraform validate` | Fails in the module directory with "Provider configuration not present" because of the alias, as for `security/kms`. The examples and the unit tests (which configure `aws.secondary`) validate and pass. |
| 01 / 08.1 child modules | Secondary log groups are `aws_cloudwatch_log_group` resources in this module: `observability/cloudwatch/log-group` has no Region input. Same name pattern, key, retention and class as the primary's. |
| 03.1 alarms | No alarms in secondary Regions (see Alarms). |
| 07 minimal example | Six inputs, see Usage Examples. |

## Quotas and limits

[Aurora quotas](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/CHAP_Limits.html): 40 DB
clusters per Region, 50 cluster parameter groups, 5 IAM roles per cluster (adjustable), 15 Aurora
Replicas per cluster (not adjustable), 40 retained automated backups per Region, 20 subnets per DB
subnet group. Global databases: 10 secondary Regions, 15 minus the number of secondaries readers
in the primary (checked at plan), 16 instances per secondary. Quotas are not checked at plan.

## Deployer permissions

Derived from the provider calls (not yet checked against the Service Authorization Reference):
`rds:CreateDBCluster`, `rds:ModifyDBCluster`, `rds:DeleteDBCluster`, `rds:DescribeDBClusters`,
`rds:CreateDBInstance`, `rds:ModifyDBInstance`, `rds:DeleteDBInstance`, `rds:DescribeDBInstances`,
`rds:CreateDBSubnetGroup`, `rds:ModifyDBSubnetGroup`, `rds:DeleteDBSubnetGroup`,
`rds:DescribeDBSubnetGroups`, `rds:CreateDBClusterParameterGroup`,
`rds:ModifyDBClusterParameterGroup`, `rds:DeleteDBClusterParameterGroup`,
`rds:DescribeDBClusterParameterGroups`, `rds:DescribeDBClusterParameters`, `rds:AddRoleToDBCluster`,
`rds:RemoveRoleFromDBCluster`, `rds:DescribeDBEngineVersions`, `rds:DescribeGlobalClusters`,
`rds:AddTagsToResource`, `rds:RemoveTagsFromResource`, `rds:ListTagsForResource`; for a global
database `rds:CreateGlobalCluster`, `rds:ModifyGlobalCluster`, `rds:DeleteGlobalCluster`,
`rds:RemoveFromGlobalCluster` and the cluster, instance, subnet group and parameter group actions
above in every secondary Region, plus `logs:CreateLogGroup`, `logs:DeleteLogGroup`,
`logs:PutRetentionPolicy`, `logs:AssociateKmsKey`, `logs:DescribeLogGroups`, `logs:TagResource`,
`logs:ListTagsForResource` and `sts:GetCallerIdentity`;
`ec2:DescribeSubnets`, `ec2:DescribeSecurityGroups`; `kms:DescribeKey`, `kms:CreateGrant`,
`kms:Decrypt`, `kms:GenerateDataKey`; `secretsmanager:CreateSecret`, `secretsmanager:TagResource`,
`secretsmanager:RotateSecret` (managed password); `iam:PassRole` on the monitoring role and on each
associated role; plus what `security/iam/role`, `observability/cloudwatch/log-group` and
`observability/cloudwatch/alarm` list.

## Cost

Serverless v2 bills per ACU-hour from `min_acu` (0 only with auto-pause); I/O-Optimized storage
(`aurora-iopt1`) costs more per GB but has no I/O charge. Each reader is a full instance. Database
Insights Advanced, Performance Insights beyond 7 days, Enhanced Monitoring (CloudWatch Logs
ingestion), exported logs, retained automated backups and snapshots beyond the retention window are
charged. Each global secondary bills its instances, storage, logs and backups in its Region, plus
replicated write I/O and cross-Region data transfer; a headless secondary bills storage only.
