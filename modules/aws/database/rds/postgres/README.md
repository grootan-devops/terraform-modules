# AWS RDS for PostgreSQL Module

Creates one encrypted Amazon RDS for PostgreSQL DB instance with an RDS-managed master password
(stored in Secrets Manager and encrypted with the caller's key), a DB subnet group, a parameter
group that forces TLS, one KMS-encrypted CloudWatch log group per exported log type (created before
the instance), an Enhanced Monitoring role, Performance Insights and optional CloudWatch alarms.
Recovery uses RDS automated backups with point-in-time restore. Security groups, subnets and the
KMS key are the caller's. It is the stateful PostgreSQL store other modules reach through
`endpoint` and `master_user_secret_arn`.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_db_instance.this` (`engine = "postgres"`, encrypted, managed master password, not public, `copy_tags_to_snapshot = true`) | `rds.tf` | Always |
| `check.engine_version_pin` (warning) | `rds.tf` | Always evaluated |
| `aws_db_subnet_group.this` (`<identifier>-sng`) | `subnet_group.tf` | Always |
| `aws_db_parameter_group.this` (`<identifier>-<family>`, `rds.force_ssl = 1`, `create_before_destroy`) | `parameter_group.tf` | Always |
| `module.log_group["<type>"]` (`observability/cloudwatch/log-group`, `/aws/rds/instance/<identifier>/<type>`) | `log_group.tf` | One per `logging.exports` entry |
| `module.monitoring_role["this"]` (`security/iam/role`, `<rendered_name>-monitoring`) | `iam.tf` | `monitoring.enhanced_interval > 0` |
| `module.alarm` (`observability/cloudwatch/alarm`) | `alarms.tf` | Always called; creates alarms only when `alarms.create = true` |
| `check.alarm_notifications` (warning) | `alarms.tf` | Always evaluated |
| Inline key check, engine version, subnet and security group reads | `data.tf` | Always |

Owned versus referenced (standard 08 section 8.1):

| Owned (created and destroyed with the module) | Referenced (inputs) |
| --- | --- |
| DB instance, subnet group, parameter group, export log groups, monitoring role and its inline policy, alarms | KMS key (`kms_key_arn`), subnets (`network.subnet_ids`), security groups (`network.security_group_ids`), SNS topic (`alarms.sns_topic_arn`), permissions boundary |

Not managed, by design:

| Item | Why |
| --- | --- |
| Security groups | The caller owns them and their rules; the module creates none and never opens a port or CIDR. |
| KMS key, key policy, alias, grant | Standard 03 section 3.3: the caller creates the key with `security/kms`. |
| Option group | PostgreSQL does not use options or option groups. |
| Read replicas, cross-Region automated backup replication | Cross-account and cross-Region resources are not supported. |
| AWS Backup vault, plan or selection | RDS automated backups are the native recovery path (see Backup and restore). |
| RDS Proxy, Aurora | `database/rds/proxy` and the Aurora module. |
| Event subscriptions | The RDS events principal was not verified; not in scope. |
| Account-wide and Region-wide items | The shared `RDSOSMetrics` log group (RDS creates it with a 30-day retention and this module does not encrypt it), default parameter groups, the default CA (`aws_rds_certificate`), RDS quotas and the service-linked role `AWSServiceRoleForRDS`. |
| Restore from snapshot, point-in-time restore, S3 import, Blue/Green | Not supported with the managed master password in this module; see Backup and restore. |

Name rules (standard 12): the rendered name is `<application>-<environment>-<name>`. The DB
identifier is the rendered name when it has 63 characters or fewer. A longer rendered name gives the
first 57 characters with trailing hyphens trimmed, a hyphen and the first 5 hex characters of the
MD5 of the rendered name (at most 63 characters, never a double or trailing hyphen). For example
`payments-platform-staging-transaction-ledger-primary-reporting-database-a` (73) becomes
`payments-platform-staging-transaction-ledger-primary-repo-9cbb4`. The subnet group, parameter
group, final snapshot and log group names derive from the identifier. Standard 12 has no rows for
the subnet and parameter group names yet; they follow `<identifier>-sng` and
`<identifier>-<family>`.

### Security & Compliance Guardrails

- **Encryption at rest.** `storage_encrypted = true` with `kms_key_id = kms_key_arn`. The same key
  encrypts the managed master user secret (`master_user_secret_kms_key_id`), Performance Insights
  and every export log group. There is no fallback to an AWS managed key.
- **Inline key check** (standard 03 section 3.3) in `data.tf`: the key must be enabled, customer
  managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the caller's account, and (sixth check) in the
  provider's Region and partition. KMS keys are Regional and every consumer here (RDS, Secrets
  Manager, Performance Insights, CloudWatch Logs) uses a key in the instance's Region.
  Multi-Region key ARNs (`mrk-`) pass the check; RDS support for them was not verified.
- **Secrets.** No password input. `manage_master_user_password = true`: RDS generates and rotates
  the password in Secrets Manager. State holds the user name and the secret ARN only; no output is
  sensitive.
- **Encryption in transit.** `rds.force_ssl = 1` is fixed in the parameter group and rejected as a
  caller parameter. Clients must connect with TLS.
- **No public exposure.** `publicly_accessible = false` is fixed. The module takes no CIDR or port
  rule input; a security group named `default` is rejected.
- **IAM database authentication** is on by default (`database.iam_authentication`). Use the `id`
  output (DbiResourceId) in `rds-db:connect` policies.
- **Least privilege.** The only role is the Enhanced Monitoring role. Its trust policy allows
  `monitoring.rds.amazonaws.com` with `aws:SourceAccount` = the caller's account and
  `aws:SourceArn` = `arn:<partition>:rds:<region>:<account>:db:<identifier>`. Its inline policy
  allows `logs:CreateLogGroup`, `logs:PutRetentionPolicy` and `logs:DescribeLogStreams` on the
  `RDSOSMetrics` log group and `logs:CreateLogStream`, `logs:PutLogEvents`,
  `logs:DescribeLogStreams` and `logs:GetLogEvents` on its streams: the actions of the AWS managed
  policy `AmazonRDSEnhancedMonitoringRole`, without its `log-group:RDS*` wildcard. No `*` action.
  The one resource wildcard is `RDSOSMetrics:log-stream:*`: RDS names each stream after the
  instance's DbiResourceId, which does not exist until the instance is created after the role.
  `permissions_boundary_arn` applies to it. No guardrails (SCP, deny statements) are set.
- **Logging.** `postgresql` and `upgrade` logs are exported by default to log groups created before
  the instance, encrypted with the caller key and kept 90 days. PostgreSQL logs can contain SQL
  text; keep the retention and access narrow.
- **Deletion protection** is on by default and a final snapshot is kept on delete.
- Security best practices: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_BestPractices.Security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (`database_insights_mode`, `engine_lifecycle_support`, `master_user_secret_kms_key_id`) |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.16.0. The unit and composition tests
use `override_during = plan` and so need Terraform 1.11 or later; the module itself needs 1.9. The
module declares no `provider` block and no `region` input; the calling stack's provider sets the
Region. Child modules: `observability/cloudwatch/log-group`, `security/iam/role`,
`observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "postgres" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/postgres?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = module.kms.arn

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [aws_security_group.database.id]
  }

  database = {
    instance_class = "db.t4g.medium"
    engine_version = "17"
  }
}
```

The minimal example takes six inputs, one more than the standard's three to five: the subnets and
security groups (`network`) and the engine (`database`) have no safe default. The result is a
Multi-AZ PostgreSQL 17 instance on 20 GiB gp3 (autoscaling to 100 GiB), with deletion protection,
7-day automated backups, `postgresql` and `upgrade` logs kept 90 days, Enhanced Monitoring every 60
seconds and Performance Insights for 7 days. See [examples/minimal](examples/minimal/main.tf).

### Complete Production Example

```hcl
module "postgres" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/postgres?ref=<version>"

  application              = "orders"
  environment              = "prod"
  name                     = "ledger"
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = var.permissions_boundary_arn

  tags = { CostCentre = "payments" }

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [aws_security_group.database.id]
  }

  ha = { multi_az = true }

  database = {
    instance_class     = "db.r7g.large"
    engine_version     = "17"
    master_username    = "ledger_admin"
    db_name            = "ledger"
    iam_authentication = true
    parameters = {
      log_min_duration_statement = { value = "1000", apply_method = "immediate" }
      shared_preload_libraries   = { value = "pg_stat_statements" }
    }
  }

  storage = {
    type          = "gp3"
    allocated     = 400
    max_allocated = 1000
    iops          = 12000
    throughput    = 500
  }

  backup      = { retention_in_days = 14, window = "03:00-04:00" }
  maintenance = { window = "sun:05:00-sun:06:00" }

  logging = {
    exports           = ["postgresql", "upgrade", "iam-db-auth-error"]
    retention_in_days = 365
  }

  monitoring = {
    enhanced_interval                      = 30
    performance_insights_retention_in_days = 465
    database_insights_mode                 = "advanced"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { database_connections = 800, cpu_utilization = 80 }
  }
}
```

[examples/complete](examples/complete/main.tf) also creates the key with `security/kms` and the key
policy statements KP1 to KP3 below.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. `^[a-z0-9]+(-[a-z0-9]+)*$`. Rendered name at most 256 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (ARN only, `key/<uuid>` or `key/mrk-<32 hex>`) in the caller's account, Region and partition. Encrypts storage, the master secret, Performance Insights and the log groups. ForceNew on the instance. | `string` | **Required** | Yes |
| `network` | `subnet_ids` (2 to 20, unique, `subnet-...`, one VPC, at least 2 AZs), `security_group_ids` (at least 1, unique, `sg-...`, same VPC, not `default`), `port` (`5432`; 1150 to 65535). | `object({...})` | **Required** | Yes |
| `database` | `instance_class` (required, `^db\.[a-z0-9-]+\.[a-z0-9]+$`), `engine_version` (required, `17` or `17.4`), `master_username` (`"dbadmin"`; 1 to 16, starts with a letter), `db_name` (`null`; 1 to 63, starts with a letter, ForceNew), `iam_authentication` (`true`), `parameters` (`{}`; name to `{ value, apply_method = "pending-reboot" }`, `apply_method` `immediate` or `pending-reboot`, `rds.force_ssl` rejected). | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46 keys after the merge with the 4 governance tags; keys 1 to 128, values 0 to 256 characters; no `aws:` or `rds:` prefix. Governance tags win. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the monitoring role's permissions boundary. | `string` | `null` | No |
| `ha` | `multi_az` (`true`; one standby, no reads), `availability_zone` (`null`; only with `multi_az = false`, must be an AZ of the subnets, ForceNew). | `object({...})` | `{}` | No |
| `storage` | `type` (`gp3`, `io1`, `io2`), `allocated` (`20`; gp3 20 to 65536, io1/io2 100 to 65536), `max_allocated` (`100`; 0 off, else at least 10% above `allocated`, at most 65536), `iops` (`null`; gp3 12000 to 64000 only from 400 GiB; io1/io2 required, 1000 to 256000, at least 0.5 per GiB of `allocated` and of `max_allocated` when autoscaling is on, at most 50 per GiB for io1 and 500 per GiB for io2), `throughput` (`null`; gp3 only from 400 GiB, 500 to 4000, at most 0.25 MiBps per IOPS with a null `iops` counted as 12000), `dedicated_log_volume` (`false`; io1/io2 only). | `object({...})` | `{}` | No |
| `backup` | `retention_in_days` (`7`; 1 to 35), `window` (`null`; `hh24:mi-hh24:mi` UTC, at least 30 minutes, not overlapping `maintenance.window` on any day). | `object({...})` | `{}` | No |
| `maintenance` | `window` (`null`; `ddd:hh24:mi-ddd:hh24:mi` UTC, lowercase days, at least 30 minutes), `auto_minor_version_upgrade` (`true`), `allow_major_version_upgrade` (`false`), `apply_immediately` (`false`), `extended_support` (`false`; `true` opts into charged RDS Extended Support). | `object({...})` | `{}` | No |
| `logging` | `exports` (`["postgresql", "upgrade"]`; non-empty subset of those and `iam-db-auth-error`, which needs IAM authentication; must be exportable by the engine version), `retention_in_days` (`90`; CloudWatch Logs values or 0). | `object({...})` | `{}` | No |
| `monitoring` | `enhanced_interval` (`60`; 0, 1, 5, 10, 15, 30, 60; 0 removes the role), `performance_insights_enabled` (`true`), `performance_insights_retention_in_days` (`7`; 7, 31 x 1 to 23, or 731; 7 when PI is off), `database_insights_mode` (`standard` or `advanced`; advanced needs PI and at least 465 days). | `object({...})` | `{}` | No |
| `protection` | `deletion_protection` (`true`), `skip_final_snapshot` (`false`), `final_snapshot_identifier` (`null` = `<identifier>-final`; 1 to 255, starts with a letter, no `--`, no trailing hyphen), `delete_automated_backups` (`false`). | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`; SNS topic ARN), `disabled` (set of keys), `thresholds` (key to number at least 0). Keys in the Alarms table. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | DbiResourceId (`db-...`) for `rds-db:connect` ARNs and Performance Insights contexts. | No |
| `arn` | DB instance ARN. | No |
| `name` | DB identifier (rendered name, or 57 characters plus hash). | No |
| `kms_key_arn` | The caller's key, read back from the instance. Never null. | No |
| `role_arn` | Enhanced Monitoring role ARN; null when `monitoring.enhanced_interval = 0`. | No |
| `endpoint` | `address:port`. | No |
| `address` | Host name. | No |
| `port` | Listener port. | No |
| `master_user_secret_arn` | Secrets Manager secret of the RDS-managed master credentials (feeds `database/rds/proxy`, ECS, Glue); null only if the provider returns no secret. | No |
| `master_username` | Master user name. | No |
| `db_subnet_group_name` | `<identifier>-sng`. | No |
| `parameter_group_name` | `<identifier>-<family>`. | No |
| `log_group_arns` | Log type to log group ARN (no `:*`). | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `backup_plan_arn`: no AWS Backup plan is created.

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`.
`<region>` is the instance's Region (the key must be in it), `<account>` the account ID (examples
use `111122223333`) and `<identifier>` the DB identifier (`name` output).

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | The role that applies Terraform | `kms:DescribeKey`, `kms:CreateGrant` (RDS); for the managed secret also `kms:Decrypt`, `kms:GenerateDataKey` | AWS suggests `kms:ViaService` = `rds.<region>.amazonaws.com` and `secretsmanager.<region>.amazonaws.com`; `security/kms` cannot express it yet | `key_user_arns` plus `grant_user_arns` (`kms:GrantIsForAWSResource`) |
| KP2 | `logs.<region>.amazonaws.com`, one statement per log group | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/rds/instance/<identifier>/<type>` | `service_principals` entry with `encryption_context` |
| KP3 | Roles that read the master secret (applications, the RDS Proxy role) | `kms:Decrypt` | none | `decrypt_only_arns` |
| KP4 | Database Insights viewers | `kms:Decrypt`, `kms:GenerateDataKey` | `kms:ViaService = rds.<region>.amazonaws.com`; encryption context `aws:pi:service = rds`, `service = pi`, `aws:rds:db-id = <DbiResourceId>` | `key_user_arns` (context conditions need a custom statement) |
| KP5 | `AWSServiceRoleForRDS` (`arn:aws:iam::111122223333:role/aws-service-role/rds.amazonaws.com/AWSServiceRoleForRDS`) | not added | Whether it needs key access for log writing or secret rotation is unconfirmed; the sandbox test checks it | none |

