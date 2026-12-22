# Changelog

All notable changes to `modules/aws/network/gwlb` are recorded here. Releases are tagged
`aws/network/gwlb/v<major>.<minor>.<patch>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one Gateway Load Balancer (`aws_lb`, type `gateway`), GENEVE target groups keyed by
  `target_groups`, the single listener, optional static `attachments`, a VPC endpoint service
  (`endpoint_service.create`, default `true`) with one allowed-principal resource per
  `endpoint_service.allowed_principals` entry, and optional CloudWatch alarms through
  `observability/cloudwatch/alarm` (`alarms.create`, default `false`).
- Plan-time checks for names, tags (count and the reserved `aws:` key prefix), subnets (VPC, owner, one per zone, IPv6 for dualstack),
  multi-AZ, target group and health check ranges, listener and stickiness combinations,
  attachment targets, endpoint service principals and IP types, and alarm keys.
- Warning checks for subnets with fewer than 8 free IP addresses and for alarms with no SNS topic.

### Exceptions to the module standard

- Standard 12 (naming): target group names are always hashed, not only when the rendered name
  exceeds 32 characters. Reason: target groups use `create_before_destroy` and names are unique
  per account and Region, so an unchanged name on replacement would collide with the old group;
  without `create_before_destroy`, the old group could not be destroyed while the listener uses
  it. The standard owner should record this exception in standard 12; the standard is not changed
  here. See the README, "Exception to standard 12".

### Recreation notes

- Target group names are always hashed over the rendered name, key, `target_type` and `vpc_id`.
  Changing any of them, or the target group key, recreates the target group
  (`create_before_destroy`).
- Changing `application`, `environment` or `name` recreates the load balancer, and with it the
  endpoint service's load balancer association. Turn off deletion protection and plan the change
  with the endpoint consumers.
- Renaming a target group key recreates its `unhealthy_hosts__<key>` and `healthy_hosts__<key>`
  alarms.
