# Changelog: `storage/s3tables-replication`

Releases are tagged `aws/storage/s3tables-replication/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: bucket-level replication (`bucket_replication.create`, off by default) and
  table-level replication (`table_replications`) from one source table bucket to 1 to 5
  destinations in any account or Region.
- Replication role `<application>-<environment>-<name>-replication` through `security/iam/role`,
  trusting `replication.s3tables.amazonaws.com`, with an inline least-privilege policy and an
  optional permissions boundary.
- Source key checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`,
  same account, same Region as the source bucket).
- Alarm `replication_failed` (`alarms.create`, off by default). It has data only when replication
  metrics are enabled outside this module.
- Outputs `id`, `arn`, `name`, `role_arn`, `kms_key_arn`, `destination_table_bucket_arns`,
  `alarm_arns`.
- Plan-time checks: destination keys in their bucket's Region, distinct destinations, no
  destination equal to the source, tables in the source bucket, at most 5 destinations per rule,
  every destination used, something to replicate.

### Recreation notes

- Changing `application`, `environment` or `name` recreates the role and changes its ARN. Update
  destination bucket policies and key policies that name the old role first.
- Changing `source_table_bucket_arn` recreates the replication configurations.
- Renaming a `table_replications` key recreates that configuration.
- Renaming an alarm key recreates that alarm.