The module's monitoring role needs no key action. Do not name it in the key policy.

## Alarms

Namespace `AWS/RDS`, dimension `DBInstanceIdentifier = <identifier>`, period 60 seconds,
`treat_missing_data = missing`, alarm and OK actions to `alarms.sns_topic_arn`. Off by default.
Alarm names are `<rendered_name>-<key>`. Values from the CloudWatch recommended alarms
(<https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Best_Practice_Recommended_Alarms_AWS_Services.html>).

| Key | Metric | Statistic | Evaluations | Operator | Default threshold |
| --- | --- | --- | --- | --- | --- |
| `cpu_utilization` | `CPUUtilization` | Average | 5 of 5 | `>` | 90 (%) |
| `free_storage_space` | `FreeStorageSpace` | Minimum | 5 of 5 | `<` | 10% of `storage.allocated` in bytes (AWS does not recommend this alarm with storage autoscaling; set `max_allocated = 0` or disable the key if it is noise) |
| `freeable_memory` | `FreeableMemory` | Average | 15 of 15 | `<` | 268435456 (256 MiB; AWS suggests about 25% of instance memory, so override it per class) |
| `database_connections` | `DatabaseConnections` | Average | 5 of 5 | `>` | none: created only when `thresholds["database_connections"]` is set (`max_connections` depends on instance memory) |
| `read_latency` | `ReadLatency` | p90 | 5 of 5 | `>` | 0.02 (seconds) |
| `write_latency` | `WriteLatency` | p90 | 5 of 5 | `>` | 0.02 (seconds) |
| `maximum_used_transaction_ids` | `MaximumUsedTransactionIDs` | Average | 1 of 1 | `>` | 1000000000 |

