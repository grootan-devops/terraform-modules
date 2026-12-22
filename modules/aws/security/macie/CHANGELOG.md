# Changelog: `security/macie`

Releases are tagged `aws/security/macie/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Macie account enabled in the Region, classification findings export to a caller bucket (KMS
  encrypted), and classification jobs (one-time or scheduled) keyed by name.
- Outputs the bucket policy statements for `storage/s3` instead of writing a bucket policy.
- Deferred: organization accounts, findings filters, custom data identifiers, sensitive data discovery reports.
- Recreation: changing a job's `job_type` or `name` replaces that job. Changing `findings_bucket_arn` or
  `findings_key_prefix` replaces the export configuration.
