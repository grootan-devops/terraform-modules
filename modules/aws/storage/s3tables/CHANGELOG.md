# Changelog: `storage/s3tables`

Releases are tagged `aws/storage/s3tables/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one S3 table bucket named `<application>-<environment>-<name>`, encrypted by default
  with the caller's `kms_key_arn` (SSE-KMS) and checked inline (enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same Region).
- Unreferenced file removal settings (`table_bucket.maintenance`) and `force_destroy` (default
  `false`).
- Namespaces from `namespaces`, named exactly as given (`[a-z0-9_]`, no `aws` prefix).
- Optional authoritative bucket policy (`bucket_policy.create`, off by default): `Readers`,
  `Writers` and caller statements limited to named `s3tables:` actions and non-`*` principals.
- Alarm `putrows_commit_blocked` through `observability/cloudwatch/alarm` (`alarms.create`, off by
  default).
- Outputs `id`, `arn`, `name`, `kms_key_arn`, `namespaces`, `owner_account_id`,
  `reader_policy_json`, `writer_policy_json`, `alarm_arns`.
- Plan-time checks: rendered name at most 63 characters with no reserved prefix or suffix;
  bucket policy at most 20480 bytes.

### Recreation notes

- Changing `application`, `environment` or `name` recreates the bucket and changes its ARN. The
  delete fails while tables exist unless `force_destroy = true`, which deletes every table. Update
  key policies (KP1) and replication configurations that name the old ARN.
- Removing a namespace from `namespaces` deletes it; S3 Tables rejects the delete while it holds
  tables.
- Changing `kms_key_arn` changes the default for new tables only; existing tables keep their key.
- Renaming an alarm key recreates that alarm.
