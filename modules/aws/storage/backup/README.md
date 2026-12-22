# AWS Backup Module

Creates one AWS Backup vault encrypted with the caller's customer managed KMS key (or adopts an
existing vault that already uses that key), one backup plan with keyed rules, keyed backup
selections, and the service role AWS Backup assumes. Optional parts, each with its own switch: a
vault lock, vault notifications to a caller-owned SNS topic, copy actions to vaults in other
Regions, a restore testing plan, and CloudWatch alarms. It is the AWS Backup path of standard 03
section 3.2 for services that have no native point-in-time recovery or versioning.

### Architecture & Managed Resources

![storage/backup architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). Resource tree in text
form:

```text
caller stack
  |  application, environment, name, kms_key_arn, vault, plan, selections, ...
  v
storage/backup
  |-- aws_backup_vault.this["this"]                        <application>-<environment>-<name>, kms_key_arn
  |     |-- aws_backup_vault_lock_configuration.this["this"]  vault_lock.create
  |     `-- aws_backup_vault_notifications.this["this"]       notifications.create -> caller SNS topic
  |-- aws_backup_plan.this["this"]                         rules{key} -> vault; copy_action -> other vaults
  |     `-- aws_backup_selection.this[key]                 resources / not_resources / tag conditions
  |-- aws_backup_restore_testing_plan.this["this"]         restore_testing.create
  |     `-- aws_backup_restore_testing_selection.this[key]
  |-- module.role["this"]     (security/iam/role)          trust backup.amazonaws.com
  `-- module.alarms           (observability/cloudwatch/alarm)  AWS/Backup metrics
```

