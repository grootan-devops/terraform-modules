# Changelog: `observability/cloudwatch/internet-monitor`

Releases are tagged `aws/observability/cloudwatch/internet-monitor/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one CloudWatch Internet Monitor monitor (`aws_internetmonitor_monitor`)
  named `<application>-<environment>-<name>`, scoped to an explicit, non-empty set of VPC ARNs.
- Optional S3 delivery of internet measurement logs to a caller-owned bucket.
- No `kms_key_arn`: the monitor resource has no customer managed key argument, and the module
  creates no encrypted resource. The S3 bucket, when used, is owned and encrypted by the caller.
- Alarms (standard 3.1) deferred: no alarms in this release.
- Backup (standard 3.2) not applicable: the module owns no data store.
