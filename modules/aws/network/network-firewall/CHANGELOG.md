# Changelog

All notable changes to `modules/aws/network/network-firewall` are recorded here. Releases are tagged
per module (standard 05).

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: VPC-attached AWS Network Firewall (`aws_networkfirewall_firewall`) with subnet mappings,
  delete, subnet change and policy change protection, and analysis types.
- Firewall policy with stateless and stateful default actions, strict or default rule order, stream
  exception policy, TCP idle timeout, `HOME_NET`, optional TLS inspection configuration, and references
  to shared or AWS managed rule groups.
- Rule groups created by the module (`for_each` over `rule_groups`): Suricata rules strings, domain
  lists, 5-tuple stateful rules and stateless rules, with rule variables.
- Logging configuration for ALERT, FLOW and TLS logs to CloudWatch Logs (module-owned log groups,
  encrypted with `kms_key_arn`), S3 or Firehose; on by default.
- Required `kms_key_arn` with the inline key check; every resource that supports it uses the key.
- Optional CloudWatch alarms: `other_dropped_packets`, `invalid_dropped_packets`,
  `stream_exception_policy_packets`.
- Outputs: `id`, `arn`, `name`, `kms_key_arn`, `endpoint_ids` (per AZ), `policy_arn`,
  `rule_group_arns`, `log_group_arns`, `alarm_arns`.
- Plan-time validation of every input, each with a negative unit test.

### Recreation notes

- Changing a rule group's `type` or `capacity` replaces the group. Its name carries a hash of both, and
  the replacement is created before the old group is deleted.
- Changing `application`, `environment` or `name` replaces the firewall, the policy, the rule groups
  and the log groups.