Not selected: `EBSByteBalance%`, `EBSIOBalance%`, `DBLoad` (its threshold depends on the vCPU
count). Each alarm description says what to do when it fires. Alarm names are limited to 255
characters by the alarm child, so with alarms on the rendered name must be at most 226 characters.

## Backup and restore

- **Native recovery** (standard 03 section 3.2): RDS automated backups with point-in-time restore,
  `backup.retention_in_days` default 7 (1 to 35; 0 is rejected because it turns backups off),
  `backup.window` default null (AWS picks). `copy_tags_to_snapshot = true` is fixed. Automated
  backups are kept after deletion for their retention (`delete_automated_backups = false`), and a
  final snapshot `<identifier>-final` is taken unless `skip_final_snapshot = true`.
- **No AWS Backup.** RDS has a native option, and "backup retention does not apply if AWS Backup
  manages backups" (USER_ModifyInstance.Settings), so both would duplicate. No `backup.vault_arn`
  or `backup_plan_arn`. Cross-Region copies are not supported.
- **Restore procedure** (manual; restore inputs are not exposed because of the managed password):
  1. Restore the snapshot or point in time to a **new** instance identifier with the console or
     `aws rds restore-db-instance-to-point-in-time` / `restore-db-instance-from-db-snapshot`, in
     the same subnet group and security groups, encrypted with the same key.
  2. Turn on the managed master password on the restored instance with
     `aws rds modify-db-instance --manage-master-user-password --master-user-secret-kms-key-id <key ARN> --apply-immediately`.
  3. Point a module call with the matching `application`, `environment` and `name` at it and
     `terraform import` the instance (`aws_db_instance.this`), or switch clients to the restored
     endpoint.
