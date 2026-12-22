# Changelog: `security/guardduty`

Releases are tagged `aws/security/guardduty/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. One GuardDuty detector per Region, a managed set of features with runtime agent options,
  and an S3 findings export encrypted with the caller's KMS key.
- Outputs the bucket policy statements for `storage/s3` instead of writing a bucket policy.
- Deferred: organization accounts, threat intel and IP sets, filters, EventBridge routing.
- Recreation: changing `findings_bucket_arn` or `kms_key_arn` replaces the publishing destination. The detector is not recreated by input changes.