Optional single objects use `for_each` with the fixed key `"this"` (standard 05), never `count`;
collections are keyed by the caller's map keys.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_backup_vault.this["this"]` | `backup.tf` | `vault.create = true` (default) |
| `aws_backup_vault_lock_configuration.this["this"]` | `vault_lock.tf` | `vault_lock.create = true` (needs `vault.create`) |
| `aws_backup_vault_notifications.this["this"]` | `notifications.tf` | `notifications.create = true` (needs `vault.create`) |
| `aws_backup_plan.this["this"]` | `plan.tf` | `plan.create = true` (default) |
| `aws_backup_selection.this[key]` | `selection.tf` | One per `selections` key |
| `aws_backup_restore_testing_plan.this["this"]` | `restore_testing.tf` | `restore_testing.create = true` |
| `aws_backup_restore_testing_selection.this[key]` | `restore_testing.tf` | One per `restore_testing.selections` key |
| `module.role["this"]` (`security/iam/role`) | `iam.tf` | `role.create = true` (default) and a plan or restore testing plan exists |
| `module.alarms` (`observability/cloudwatch/alarm`) | `alarms.tf` | Always called; creates alarms only when `alarms.create = true` |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current` | `data.tf` | Always (inline key check, account, partition and Region checks) |
| `data.aws_backup_vault.existing["this"]` | `data.tf` | `vault.create = false` |

**Owned and referenced** (standard 08 section 8.1). Owned: the vault (or nothing, for an existing
vault), lock, notifications, plan, selections, restore testing plan and selections, role and
alarms. Referenced by ARN: the KMS key, the SNS topics, an existing vault, an existing role, copy
destination vaults, and every protected resource.

**Out of scope.** The module creates no KMS key, key policy, alias or grant, no SNS topic or topic
policy, and no destination vault (use a second instance of this module in the other Region). It
does not manage `aws_backup_vault_policy`, logically air-gapped vaults, frameworks, report plans,
global settings, Region settings (service opt-in), scan settings or advanced backup settings, and
it exposes no `region`, `timeouts`, top-level `create` or guardrail.

**Names** (standard 12; standard 12 has no Backup rows yet, a documentation follow-up):

| Object | Name | Limit and mitigation |
| --- | --- | --- |
| Vault, plan | `<application>-<environment>-<name>` | 2 to 50 of `[A-Za-z0-9_-]`. Above 50: the first 44 characters, `-`, and the first 5 hex characters of the MD5 of the full name |
| Rule | the `plan.rules` key | `^[a-z][a-z0-9_]{0,31}$` |
| Selection | the `selections` key | `^[A-Za-z0-9_.-]{1,50}$` |
| Restore testing plan | rendered name with `-` replaced by `_`, plus `_restore` | 1 to 50 of `[A-Za-z0-9_]`. A body above 42 characters becomes its first 36, `_`, and the same 5-character hash, then `_restore` |
| Restore testing selection | the `restore_testing.selections` key | `^[a-z][a-z0-9_]{0,43}$` (AWS allows `^[A-Za-z0-9_]{1,50}$`; the key also names an alarm, which must fit 64 characters) |
| Role | `<application>-<environment>-<name>-backup` | Truncated by `security/iam/role` above 64 characters |
| Alarms | `<application>-<environment>-<name>-<alarm key>` | Named by `observability/cloudwatch/alarm` |

`application` and `name` match `^[A-Za-z0-9_-]+$`. The `Name` tag always carries the full rendered
name. Do not put sensitive data in names: AWS Backup shows vault names in the console, in events
and in ARNs.

**Tags.** `local.tags` (caller `tags` first, then `Application`, `Environment`, `Name`,
`ManagedBy`) on the vault, the plan and the restore testing plan; the role and the alarms get the
same tags through their modules. Recovery points get `plan.recovery_point_tags`, then the rule's
`recovery_point_tags`, then the four governance tags last; at most 6 caller tags per rule. The
lock, notifications and selections have no `tags` argument.

**Switches** (standard 02). No top-level `create`. Per-object switches: `vault.create` (true),
`vault_lock.create` (false), `notifications.create` (false), `plan.create` (true), `role.create`
(true), `restore_testing.create` (false), `alarms.create` (false). Encryption has no switch.

**Defaults** (the same in every environment; `environment` is a label only):

| Setting | Default | Notes |
| --- | --- | --- |
| `vault.force_destroy` | `false` | `true` deletes every recovery point on destroy |
| `vault_lock` | off; `mode = "governance"` | Compliance needs `grace_period_days` 3 to 36500 and `acknowledge_immutability = true` |
| `notifications.events` | `BACKUP_JOB_COMPLETED`, `COPY_JOB_FAILED`, `RESTORE_JOB_COMPLETED`, `S3_BACKUP_OBJECT_FAILED`, `S3_RESTORE_OBJECT_FAILED`, `CONTINUOUS_BACKUP_INTERRUPTED` | Job outcomes and failures |
| `plan.rules` | `{ daily = { lifecycle = { delete_after = 35 } } }` | Recommended default, to be confirmed by the platform owner |
| Rule `schedule` | `cron(0 5 ? * * *)` | The AWS console default for a daily rule (05:00 UTC) |
| Rule `schedule_timezone` | `Etc/UTC` | |
| Rule `start_window` | `480` minutes | Minimum 60 |
| Rule `completion_window` | `10080` minutes (7 days) | |
| Rule `enable_continuous_backup` | `false` | Point-in-time recovery for supported types; retention at most 35 days |
| Rule `lifecycle.delete_after` | no default | Every caller rule sets it; only the default `daily` rule carries 35 |
| `copy_actions` | `{}` | |
| `role.s3` | `false` | Adds the S3 backup and restore managed policies |
| `restore_testing.timezone` | `Etc/UTC` | |
| `restore_testing.start_window_hours` | `24` | |
| `restore_testing.algorithm` | `LATEST_WITHIN_WINDOW` | |
| `restore_testing.recovery_point_types` | `["SNAPSHOT"]` | |
| `restore_testing.selection_window_days` | `30` | |
| `restore_testing.include_vaults` | this module's vault | |
| Restore selection `validation_window_hours` | `null` (AWS default) | `0` deletes the restored resource as soon as the restore completes |

**Alarms** (standard 03 section 3.1). Off by default. Namespace `AWS/Backup`; every alarm uses
`statistic = Sum`, `period = 3600`, `evaluation_periods = 1`,
`comparison_operator = GreaterThanOrEqualToThreshold`, default threshold `1` and
`treat_missing_data = notBreaching`. AWS Backup publishes these metrics on a best-effort basis.

| Key | Metric | Dimension | Created when |
| --- | --- | --- | --- |
| `backup_jobs_failed` | `NumberOfBackupJobsFailed` | `BackupVaultName` = this vault | `alarms.create` |
| `backup_jobs_expired` | `NumberOfBackupJobsExpired` | `BackupVaultName` = this vault | `alarms.create` |
| `recovery_points_expired` | `NumberOfRecoveryPointsExpired` | `BackupVaultName` = this vault | `alarms.create` |
| `recovery_points_partial` | `NumberOfRecoveryPointsPartial` | `BackupVaultName` = this vault | `alarms.create` |
| `copy_jobs_failed_<copy key>` | `NumberOfCopyJobsFailed` | `BackupVaultName` = destination vault name | one per copy key in `plan.rules`, with `alarms.create` |
| `restore_jobs_failed_<selection key>` | `NumberOfRestoreJobsFailed` | `ResourceType` = the selection's `protected_resource_type` | one per restore testing selection, with `alarms.create` and `restore_testing.create` |

The `BackupVaultName` dimension is corroborated only by a third-party exporter, and the copy and
restore dimensions are unverified; the sandbox test lists a `list-metrics` check that confirms
them. A copy key used in several rules must name the same destination (one alarm per key). A
`check` warns when alarms are on without `alarms.sns_topic_arn`. Each alarm description says what
to do when it fires.

**Backup and recovery** (standard 03 section 3.2). This module is the AWS Backup vault and plan.
Restore procedure: AWS Backup console > Protected resources (or Backup vaults > the vault) >
choose a recovery point > Restore, with the role this module outputs as `role_arn`, or
`aws backup start-restore-job`. Restore testing (`restore_testing`) runs scheduled restores and
deletes the restored resources after `validation_window_hours`; it is off because it costs money
and creates real resources. AWS tags restored test resources with `awsbackup-restore-test`; check
for leftovers with that tag.

**Exemptions.** S3 Files, S3 Tables and S3 Vectors are not selectable here (user decision, to be
revisited): `selections` rejects ARNs whose service is `s3files`, `s3tables` or `s3vectors`, in
`resources` and `not_resources`. This is inferred, not stated by AWS. A `"*"` selection needs tag
conditions, so it cannot silently include them either.

**KMS** (standard 03 section 3.3). `kms_key_arn` is required; key ARN or key ID (the vault gets
the ARN read back from KMS). Allowed `key_spec`: `SYMMETRIC_DEFAULT`; `key_usage`:
`ENCRYPT_DECRYPT`. The inline key check in `data.tf` rejects a disabled key, an AWS managed key
(including `aws/backup`), another key spec or usage, and a key in another account. An existing
vault must already be encrypted with this key (a vault's key cannot be changed). The key must be
in the vault's Region; the module does not check the Region, and the sandbox confirms the error.

Which data the key encrypts depends on the resource type:

| Encrypted with `kms_key_arn` (independent AWS Backup encryption) | Keep the source resource's encryption |
| --- | --- |
| S3, EFS, DynamoDB (advanced backup), Timestream, CloudFormation, VMware, SAP HANA | EBS, EC2, RDS, Aurora, DocumentDB, Neptune, FSx, Storage Gateway, Redshift |

Key policy statements the caller adds when creating the key with `security/kms` (this module does
not change the key policy):

| Effect | Principal | Action | Condition |
| --- | --- | --- | --- |
| Allow | the account root (`arn:<partition>:iam::<account>:root`), always present in `security/kms` | `kms:*` | none; lets the role's inline policy below take effect |
| Allow | the account root, or the principals that run backups | `kms:CreateGrant` | `Bool kms:GrantIsForAWSResource = true`, `StringLike kms:ViaService = backup.*.amazonaws.com`, `ForAnyValue:StringEquals kms:EncryptionContextKeys = aws:backup:backup-vault` |

Do not name this module's role in the key policy: the key exists before the role, and a key policy
that names a role created in the same apply hits IAM eventual consistency (standard 05) and a
dependency cycle. Rotate the key in place instead of swapping it; changing `kms_key_arn` replaces
the vault. A Deny for `backup-storage.amazonaws.com` (to block cross-account restore of the key's
data) is not added; `security/kms` may not express it.

**IAM role** (standard 03 section 3.4). Built with `security/iam/role`: trust
`backup.amazonaws.com`, no trust conditions. Managed policies:

| Key | Policy | When |
| --- | --- | --- |
| `backup` | `arn:<partition>:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup` | Always |
| `restores` | `arn:<partition>:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores` | `restore_testing.create` |
| `s3_backup` | `arn:<partition>:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup` | `role.s3` |
| `s3_restore` | `arn:<partition>:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore` | `role.s3` |

Inline policy `kms`: `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey` on `kms_key_arn`, and
`kms:CreateGrant` on `kms_key_arn` with the three conditions of the key policy statement above.
`role.create = false` uses `role.arn` (in the caller's partition) and adds nothing to it.

**High availability** (standard 03 section 3.5). AWS Backup is a regional service with no AZ
setting, so there is no `ha` object. The recovery path across Regions is `copy_actions` to a vault
in another Region; cold-tier recovery points are not copied across Regions or accounts.

**Logging** (standard 03 section 3.7). No log group. Backup API calls are recorded by CloudTrail,
and job events go to the notification topic and EventBridge.

**Integrations** (standard 08 section 8.2):

- **SNS.** `notifications.topic_arn` is a standard topic in this account and Region (validated).
  The topic owner adds a statement allowing `backup.amazonaws.com` `SNS:Publish`, optionally
  conditioned on `aws:SourceArn` (this vault) and `aws:SourceAccount`: in `integration/sns`, put
  this module's `vault_arn` in `publishers`. Apply the topic policy first. There is no
  module-wide `depends_on` between the two modules (it would form a cycle). If the topic is
  encrypted, its key policy must let `backup.amazonaws.com` use the key (see the
  `integration/sns` README).
- **Copy.** `copy_actions` destinations must be in this account (cross-account copy needs AWS
  Organizations and a destination vault policy, out of scope). The destination vault's key policy
  must let this account's backups use it.
- **EC2 restores** need `iam:PassRole` for the instance profile role being restored; the module
  does not add it. Add it to your own role (`role.create = false`) when you restore EC2.
- **Service opt-in.** AWS Backup protects a resource type only when it is opted in for the account
  and Region (Region settings). The module does not manage it.

### Security & Compliance Guardrails

- **Encryption at rest is mandatory.** The vault always uses `kms_key_arn`; there is no fallback
  to the AWS managed `aws/backup` key.
- **Least privilege.** The inline KMS policy names only `kms_key_arn`. The AWS managed policies
  use `Resource: "*"` in places (they cover every supported resource type); this is the documented
  AWS approach for a backup service role and the one exception to standard 03 section 3.4 in this
  module.
- **Permissions boundary.** `permissions_boundary_arn` is passed to the role. The module adds no
  SCP, RCP or deny statement.
- **Vault lock.** Off by default. Governance mode can be removed by a principal with
  `backup:DeleteBackupVaultLockConfiguration`. Compliance mode is immutable after its grace period:
  nobody, including AWS, can remove the lock, shorten retention or delete the vault before its
  recovery points expire. Compliance needs `acknowledge_immutability = true` and a grace period of
  at least 3 days. The module never locks an existing vault.
- **Destroy.** `vault.force_destroy` defaults to `false`; with recovery points in the vault,
  destroy fails until they are deleted. Setting it to `true` deletes every recovery point.
- **Wide selections.** `resources = ["*"]` without tag conditions is rejected, and a `*` is
  allowed only as the last character of an ARN.
- **Secrets.** No input carries a secret and none is `sensitive`. Names, tags and conditions are
  stored in plain text in AWS and in Terraform state.
- **Plan-time validation** (standard 08 section 8.9). Each rule has a negative test:
  - V1 `vault.create = false` needs `vault.arn`; `create = true` forbids it.
  - V2 `vault.arn` is a Backup vault ARN; the vault is in the caller's partition, Region and
    account (precondition) and uses `kms_key_arn` (postcondition).
  - V3 `vault_lock` and `notifications` need `vault.create = true`.
  - V4 Lock mode `governance` or `compliance`; governance has no grace period; compliance needs a
    grace period of 3 to 36500 days and the acknowledgement; min and max retention 1 to 36500,
    min <= max.
  - V5 Every rule and copy action sets `delete_after`; with `cold_storage_after`,
    `delete_after >= cold_storage_after + 90`.
  - V6 Continuous backup: `delete_after <= 35`, no cold storage.
  - V7 With a lock created here, each rule's `delete_after` is within the lock's min and max.
  - V8 1 to 10 rules, at most 5 copy actions per rule, at most 6 caller recovery point tags per
    rule; rule keys and copy keys match their patterns; a copy key names one destination.
  - V9 `start_window >= 60`; `schedule` is `cron(...)`.
  - V10 A selection has `resources` or conditions (`not_resources` alone is rejected); `"*"` needs
    conditions; `*` only as the last character; selections need `plan.create`.
  - V11 Per selection at most 500 ARNs in `resources` and `not_resources` (30 when any has a
    wildcard) and 30 conditions; per plan at most 100 selections, 10 with conditions.
  - V12 Condition keys start with `aws:ResourceTag/`.
  - V13 No `s3files`, `s3tables` or `s3vectors` ARN.
  - V14 Selection names match `^[A-Za-z0-9_.-]{1,50}$`.
  - V15 Notification topic: a standard (non-FIFO) SNS ARN, events non-empty and from the
    supported list, topic account and Region equal to the caller's (preconditions).
  - V16 Restore testing: a `cron(...)` schedule, 1 to 30 selections (none when off), type one of
    Aurora, DocumentDB, DynamoDB, EBS, EC2, EFS, FSx, Neptune, RDS, S3; 1 to 30 ARNs without
    wildcards, or `["*"]` with conditions; validation window 0 to 168 hours; start window 1 to 168;
    selection window 1 to 365; algorithm, recovery point types and vault lists checked.
  - V17 `role.create = false` needs `role.arn`; `create = true` forbids it; the ARN is in the
    caller's partition.
  - V18 `alarms.disabled` and `alarms.thresholds` name known keys only.
  - V19 At most 46 `tags`.
- **Not validated** (AWS enforces at apply, or the quota is adjustable): plan versions per plan,
  vaults, plans and selections per account, the key's Region, and whether the key policy grants
  what Backup needs (no data source returns a key policy).
- AWS references: developer guide <https://docs.aws.amazon.com/aws-backup/latest/devguide/whatisbackup.html>,
  encryption <https://docs.aws.amazon.com/aws-backup/latest/devguide/encryption.html>,
  security <https://docs.aws.amazon.com/aws-backup/latest/devguide/security-considerations.html>,
  vault lock <https://docs.aws.amazon.com/aws-backup/latest/devguide/vault-lock.html>,
  service roles <https://docs.aws.amazon.com/aws-backup/latest/devguide/iam-service-roles.html>,
  restore testing <https://docs.aws.amazon.com/aws-backup/latest/devguide/restore-testing.html>,
  metrics <https://docs.aws.amazon.com/aws-backup/latest/devguide/cloudwatch.html>,
  quotas <https://docs.aws.amazon.com/aws-backup/latest/devguide/aws-backup-limits.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Written for `hashicorp/aws` **6.75.0** and Terraform **1.17.3** (`terraform validate` in a scratch
copy; unit and composition tests use a mock provider). Not yet applied to AWS. The module declares no `provider` block and no `region` input; the
calling stack's provider sets the Region. Child modules: `security/iam/role` and
`observability/cloudwatch/alarm` from this repository, at the same ref.

## Usage Examples

### Minimal Working Example

```hcl
module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "backup"
  kms_key_arn = module.kms.arn

  selections = {
    orders_table = {
      resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]
    }
  }
}
```

### Complete Production Example

```hcl
module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "backup"
  kms_key_arn = module.kms.arn

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  vault_lock = {
    create             = true
    min_retention_days = 7
    max_retention_days = 400
  }

  notifications = {
    create    = true
    topic_arn = module.backup_events.arn
  }

  plan = {
    recovery_point_tags = { DataClass = "orders" }
    rules = {
      daily = {
        start_window      = 60
        completion_window = 720
        lifecycle         = { delete_after = 35 }
        copy_actions = {
          dr = {
            destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-prod-backup"
            lifecycle             = { delete_after = 35 }
          }
        }
      }
      monthly = {
        schedule  = "cron(0 6 1 * ? *)"
        lifecycle = { delete_after = 365, cold_storage_after = 30 }
      }
    }
  }

  selections = {
    tables = {
      resources     = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders*"]
      not_resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders-scratch"]
    }
    tagged = {
      resources  = ["*"]
      conditions = { string_equals = [{ key = "aws:ResourceTag/backup", value = "orders-prod" }] }
    }
  }

  role = {
    s3 = true
  }

  restore_testing = {
    create   = true
    schedule = "cron(0 8 ? * SUN *)"
    selections = {
      tables = {
        protected_resource_type = "DynamoDB"
        protected_resource_arns = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]
        validation_window_hours = 0
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["recovery_points_partial"]
  }

  tags = {
    Team = "payments"
  }
}
```

`examples/minimal` and `examples/complete` hold the same calls as runnable roots.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; `^[A-Za-z0-9_-]+$` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`; a label only | `string` | `**Required**` | Yes |
| `name` | Component name; `^[A-Za-z0-9_-]+$` | `string` | `**Required**` | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN or key ID; encrypts the vault | `string` | `**Required**` | Yes |
| `tags` | Caller tags, at most 46, no `aws:` prefix | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | Boundary for the created role | `string` | `null` | No |
| `vault` | `create` (true), `arn`, `force_destroy` (false) | `object({...})` | `{}` | No |
| `vault_lock` | `create` (false), `mode` (governance), `grace_period_days`, `min_retention_days`, `max_retention_days`, `acknowledge_immutability` (false) | `object({...})` | `{}` | No |
| `notifications` | `create` (false), `topic_arn`, `events` (set; see Defaults) | `object({...})` | `{}` | No |
| `plan` | `create` (true), `rules` (map of rule objects; default `daily`), `recovery_point_tags` | `object({...})` | `{}` | No |
| `selections` | Map of selection name to `resources`, `not_resources`, `conditions` (`string_equals`, `string_like`, `string_not_equals`, `string_not_like`: lists of `{ key, value }`) | `map(object({...}))` | `{}` | No |
| `role` | `create` (true), `arn`, `s3` (false) | `object({...})` | `{}` | No |
| `restore_testing` | `create` (false), `schedule`, `timezone`, `start_window_hours`, `algorithm`, `recovery_point_types`, `selection_window_days`, `include_vaults`, `exclude_vaults`, `selections` (map of `protected_resource_type`, `protected_resource_arns`, `conditions` with `string_equals` and `string_not_equals`, `validation_window_hours`, `restore_metadata_overrides`) | `object({...})` | `{}` | No |
| `alarms` | `create` (false), `sns_topic_arn`, `disabled`, `thresholds` | `object({...})` | `{}` | No |