- **Restore test.** Schedule a restore of the latest snapshot to a scratch account or identifier,
  run the steps above and connect with TLS using the new secret.

## Integration

- **Consumers** read `endpoint` (or `address` and `port`) and `master_user_secret_arn`. A reader
  needs `secretsmanager:GetSecretValue` on the secret and `kms:Decrypt` on the key (KP3).
  `database/rds/proxy` takes `master_user_secret_arn` in its `secret_arns`.
- **IAM database authentication** consumers use `rds-db:connect` on
  `arn:<partition>:rds-db:<region>:<account>:dbuser:<id>/<user>` with the `id` output.
- **Network.** `network/vpc` supplies `subnet_ids["private"]` (or `intra`); the caller creates the
  database security group and its ingress rule from the client groups on `network.port`. The
  module reads the subnets and groups by list index, so they can be created in the same apply.
- **Alarms.** `integration/sns` supplies `sns_topic_arn`; give it a `cloudwatch` publisher for
  `arn:<partition>:cloudwatch:<region>:<account>:alarm:<rendered_name>-*`.

## Known caveats and recreation risks

- **Managed password switch causes an outage risk.** Upgrading from the previous release turns on
  `manage_master_user_password` in place. RDS then generates a new password in Secrets Manager and
  rotates it (the first rotation within 7 days by default). **The old password stops working**:
  every client that uses the master credentials must read them from `master_user_secret_arn`
  before the switch, or it loses access. Plan the change in a window and move clients first.
