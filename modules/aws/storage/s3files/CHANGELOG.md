# Changelog: `storage/s3files`

Releases are tagged `aws/storage/s3files/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one Amazon S3 Files file system linked to a caller bucket (optionally a prefix),
  encrypted with the caller's `kms_key_arn` and checked inline (enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account) plus a same-Region check.
- Service role through `security/iam/role` (always created), trusted only by S3 Files file systems
  in the caller's account and Region.
- Mount targets from `network.mount_targets`, access points from `access_points`, and an opt-in
  synchronization override (`synchronization.create`).
- Required, non-empty `clients`: a module-written file system policy with one Allow per client role
  and, with `access_point_key`, a paired Deny on every other access point.
- Output `client_policy_json` (identity policies per access level for the caller to attach).
- Alarms `export_failures`, `import_failures` and `lost_and_found_files` through
  `observability/cloudwatch/alarm` (`alarms.create`, off by default).
- Outputs `id`, `arn`, `name`, `kms_key_arn`, `role_arn`, `mount_target_ids`, `access_point_ids`,
  `access_point_arns`, `client_policy_json`, `alarm_arns`.

### Recreation notes

- Changing `bucket_arn`, `kms_key_arn`, `file_system.prefix` or anything that changes the service
  role ARN recreates the file system, and with it every mount target, access point, the file
  system policy and the synchronization configuration. Clients lose their mounts and unexported
  changes are lost: wait for `PendingExports` to reach 0 first.
- Changing a mount target's `subnet_id` recreates that mount target.
- Changing any field of an access point recreates that access point and changes its ARN, which
  rewrites the file system policy statements that name it.
- Renaming an alarm key recreates that alarm.