Rule object (`plan.rules` values): `schedule` (`cron(0 5 ? * * *)`), `schedule_timezone`
(`Etc/UTC`), `start_window` (480), `completion_window` (10080), `enable_continuous_backup`
(false), `lifecycle` (`delete_after` required, `cold_storage_after`, `opt_in_to_archive`),
`recovery_point_tags` (`{}`), `copy_actions` (map of copy key to `destination_vault_arn` and
`lifecycle` with the same fields).

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Vault name (created or existing) | No |
| `arn` | Vault ARN (created or existing) | No |
| `name` | Vault name (created or existing) | No |
| `vault_arn` | Vault ARN; pass it to `integration/sns` `publishers` | No |
| `backup_plan_arn` | Plan ARN; `null` when `plan.create = false` | No |
| `role_arn` | Role used by the selections: created role, `role.arn`, or `null` without a plan or restore testing | No |
| `kms_key_arn` | The caller's key ARN, read back from KMS; never null | No |
| `restore_testing_plan_arn` | Restore testing plan ARN; `null` when off | No |
| `alarm_arns` | Map of alarm key to ARN; `{}` when alarms are off | No |

`vault_arn` duplicates `arn` and `restore_testing_plan_arn` is module-specific; both are additions
to the standard 04 baseline.

## Ownership and lifecycle boundaries