- **Immutable inputs.** These replace the instance (deletion protection then makes the apply
  fail safe): the identifier (`application`, `environment`, `name`), `kms_key_arn`, `database.db_name`,
  `ha.availability_zone`. The parameter group family (major version) replaces the parameter group
  (created before the old one is destroyed). The key of the managed secret cannot change once RDS
  manages the credentials.
- **Destroy takes two applies.** Set `protection.deletion_protection = false` (with
  `maintenance.apply_immediately = true`, or wait for the change), apply, then destroy.
- **Final snapshot name.** `<identifier>-final` is deterministic: a second delete of the same
  identifier fails while the first snapshot exists. Delete or rename the old snapshot, or set
  `protection.final_snapshot_identifier`.
- **Log groups before the instance.** RDS creates any missing export log group itself,
  unencrypted and with no retention. The module creates them first; on destroy the instance goes
  first. Do not add an export type outside the module.
- **Static parameters.** Caller parameters default to `apply_method = "pending-reboot"`; a
  static parameter needs a reboot (or the next maintenance window) to take effect.
- **Engine version pin.** With `auto_minor_version_upgrade = true`, pin the major version only
  (`17`). A pinned minor (`17.4`) fails the next plan after RDS upgrades it; `check.engine_version_pin`
  warns.
