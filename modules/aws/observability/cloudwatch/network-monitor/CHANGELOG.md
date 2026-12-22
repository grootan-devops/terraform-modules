# Changelog: `observability/cloudwatch/network-monitor`

Releases are tagged `aws/observability/cloudwatch/network-monitor/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one CloudWatch Network Monitor monitor (`aws_networkmonitor_monitor`) named
  `<application>-<environment>-<name>` with explicitly listed probes (`aws_networkmonitor_probe`, one per key:
  subnet source, IP destination, TCP or ICMP). No default probes.
- Output `probe_ids` added.
- No `kms_key_arn`: the monitor resource has no customer managed key argument and the module creates
  no encrypted resource.
- Alarms (standard 3.1) deferred: no alarms in this release.
- Backup (standard 3.2) not applicable: the module owns no data store.
