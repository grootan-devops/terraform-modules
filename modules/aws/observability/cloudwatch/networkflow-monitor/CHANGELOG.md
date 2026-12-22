# Changelog: `observability/cloudwatch/networkflow-monitor`

Releases are tagged `aws/observability/cloudwatch/networkflow-monitor/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one Network Flow Monitor monitor (`aws_networkflowmonitor_monitor`) named
  `<application>-<environment>-<name>`, scoped to one caller-supplied VPC or subnet ARN, with optional
  local and remote resource lists.
- No `kms_key_arn`: the monitor resource has no customer managed key argument and the module creates
  no encrypted resource. To be confirmed against the provider schema during review (plan row marked K).
- Alarms (standard 3.1) deferred: no alarms in this release.
- Backup (standard 3.2) not applicable: the module owns no data store.