- **Do not rename keys.** The rule name is the `plan.rules` key, and selection names are their
  keys. Renaming a rule key replaces the rule; renaming a selection key, or changing any of its
  arguments, replaces the selection (AWS selections are immutable). Changing `application`,
  `environment` or `name` replaces the vault and the plan.
- **Consumers.** `database/dsql` calls this module as a child (`source = "../../storage/backup"`)
  and relies on `application`, `environment`, `name`, `tags`, `kms_key_arn`,
  `permissions_boundary_arn`, `vault` (`create`, `arn`), `plan.rules` (`schedule`,
  `lifecycle.delete_after`, `copy_actions`), `selections` (`resources`) and the outputs
  `kms_key_arn`, `vault_arn` and `backup_plan_arn`. Changing any of them is a breaking change for
  that module.
- **One owner per vault.** Only the instance that creates a vault manages its lock and
  notifications. An instance with `vault.create = false` adds a plan and selections to the vault
  and nothing else.
- **Apply order.** Selections and restore testing selections depend on the role module, so the
  role's policies exist before AWS Backup validates the role. IAM eventual consistency can still
  fail the first apply with an invalid-role error; re-run the apply. Apply the SNS topic policy
  before the notifications.

## Known caveats

- **Plan versions.** Every change to the plan creates a new plan version; AWS keeps at most 2,000
  versions per plan. Frequent churn in rules can hit it.