- **Key.** A disabled or deleted key puts the instance into
  `inaccessible-encryption-credentials-recoverable`; the next plan fails the key check.
- **Storage.** `storage.allocated` cannot shrink. Storage modifications block further storage
  changes for 6 hours.
- **IAM eventual consistency.** The first apply can fail while the new monitoring role
  propagates ("IAM role ARN value is invalid"); the provider retries, and a second
  `terraform apply` completes it.
- **Shared VPC.** Subnet and security group owners are not checked; subnets shared from another
  account pass the plan-time checks.
- **Child name limits.** The log group child adds `-<type>` and the role child adds `-monitoring`
  to `name` for their `Name` tags (at most 256 characters), and alarm names add `-<key>` (at most
  255). A rendered name close to 256 characters fails in the child's own plan-time validation.

## State migration from the previous release

No `moved` or `removed` blocks are provided (standard 05). Before the first apply with this
release, run these in the stack (addresses assume the call is `module.postgres`):

1. Move clients to `master_user_secret_arn` (see the managed password caveat).
2. Log groups (the names are unchanged, so creating them would collide):

   ```bash
   terraform state rm 'module.postgres.aws_cloudwatch_log_group.this["postgresql"]'
   terraform import 'module.postgres.module.log_group["postgresql"].aws_cloudwatch_log_group.this' /aws/rds/instance/<identifier>/postgresql
   ```

   Repeat for `upgrade` and `iam-db-auth-error` where exported.
3. Expect these plan actions and accept them: the old security group `<rendered>-rds` is destroyed
   (attach `network.security_group_ids` that admit the clients first); the parameter group is
   replaced (`<identifier>-<family>`, created before the old one is destroyed); the old monitoring
   role and its managed-policy attachment are destroyed and the child role is created; the two
   metric filters and two query definitions are destroyed; the automated backup replication is
   destroyed.
4. Remove the `aws.replica` provider mapping from the module call.

## Cost

Multi-AZ doubles the instance and storage charge. Performance Insights beyond 7 days, Database
Insights advanced mode, Enhanced Monitoring (CloudWatch Logs ingestion into `RDSOSMetrics`),
provisioned IOPS and throughput, log ingestion and storage, and RDS Extended Support are charged.
Defaults: Multi-AZ, gp3 20 GiB autoscaling to 100 GiB, PI 7 days (free tier), Enhanced Monitoring
every 60 seconds, logs kept 90 days, Extended Support off.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Limits.html>.

| Quota | Default |
| --- | --- |
| DB instances per Region | 40 |
| DB subnet groups per Region | 50 |
| Subnets per DB subnet group | 20 (checked at plan) |
| DB parameter groups per Region | 50 |
| Tags per resource | 50 (module keeps 46 or fewer, checked at plan) |

## Plan-time validation

Every input rule fails `terraform plan` with a message that names the given and allowed values
(standard 08 section 8.9). Each rule has a negative run in `tests/unit.tftest.hcl`. Rules that
need a read run during plan as data source postconditions or resource preconditions; when the key,
subnets or groups are created in the same apply, those reads and checks move to apply.

