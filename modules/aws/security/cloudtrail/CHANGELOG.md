# Changelog: `security/cloudtrail`

Releases are tagged `aws/security/cloudtrail/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. One multi-Region CloudTrail trail with KMS encryption, log file validation, one management
  event selector and optional S3 object and Lambda data events.
- Outputs the bucket policy statements for `storage/s3` instead of writing a bucket policy.
- Deferred: CloudWatch Logs delivery and alarms, organization trails, insight and advanced event selectors.
- Recreation: changing `name` replaces the trail.
