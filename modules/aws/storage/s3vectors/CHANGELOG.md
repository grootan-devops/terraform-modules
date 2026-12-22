# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module `storage/s3vectors`: vector bucket encrypted with the caller's KMS key, indexes keyed
  by index name, authoritative bucket policy (TLS-only deny, `ReaderRoles`, `WriterRoles`, caller
  statements), and `reader_policy_json` / `writer_policy_json` outputs.
- Recreation: changing `name`, `application`, `environment` or `kms_key_arn` replaces the bucket and
  every index; changing an index field or renaming an `indexes` key replaces that index and deletes
  its vectors.
- No alarms: AWS documents no CloudWatch metrics for S3 Vectors.
