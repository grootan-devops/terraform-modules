# AWS EFS Module

Creates one Amazon EFS file system encrypted with the caller's KMS key (Regional by default, One
Zone on request; General Purpose performance mode; Elastic throughput by default), one mount target
per caller-supplied subnet in the caller's security groups, an always-present file system policy
(TLS-only Deny plus least-privilege Allows for the caller's client roles), optional access points
with an enforced POSIX identity, the EFS native backup policy (on by default) and optional
CloudWatch alarms. It is the shared file storage that compute modules mount through `dns_name` and
`access_point_arns`.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_efs_file_system.this` (encrypted with `kms_key_arn`, `generalPurpose`, throughput per `throughput`, lifecycle per `lifecycle_policy`, replication overwrite protection `ENABLED`) | `efs.tf` | Always |
| `aws_efs_mount_target.this["<label>"]` | `mount_target.tf` | One per `network.subnets` entry |
| `aws_efs_file_system_policy.this` | `policy.tf` | Always |
| `aws_efs_access_point.this["<key>"]` | `access_point.tf` | One per `access_points` entry |
| `aws_efs_backup_policy.this` (`ENABLED` or `DISABLED`) | `backup.tf` | Always |
| `module.alarms[0]` (`observability/cloudwatch/alarm`) | `alarms.tf` | `alarms.create = true` |
| `check.alarm_notifications` (warning) | `alarms.tf` | Always evaluated |
| Data sources: `aws_kms_key.this` (inline key check), `aws_caller_identity`, `aws_partition`, `aws_region`, `aws_subnet.this` (per label), `aws_security_group.this` (per index) | `data.tf` | Always |

Owned versus referenced (standard 08 section 8.1):

| Owned (created and destroyed here) | Referenced (passed in) | Not managed at all |
| --- | --- | --- |
| File system, mount targets, file system policy, access points, backup policy, alarms | KMS key (`kms_key_arn`), subnets and security groups (`network`), client roles (`client_role_arns`), SNS topic (`alarms.sns_topic_arn`) | KMS key, key policy, alias or grant; IAM roles; VPC, subnets, security groups and their rules; AWS Backup vault, plan or selection (use `storage/backup`); replica file systems; account-wide or Region-wide settings (`aws_efs_account_preferences`, the AWS Backup opt-in, the default EFS backup vault and plan, the EFS service-linked role) |

Design record (standard 08 sections 8.1 to 8.7 and 09 section 8a.0):

- **Scope.** One file system and its family. No `aws_efs_replication_configuration`: its
  destination key falls back to the AWS managed key when omitted and sits in another Region that
  the inline key check cannot read; cross-Region copies belong to `storage/backup`. It can be added
  later as an additive `replication` input with `configuration_aliases = [aws.replica]`.
- **Performance mode** is fixed to `generalPurpose` (AWS recommends it for all file systems; Max I/O
  is previous generation and is not supported with Elastic throughput or One Zone;
  [performance](https://docs.aws.amazon.com/efs/latest/ug/performance.html)).
- **Throughput** defaults to `elastic` (AWS recommended; the provider default `bursting` is
  overridden).
- **`creation_token`** is left unset. It is only an idempotency key and is ForceNew, so a
  name-derived token would replace the file system on a rename; the `Name` tag carries the name.
- **Mount targets** come from `network.subnets`, a map keyed by a static label, so the `for_each`
  keys are known at plan even when the subnet IDs come from `network/vpc` in the same apply.
- **High availability** (standard 03 section 3.5). Default `ha.multi_az = true`: a Regional file
  system (data stored across AZs) with at least two mount targets in different AZs. Clients use the
  mount target in their own AZ through `dns_name`, so give every client AZ a mount target.
  `ha.multi_az = false` creates a One Zone file system with a single mount target in
  `ha.availability_zone_name`; it does not survive the loss of that AZ
  ([accessing-fs](https://docs.aws.amazon.com/efs/latest/ug/accessing-fs.html),
  [features](https://docs.aws.amazon.com/efs/latest/ug/features.html)).
- **Provider version.** Built against `hashicorp/aws` 6.75.0. All six EFS resources are current
  (SDKv2, none marked deprecated). Argument names and types were checked against
  `terraform providers schema -json` for 6.75.0.

Failure modes (standard 08 section 8.6):

| What fails | Alarm | Operator action |
| --- | --- | --- |
| I/O near the General Purpose limit | `percent_io_limit` | Spread load across clients and directories, or request a quota increase |
| Throughput near the permitted rate | `throughput_utilization` | Raise `throughput.provisioned_mibps` or move to Elastic |
| Burst credits used up (bursting mode) | `burst_credit_balance` | Switch to Elastic or Provisioned |
| Too many client connections (quota 25,000) | `client_connections` | Reduce mounts or shard across file systems |
| AZ outage (Regional file system) | none | Clients in other AZs keep working through their own mount targets |
| AZ outage (One Zone) | none | The file system is unavailable until the AZ recovers; restore a backup to a new file system elsewhere |
| Disabled or deleted KMS key, or revoked EFS grant | none (the key check fails the next plan) | The file system becomes inaccessible shortly after; re-enable the key |
| A client role named in the policy is deleted and recreated | none | The new role is locked out; re-apply so the policy names the new role |
| Backup job failures (native policy) | none here | Owned by AWS Backup; use `storage/backup` for backup alarms |

### Security & Compliance Guardrails

- **Encryption at rest.** The file system is always encrypted (`encrypted = true`) with
  `kms_key_arn`; there is no AWS managed key fallback. EFS takes the key ARN only, so the input
  accepts `arn:<partition>:kms:<region>:<account>:key/<36-character key ID>` or
  `key/mrk-<32 hex>`; key IDs, aliases and alias ARNs fail at plan. The module never creates a key,
  key policy, alias or grant. EFS encrypts file data with the caller's key and file system metadata
  (names, directory contents) with the AWS managed `aws/elasticfilesystem` key; that internal use is
  not selectable ([EFSKMS](https://docs.aws.amazon.com/efs/latest/ug/EFSKMS.html)). `kms_key_id` is
  ForceNew: rotate key material, never swap the key.
- **Inline key check** (`data.tf`, standard 03 section 3.3). Postconditions on
  `data.aws_kms_key.this`: enabled; `key_manager = CUSTOMER`; `key_spec` in `["SYMMETRIC_DEFAULT"]`
  (EFS accepts only symmetric customer managed keys); `key_usage = ENCRYPT_DECRYPT`; key in the
  caller's account; and, specific to this module, the key's partition and Region equal the
  provider's (KMS keys are Regional). No data source returns a key policy, so the module cannot
  verify the statements in [Caller key policy statements](#caller-key-policy-statements).
- **Encryption in transit.** The file system policy always starts with `DenyInsecureTransport`
  (`Deny`, any principal, `elasticfilesystem:*` on the file system ARN when
  `aws:SecureTransport = false`). Clients must mount with the EFS mount helper `tls` option
  ([encryption-in-transit](https://docs.aws.amazon.com/efs/latest/ug/encryption-in-transit.html)).
  The statement cannot be removed or replaced.
- **Logging** (standard 03 section 3.7 does not apply). EFS has no log delivery argument, so the
  module creates no log group and has no `logging` input. The EFS mount helper writes its logs on
  the client host, and IAM-authorised connections are logged to CloudTrail
  ([iam-access-control-nfs-efs](https://docs.aws.amazon.com/efs/latest/ug/iam-access-control-nfs-efs.html)).
- **Client access** (standard 08 section 8.2). `client_role_arns` builds one `Allow` per distinct
  (access level, access point) pair: `read` = `ClientMount`, `write` = + `ClientWrite`, `root` = +
  `ClientRootAccess`
  ([iam-access-control-nfs-efs](https://docs.aws.amazon.com/efs/latest/ug/iam-access-control-nfs-efs.html)).
  Every `Allow` names fixed role ARNs (never `*`), the file system ARN, and requires
  `elasticfilesystem:AccessedViaMountTarget = true`; a binding to an access point adds
  `StringEquals elasticfilesystem:AccessPointArn`. Fixed principals plus that condition make the
  policy non-public
  ([access-control-block-public-access](https://docs.aws.amazon.com/efs/latest/ug/access-control-block-public-access.html)).
  `bypass_policy_lockout_safety_check` is always `false`.
- **No anonymous access.** An explicit policy replaces the EFS default policy, which allows
  anonymous access through any mount target. With this module's policy, clients mount with IAM
  authorization (`-o tls,iam`) and need `ClientMount` from this policy or from their own identity
  policy. Never remove `policy.tf`: destroying the policy restores the default policy.
- **Access points** enforce a POSIX identity (`posix_user` is required) and, optionally, a root
  directory created with the given owner and permissions
  ([efs-access-points](https://docs.aws.amazon.com/efs/latest/ug/efs-access-points.html)). Binding a
  client to an access point whose uid or gid is 0 requires `access = "root"`
  ([enforce-identity-access-points](https://docs.aws.amazon.com/efs/latest/ug/enforce-identity-access-points.html)).
  An identity policy that allows `elasticfilesystem:Client*` without an access point condition
  bypasses the binding (an allow in either policy is enough); the module adds no paired Deny.
- **Network** (standard 08 section 8.3). The module creates no security group: mount targets use
  the caller's 1 to 5 groups in `network.security_group_ids`, and the VPC default group is rejected
  (late check). This departs on purpose from the plan's Integration Matrix (module-owned group with
  a `security_group_id` output): the stack owns network rules. Mount targets have no public IP.
  Caller rules ([network-access](https://docs.aws.amazon.com/efs/latest/ug/network-access.html)):
  mount target group inbound TCP 2049 from the client group; client group outbound TCP 2049 to
  the mount target group.
- **EFS Endpoints** (the regional network path outside a VPC). The module grants nothing for it and
  every client `Allow` requires a mount target. AWS denies that path by default unless identity
  policies grant the `elasticfilesystem-endpoint` actions as well; the module adds no deny
  (standard 03 section 3.4, no deny-bans), so control it with identity policies and SCPs
  ([efs-networking-endpoint-permissions](https://docs.aws.amazon.com/efs/latest/ug/efs-networking-endpoint-permissions.html)).
- **IAM** (standard 03 section 3.4). The module creates no role, so there is no
  `permissions_boundary_arn` and no `role_arn` output. The EFS service-linked role
  (`AWSServiceRoleForAmazonElasticFileSystem`) is created by AWS. No guardrails.
- **Secrets.** None: no input or state value is secret. Do not put sensitive text in tags, names or
  access point paths ([data-protection](https://docs.aws.amazon.com/efs/latest/ug/data-protection.html)).
- **Environment** is a label only; no default or check reads it.
- **Deployer permissions** (read from the provider source calls; compare with the EFS service
  authorization reference before use): `elasticfilesystem:CreateFileSystem`, `DescribeFileSystems`,
  `UpdateFileSystem`, `PutLifecycleConfiguration`, `DescribeLifecycleConfiguration`,
  `UpdateFileSystemProtection`, `PutBackupPolicy`, `DescribeBackupPolicy`, `PutFileSystemPolicy`,
  `DescribeFileSystemPolicy`, `DeleteFileSystemPolicy`, `CreateMountTarget`, `DescribeMountTargets`,
  `ModifyMountTargetSecurityGroups`, `DeleteMountTarget`, `CreateAccessPoint`,
  `DescribeAccessPoints`, `DeleteAccessPoint`, `DeleteFileSystem`, `TagResource`, `UntagResource`,
  `ListTagsForResource`; `ec2:DescribeSubnets`, `ec2:DescribeSecurityGroups`; the KMS actions in KP1;
  `iam:CreateServiceLinkedRole` the first time EFS is used in the account; `cloudwatch:PutMetricAlarm`
  and related actions when alarms are on.
- AWS security overview for the service:
  [security-considerations](https://docs.aws.amazon.com/efs/latest/ug/security-considerations.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.16.0. The unit tests use
`override_during` and need Terraform 1.11 or later; the module itself needs 1.9. The module
declares no `provider` block and no `region` input; the calling stack's provider sets the Region.
Child module: `observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "efs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "shared"
  kms_key_arn = module.kms.arn

  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "az${index}" => id }
    security_group_ids = [aws_security_group.efs.id]
  }
}
```

### Complete Production Example

```hcl
module "efs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms.arn

  tags = {
    CostCentre = "platform"
  }

  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "az${index}" => id }
    security_group_ids = [aws_security_group.efs.id]
  }

  throughput = { mode = "elastic" }

  lifecycle_policy = {
    transition_to_ia      = "AFTER_30_DAYS"
    transition_to_archive = "AFTER_180_DAYS"
  }

  access_points = {
    app = {
      posix_user = { uid = 1000, gid = 1000 }
      root_directory = {
        path          = "/data"
        creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" }
      }
    }
  }

  client_role_arns = {
    app       = { arn = module.app_role.arn, access = "write", access_point_key = "app" }
    reporting = { arn = module.reporting_role.arn }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { percent_io_limit = 80 }
  }
}
```

Runnable copies, including the `security/kms` key with KP1 and KP2 and the caller-owned mount
target security group, live in `examples/minimal` and `examples/complete`. Replace `<version>` with
the release tag your stack pins. Mount with the EFS mount helper:
`sudo mount -t efs -o tls,iam,accesspoint=<access point id> <file system id>:/ /mnt/data`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. `^[A-Za-z0-9_-]{1,64}$`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name `<application>-<environment>-<name>` (the `Name` tag). `^[A-Za-z0-9_-]{1,64}$`. A rename does not replace the file system. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric KMS key ARN (ARN only, `key/<id>` or `key/mrk-<hex>`) in the caller's account, Region and partition. ForceNew. | `string` | **Required** | Yes |
| `network` | `subnets`: map of static label (`^[a-z][a-z0-9-]{0,31}$`) to subnet ID (`subnet-...`), at least 1, one per AZ, one VPC. `security_group_ids`: 1 to 5 caller-owned group IDs (`sg-...`) in that VPC, not the default group. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46; keys 1 to 128 characters, not `aws:` in any case; values at most 256; Unicode letters, digits, spaces and `_ . : / = + - @` only. Governance tags win. | `map(string)` | `{}` | No |
| `ha` | `multi_az` (`true`: Regional, at least 2 subnets in different AZs), `availability_zone_name` (`null`; required with `multi_az = false`, then exactly 1 subnet in that AZ). ForceNew. | `object({...})` | `{}` | No |
| `throughput` | `mode` (`elastic` default, `bursting`, `provisioned`), `provisioned_mibps` (`null`; at least 1 with `provisioned`, null otherwise). | `object({...})` | `{}` | No |
| `lifecycle_policy` | `transition_to_ia` (`AFTER_30_DAYS`), `transition_to_archive` (`NONE`), `transition_to_primary_storage_class` (`AFTER_1_ACCESS`). IA and archive take `AFTER_1_DAY`, `AFTER_7_DAYS`, `AFTER_14_DAYS`, `AFTER_30_DAYS`, `AFTER_60_DAYS`, `AFTER_90_DAYS`, `AFTER_180_DAYS`, `AFTER_270_DAYS`, `AFTER_365_DAYS` or `NONE`; primary takes `AFTER_1_ACCESS` or `NONE`. `NONE` turns a transition off. Archive needs IA, a later archive than IA, Elastic and a Regional file system. | `object({...})` | `{}` | No |
| `access_points` | Map of key (`^[a-z][a-z0-9]{0,31}$`) to `{ posix_user = { uid, gid, secondary_gids ([], at most 16) }, root_directory = null or { path, creation_info = { owner_uid, owner_gid, permissions } } }`. IDs 0 to 4294967295; path starts with `/`, at most 100 characters and 4 components, no component starting with `.`, none of `` $ # < > ; ` \| & ? { } ^ * `` or newline; permissions `^[0-7]{3,4}$`. Every change replaces the access point. | `map(object({...}))` | `{}` | No |
| `client_role_arns` | Map of label (`^[a-z][a-z0-9_-]{0,63}$`) to `{ arn (IAM role ARN, any account), access (read default, write, root), access_point_key (null or an `access_points` key) }`. Each ARN once; a binding to an access point with uid or gid 0 needs `root`. | `map(object({...}))` | `{}` | No |
| `backup` | `enabled` (`true`): EFS native backup policy `ENABLED`, or `DISABLED` with `false`. | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (null; SNS topic ARN), `disabled` (set of keys), `thresholds` (key to number). Keys in the [Alarms](#alarms) table. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | File system ID (`fs-...`). | No |
| `arn` | File system ARN; pass it to `storage/backup` selections. | No |
| `name` | Rendered name `<application>-<environment>-<name>` (the `Name` tag). | No |
| `kms_key_arn` | The caller's key, read back by the inline key check. Never null. | No |
| `dns_name` | `<fs-id>.efs.<region>.amazonaws.com` (known after apply). Resolves to the mount target in the client's AZ. | No |
| `endpoint` | Same value as `dns_name` (standard 04 baseline name). | No |
| `mount_target_ids` | `network.subnets` label to mount target ID. | No |
| `access_point_ids` | Access point key to ID; `{}` when none. | No |
| `access_point_arns` | Access point key to ARN; `{}` when none. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `role_arn` (no role), no `security_group_id` (no group) and no `backup_plan_arn` (the
native policy uses the AWS Backup default plan; see [Backup and restore](#backup-and-restore)).

## Caller key policy statements

The module never changes the key policy. On create and on `PutLifecycleConfiguration`, EFS calls
KMS with the calling principal's credentials (forward access sessions), so the applying role needs
key access, and the key policy must let the EFS service use the key
([encryption-at-rest](https://docs.aws.amazon.com/efs/latest/ug/encryption-at-rest.html),
[EFSKMS](https://docs.aws.amazon.com/efs/latest/ug/EFSKMS.html)). `<region>` is the file system's
Region and `<account>` the account ID.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | The role that runs Terraform | `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt`, `kms:GenerateDataKeyWithoutPlaintext` (optional `kms:Encrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`) | AWS shows `kms:ViaService = elasticfilesystem.<region>.amazonaws.com` and `kms:CallerAccount = <account>` | The account root statement of `security/kms` plus the same actions in the role's identity policy; or `key_user_arns` and `grant_user_arns` (those statements carry no `ViaService` condition) |
| KP2 | Service `elasticfilesystem.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey`, `kms:CreateGrant` (`security/kms` splits `CreateGrant` with `kms:GrantIsForAWSResource = true`) | `source_accounts = ["<account>"]`. AWS does not document `aws:SourceAccount`, `aws:SourceArn` or an encryption context for EFS; unconfirmed until the sandbox test | `service_principals = { efs = { service = "elasticfilesystem.amazonaws.com", actions = [...], source_accounts = [...] } }` |
| KP3 | Client roles (`client_role_arns`) | None. EFS encrypts and decrypts transparently; no client grant is documented | n/a | Inferred; the sandbox test mounts with a role that has no KMS access |
| KP4 | Module roles | None (the module creates no role) | n/a | n/a |

Do not name client roles in the key policy in the same apply that creates them (standard 05, IAM
eventual consistency). The file system ARN does not exist before the key is used, so `aws:SourceArn`
has no usable value.

## Alarms

Off by default (`alarms.create = false`). Namespace `AWS/EFS`, dimension `FileSystemId`,
`treat_missing_data = notBreaching`, 3 of 3 evaluation periods. Names are
`<application>-<environment>-<name>-<key>`. Renaming a key is a breaking change. Unknown keys in
`thresholds` or `disabled` fail at plan; the key set depends on `throughput.mode`. With
`sns_topic_arn = null` the alarms have no actions and a `check` warns.

| Key | Metric (statistic, period) | Default threshold | Present when | Action in the description |
| --- | --- | --- | --- | --- |
| `percent_io_limit` | `PercentIOLimit` (Average, 300 s) | `>= 90` percent | Always (General Purpose mode) | Spread load, or request a quota increase |
| `throughput_utilization` | Metric math `(m1/PERIOD(m1))*100/m2`, `m1` `MeteredIOBytes` Sum, `m2` `PermittedThroughput` Average, 300 s | `>= 80` percent | Always | Raise provisioned throughput or move to Elastic |
| `burst_credit_balance` | `BurstCreditBalance` (Minimum, 300 s) | `<= 0` bytes | `throughput.mode = "bursting"` only | Switch to Elastic or Provisioned |
| `client_connections` | `ClientConnections` (Sum, 60 s) | `>= 20000` | Always (quota 25,000) | Reduce mounts or shard |

AWS gives no numeric threshold for `PercentIOLimit`, `BurstCreditBalance` or `ClientConnections`;
these defaults are design choices. 80 percent for throughput is AWS's signal for a
throughput-constrained file system
([performance](https://docs.aws.amazon.com/efs/latest/ug/performance.html),
[efs-metrics](https://docs.aws.amazon.com/efs/latest/ug/efs-metrics.html),
[monitoring-metric-math](https://docs.aws.amazon.com/efs/latest/ug/monitoring-metric-math.html)).
Not alarmed: `TimeSinceLastSync` (no replication), `StorageBytes` and the I/O byte metrics (no AWS
threshold), backup job failures (`storage/backup` owns those).

## Backup and restore

Recovery (standard 03 section 3.2) uses the EFS native backup policy: `aws_efs_backup_policy.this`
always exists and is `ENABLED` unless `backup.enabled = false`; destroying it sets `DISABLED`.
Automatic backups go to the default vault `aws/efs/automatic-backup-vault` under the AWS Backup
default plan (daily, 35-day retention), which EFS creates and which cannot be deleted
([awsbackup](https://docs.aws.amazon.com/efs/latest/ug/awsbackup.html),
[automatic-backups](https://docs.aws.amazon.com/efs/latest/ug/automatic-backups.html)). The policy
takes only a status, so there are no vault, plan or retention inputs here. EFS tags the file
system `aws:elasticfilesystem:default-backup = enabled`; that AWS tag is not set by the module.

Using `storage/backup` instead (your own vault, your key, your retention, cross-Region or
cross-account copies): set `backup = { enabled = false }` here and pass `module.efs.arn` to
`storage/backup` `selections`, for example `selections = { efs = { resources = [module.efs.arn] } }`.
Do not run both: two backup streams double the cost. The composition test
`tests/compositions/efs-network` builds this path.

Limits:

- Retention and schedule of the native policy are those of the default plan; change them in AWS
  Backup, not here. The default vault denies deleting recovery points; deleting the file system
  leaves its backups until retention ends.
- The key that encrypts the default vault is not stated in the AWS pages read. If backups must be
  encrypted with your key, use `storage/backup` (EFS supports independent AWS Backup encryption).
- AWS Backup is not available in every Region that has EFS; whether `ENABLED` fails there is not
  documented. The sandbox test applies it in the target Region.
- Backups of files that change during the job can be inconsistent; pause writers or schedule
  around the backup window. Restores run at up to 1,500 files per second or 200 MBps and return
  all files to Standard storage.
- One Zone file systems have automatic backups on at create; the explicit policy keeps that state
  under Terraform.

Restore procedure (standard 08 section 8.5): in AWS Backup, restore a recovery point of this file
system to a new or the existing file system (full or item-level). A restored new file system is
not in this module's state: import it, or copy the data back and cut over. Schedule a restore test.

## Integration

- **Producers.** `security/kms` (`arn` to `kms_key_arn`, with KP1 and KP2); `network/vpc`
  (`subnet_ids["private"]` turned into the `network.subnets` map by a `for` expression keyed by a
  stable label; only the list length must be known at plan); a caller-owned security group; client
  roles from `security/iam/role` in the caller's stack; `integration/sns` for
  `alarms.sns_topic_arn` (its topic policy allows `cloudwatch.amazonaws.com` to publish).
- **Consumers** read `dns_name` (or `endpoint`), `access_point_arns` (for example an ECS task
  definition `efsVolumeConfiguration` with IAM authorization and transit encryption) and `arn`
  (`storage/backup` selections).
- Mounting with IAM authorization or through an access point needs the EFS mount helper
  ([mounting-IAM-option](https://docs.aws.amazon.com/efs/latest/ug/mounting-IAM-option.html),
  [mounting-access-points](https://docs.aws.amazon.com/efs/latest/ug/mounting-access-points.html)).
- **Same account versus cross account.** A same-account role needs an allow in this policy or in
  its identity policy; a cross-account role needs both.

## Known caveats and recreation risks

- **ForceNew:** `kms_key_arn`, `ha` (Regional versus One Zone and the zone name) and the
  performance mode replace the file system **and its data**. A subnet change replaces that mount
  target; any access point change replaces the access point. Backups (35 days in the default plan)
  are the recovery path.
- **No deletion protection.** EFS has no deletion protection setting; `terraform destroy` or a
  replacement deletes the data. Terraform removes access points and mount targets first.
- **Mount target labels** are part of state. Do not derive them from an ordering that can change
  (a reordered AZ list recreates mount targets, a short loss of access per AZ).
- **TLS Deny cuts non-TLS clients** as soon as the policy applies (policy changes take several
  minutes to take effect;
  [create-file-system-policy](https://docs.aws.amazon.com/efs/latest/ug/create-file-system-policy.html)).
  Remount existing clients with `-o tls` first.
- **IAM eventual consistency** (standard 05). A role created in the same apply and named in
  `client_role_arns` can fail the policy with an invalid-principal error; the provider retries for
  2 minutes, then re-run `terraform apply`. A role named in the policy that is deleted and recreated
  is locked out until the policy is re-applied
  ([security_iam_resource-based-policy-examples](https://docs.aws.amazon.com/efs/latest/ug/security_iam_resource-based-policy-examples.html)).
- **Provisioned throughput:** after switching to provisioned or lowering the amount, switching back
  or decreasing is blocked for 24 hours; the apply fails with an AWS error.
- **Late checks.** Subnet and group IDs created in the same apply are unknown at plan; the checks
  that read them (one VPC, one subnet per AZ, groups in that VPC and not the default group, One Zone
  AZ match) then run at apply.
- **Lifecycle defaults changed** from the previous version (see `CHANGELOG.md`).
- **One Zone AZ support** varies by Region and is not validated; AWS rejects unsupported AZs
  ([features](https://docs.aws.amazon.com/efs/latest/ug/features.html)).

## Cost

- Elastic throughput bills for the data and metadata read and written; watch `MeteredIOBytes` and
  the `throughput_utilization` alarm, or use provisioned throughput for steady high load
  ([performance](https://docs.aws.amazon.com/efs/latest/ug/performance.html)).
- Infrequent Access and Archive cost less to store but charge per read; Archive has a 90-day
  minimum and higher retrieval cost, so it is off by default
  ([lifecycle-management-efs](https://docs.aws.amazon.com/efs/latest/ug/lifecycle-management-efs.html)).
- Native backups are billed as AWS Backup storage.

## Quotas and limits

Checked at plan or by a late check: 1 mount target per AZ, 1 VPC per file system, 5 security groups
per mount target, 50 tags per resource (46 for callers), 20,000 characters per file system policy,
16 secondary gids per access point. Not checked (account quotas, some adjustable; see
[limits](https://docs.aws.amazon.com/efs/latest/ug/limits.html)): file systems per Region, access
points per file system, 25,000 client connections per file system, provisioned throughput maximum
per Region, General Purpose I/O operation limits.
