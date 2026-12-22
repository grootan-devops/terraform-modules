# Changelog: `storage/s3tables-table`

Releases are tagged `aws/storage/s3tables-table/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one Apache Iceberg table in an S3 table bucket, named exactly as given
  (`[a-z0-9_]`), in a namespace named exactly as given.
- Encryption: inherits the bucket key (`kms_key_arn`, required) by default, or uses
  `encryption.kms_key_arn`. The effective key is checked inline (enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same Region).
- Compaction and snapshot management settings (`maintenance`), with AWS defaults.
- Optional Iceberg schema at creation (`iceberg.fields`, `iceberg.properties`).
- Optional authoritative table policy (`table_policy.create`, off by default).
- Alarm `putrows_commit_blocked` for this table (`alarms.create`, off by default).
- Outputs `id`, `arn`, `name`, `namespace`, `table_bucket_arn`, `kms_key_arn`,
  `warehouse_location`, `reader_policy_json`, `writer_policy_json`, `alarm_arns`.
- Plan-time checks: bucket and key in the caller's account and Region; table policy at most 20480
  bytes; Iceberg field types from the Iceberg primitive set.

### Recreation notes

- Setting or changing `encryption.kms_key_arn` on an existing table recreates the table and
  deletes its data. Setting it back to `null` keeps the current key.
- Any change to `iceberg` recreates the table and deletes its data.
- Changing `table_bucket_arn` recreates the table. Changing `name` or `namespace` renames or moves
  it in place.
- Renaming an alarm key recreates that alarm.