- **Cold storage and archive** apply only to resource types that support them; others ignore the
  setting.
- **Failure modes.**

  | What fails | Alarm or signal | Operator action |
  | --- | --- | --- |
  | Backup job (permissions, key policy, opt-in, resource state) | `backup_jobs_failed`, `BACKUP_JOB_COMPLETED` event | Read the job status message, fix, run an on-demand backup |
  | Job not started in the start window | `backup_jobs_expired` | Widen `start_window` or move the schedule |
  | Recovery point not deleted at end of life | `recovery_points_expired` | Check the role and lock, delete manually |
  | Partial recovery point (S3 objects) | `recovery_points_partial`, `S3_BACKUP_OBJECT_FAILED` | Fix the objects, run again |
  | Copy to another Region | `copy_jobs_failed_<key>`, `COPY_JOB_FAILED` | Check the destination key policy and lock |
  | Restore test | `restore_jobs_failed_<key>` | Check `restore_metadata_overrides` and restore permissions |
  | Disabled or deleted key | Plan fails at the inline key check | Re-enable the key; backups fail until then |

- **Quotas** (<https://docs.aws.amazon.com/aws-backup/latest/devguide/aws-backup-limits.html>):
  vaults and plans per account and Region, 2,000 plan versions per plan, 500 ARNs per selection
  (30 with wildcards), 30 conditions per selection, and concurrent jobs per account. Account
  quotas are not checked at plan time.

## Open items

- Confirm the default rule (daily, `delete_after = 35`).
- Confirm the alarm dimensions with `list-metrics` in the sandbox (copy and restore dimensions are
  unverified).
- Confirm in the sandbox that an RSA key and a key in another Region are rejected by AWS Backup.
- The notification event list is the intersection of the provider enum and the AWS developer
  guide list; the EKS and access point events of the provider enum are not accepted until the
  AWS guide lists them.
- Standard 12 has no Backup rows (documentation follow-up).
- Revisit the S3 Files, S3 Tables and S3 Vectors exemption.
