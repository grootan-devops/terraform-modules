# Changelog: `management/appconfig`

Releases are tagged `aws/management/appconfig/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. One AppConfig application with environments (CloudWatch rollback monitors),
  configuration profiles (hosted, or SSM Parameter Store through `management/ssm` outputs),
  custom deployment strategies and deployments.
- `kms_key_arn` is required and checked inline (standard 03 section 3.3). It is set as
  `kms_key_identifier` on each profile. The module creates no key.
- Extensions and extension associations are not included.