| Rule | Where it is checked |
| --- | --- |
| Identity, tags, key ARN form, boundary ARN (V1 to V5) | `variable` validations |
| Subnet count, ID pattern, uniqueness (V6) | `var.network` validation |
| Subnets in one VPC and at least 2 AZs (V6, late) | Preconditions on `aws_db_subnet_group.this` (`subnet_group.tf`): the rule spans all subnet reads, and a postcondition on one `data.aws_subnet` instance sees only itself |
| Security group count, pattern, uniqueness (V7) | `var.network` validation |
| Security groups in the subnets' VPC and not `default` (V7, late) | Postconditions on `data.aws_security_group.this` |
| Port, Multi-AZ with an AZ (V8, V9) | `var.network`, `var.ha` validations |
| `ha.availability_zone` among the subnets' AZs (late, added) | Precondition on `aws_db_instance.this` |
| Engine version format (V11); available and exports exportable (V11, V24, late) | `var.database` validation; postconditions on `data.aws_rds_engine_version.this` |
| Database fields (V12 to V15) | `var.database` validations |
| Storage type, size, autoscaling maximum (V16 to V18) | `var.storage` validations |
| IOPS (V19): gp3 12000 to 64000 only from 400 GiB; io1 and io2 required, 1000 to 256000, at least 0.5 per GiB of `allocated` and, with autoscaling on, of `max_allocated`; at most 50 per GiB for io1 and 500 per GiB for io2 | `var.storage` validations. AWS allows io2 up to 1,000 IOPS per GiB on instances built on Nitro and 500 on others. The instance class name does not say reliably whether the class is Nitro, so the module applies 500 to every io2 instance. |
| Throughput (V20): gp3 only from 400 GiB, 500 to 4000 MiBps | `var.storage` validation |
| Throughput to IOPS ratio (V34): at most 0.25 MiBps per IOPS; a null `iops` counts as the 12000 gp3 baseline | `var.storage` validation |
| Dedicated log volume (V21) | `var.storage` validation |
| Backup retention, window format and length, no overlap with the maintenance window (V22, V23) | `var.backup` validations. The overlap rule sits on `backup` because a validation cannot read a local derived from its own variable (Terraform reports a cycle) |
| Maintenance window format and length (V23) | `var.maintenance` validations |
| Log exports and retention (V24, V25) | `var.logging` validations |
| Monitoring and Database Insights (V26 to V29) | `var.monitoring` validations |
| Final snapshot identifier (V30) | `var.protection` validation |
| Alarm keys, thresholds, topic ARN (V32, V33) | `var.alarms` validations |
| Key check (L1, six conditions) | Postconditions on `data.aws_kms_key.this` |
| Exact minor version with automatic minor upgrades on (O14), alarms without a topic | `check` blocks (warnings) |

### Notes on the unit tests

- The subnet and security group reads are keyed by list index, not by ID, so the plan works when
  the subnets and groups are created in the same apply.
- The late V6 checks are preconditions on `aws_db_subnet_group.this`, not postconditions in
  `data.tf` (see the table).
- The unit tests run with `override_during = plan`, which fills optional computed attributes that
  the module leaves null (`availability_zone`, `backup_window`, `iops`, `db_name`, the Performance
  Insights key and retention when PI is off, `monitoring_role_arn` when monitoring is off) with
  random mock values. The tests therefore do not assert those attributes as null; they assert the
  inputs and outputs that control them (for example `output.role_arn == null`, or the Performance
  Insights key not being the caller key when PI is off).

## AWS references

- Encryption: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Overview.Encryption.html>,
  <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Overview.Encryption.Keys.html>
- Managed master password: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-secrets-manager.html>
- TLS: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/PostgreSQL.Concepts.General.SSL.html>
- Log exports: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_LogAccess.Concepts.PostgreSQL.html>
- Enhanced Monitoring: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_Monitoring.OS.Enabling.html>
- Database Insights: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_DatabaseInsights.Considerations.html>
- Storage: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Storage.html>,
  <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PIOPS.Autoscaling.html>,
  <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PIOPS.dlv.html>
- Multi-AZ: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.MultiAZSingleStandby.html>
- Backups: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_WorkingWithAutomatedBackups.html>
- Deletion: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_DeleteInstance.html>
- Tagging: <https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_Tagging.html>
