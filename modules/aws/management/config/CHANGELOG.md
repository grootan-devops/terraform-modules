# Changelog: `management/config`

Releases are tagged `aws/management/config/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. One AWS Config recorder per Region with a delivery channel to a caller bucket (KMS encrypted),
  the recorder role, recording started, and AWS managed rules keyed by name.
- Outputs the bucket policy statements for `storage/s3` instead of writing a bucket policy.
- Deferred: aggregators, conformance packs, remediation, custom rules, recording mode overrides.
- Recreation: changing `name` replaces the recorder, channel and rules.
