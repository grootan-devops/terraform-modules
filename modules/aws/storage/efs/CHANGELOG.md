# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `storage/efs` to the AWS module standard. No backward compatibility is kept and
no `moved` or `removed` blocks are provided (standard 05). Bump the major version (or the minor
version while pre-1.0). Read the migration notes before upgrading an existing file system.

### Breaking changes: inputs

- `vpc_id`, `subnet_ids` (list) and `security_group_ids` are replaced by `network`:
  `subnets` (map of static label to subnet ID) and `security_group_ids` (1 to 5 caller-owned
  groups, never the VPC default group).
- `allowed_security_group_ids`, `allowed_cidr_blocks` and the module-created security group are
  removed. The caller owns the mount target security groups. This departs on purpose from the
  plan's Integration Matrix, which has each VPC consumer create its own group.
- `allowed_client_role_arns` (list; every role got `ClientMount`, `ClientWrite` and
  `ClientRootAccess`) becomes `client_role_arns`, a map of `{ arn, access, access_point_key }`.
  The default access is `read` (`ClientMount` only); root access is granted only with
  `access = "root"`.
- `performance_mode` is removed; the module always uses `generalPurpose`.
- `throughput_mode` and `provisioned_throughput_in_mibps` become `throughput.mode` (default stays
  `elastic`) and `throughput.provisioned_mibps`.
- `transition_to_ia` (default `AFTER_7_DAYS`) and `transition_to_archive` (default
  `AFTER_30_DAYS`) become `lifecycle_policy` with new defaults: IA after 30 days, Archive off
  (`NONE`), back to Standard after 1 access. `NONE` turns any transition off.
- `enable_backup` becomes `backup.enabled` (default stays `true`).
- `name` is required. `environment` accepts only `dev`, `staging` or `prod`. `application` and
  `name` accept 1 to 64 characters from `A-Z a-z 0-9 _ -`.
- `kms_key_arn` accepts a key ARN only (`key/<id>` or `key/mrk-<hex>`); alias ARNs are rejected.
  The key is checked at plan: enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`,
  same account, same Region and partition.
- `access_points`: `posix_user` is required; `root_directory` needs both `path` and
  `creation_info`; keys must match `^[a-z][a-z0-9]{0,31}$`; the old default path `/<key>` is gone.
- `tags` is capped at 46 entries and limited to the EFS tag character set.
- Added: `ha` (Regional by default, One Zone with `multi_az = false` and `availability_zone_name`)
  and `alarms` (off by default).
- Provider constraint `>= 6.0.0, < 7.0.0` becomes `>= 6.75.0` with no upper bound.

### Breaking changes: behaviour and resources

- `aws_security_group.this` is destroyed. Files `main.tf`, `security.tf` and `iam.tf` are replaced
  by `efs.tf`, `mount_target.tf`, `policy.tf`, `access_point.tf`, `backup.tf`, `alarms.tf` and
  `data.tf`.
- Mount target keys change from the subnet ID to the caller's label, so **every mount target is
  recreated**: a short loss of NFS access per AZ during the apply.
- Tag merge order flips: governance tags (`Application`, `Environment`, `Name`,
  `ManagedBy = "Terraform"`) now win over caller tags; `ManagedBy` is new.
- File system policy: the Deny statement is now `DenyInsecureTransport` and names
  `elasticfilesystem:*` and the file system ARN (it was `DenyUnsecureTransport` with `*`); the single
  `AllowClientMountAndWrite` statement is replaced by one statement per access level and access
  point (`ClientRead`, `ClientWrite<key>`, ...).
- `creation_token` is no longer set from the rendered name. Existing state keeps the old token, so
  the upgrade shows no diff for it, and a later rename of `name` no longer replaces the file system.
- Outputs: `security_group_id` is removed; `mount_target_ids` is keyed by the caller's label;
  `access_points` (map of objects) is replaced by `access_point_ids` and `access_point_arns`. Added
  `name`, `kms_key_arn`, `endpoint` and `alarm_arns`. `id`, `arn` and `dns_name` are unchanged.
- No replication resource and no account-wide or Region-wide resources are managed.

### Migration notes

1. **Keep the same key.** `kms_key_id` is ForceNew. Pass the key ARN the file system already uses
   (`aws efs describe-file-systems --file-system-id <id> --query 'FileSystems[0].KmsKeyId'`). An
   alias ARN or a different key replaces the file system and deletes its data.
2. **Keep the file system type.** A Regional file system stays `ha.multi_az = true` (default). An
   existing One Zone file system needs `ha = { multi_az = false, availability_zone_name = <its AZ> }`
   or it is replaced.
3. **Performance mode.** A file system created with `maxIO` is replaced (the module only supports
   `generalPurpose`). Migrate its data to a new file system first.
4. **Security groups.** Create the mount target group in your stack before the upgrade (inbound TCP
   2049 from your clients) and pass it in `network.security_group_ids`. The old module group is
   destroyed in the same apply.
5. **Mount targets** are recreated with the new label keys. Plan a maintenance window; clients
   reconnect when the new mount targets are available. Use stable labels such as
   `{ for index, id in <subnet list> : "az${index}" => id }` with a list whose order does not change.
6. **Clients.** Map each former `allowed_client_role_arns` entry to `client_role_arns` with the
   access it needs (`access = "root"` reproduces the old grant). Clients must mount with
   `-o tls,iam`; anonymous access is not allowed.
7. **Lifecycle.** Set `lifecycle_policy` explicitly to keep the old transitions, for example
   `{ transition_to_ia = "AFTER_7_DAYS", transition_to_archive = "AFTER_30_DAYS" }` (archive then
   needs Elastic throughput and a Regional file system).
8. **Backups into your own vault.** Set `backup = { enabled = false }` and select `module.efs.arn`
   in `storage/backup`.
