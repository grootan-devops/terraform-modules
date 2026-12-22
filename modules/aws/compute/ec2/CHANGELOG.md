# Changelog

## Unreleased (planned tag `aws/ec2/v0.1.0`)

- Breaking: needs Terraform `>= 1.17.0`.

First release of `compute/ec2`. New module; nothing to migrate.

### Added

- One launch template and one Auto Scaling group per call; a single instance is a group of one.
- Launch template: IMDSv2 required (not an input), every volume encrypted with `kms_key_arn`, one
  network interface with no public IP by default, instances, volumes and network interfaces tagged
  at launch, AMI by ID or by SSM `String` parameter resolved at plan.
- Auto Scaling group: numbered template version, instance refresh with auto rollback on every
  template change, `traffic_source` attachment of target groups, mixed instances and Spot, optional
  warm pool and capacity reservation preference, 1-minute group metrics.
- Instance profile and instance role (`security/iam/role`, default `AmazonSSMManagedInstanceCore`),
  or an existing role.
- Default-deny instance security group with standalone rules.
- EBS backup through `storage/backup` (on by default, tag selection on volumes only).
- Alarms `in_service_instances_low`, `max_capacity_reached`, `status_check_failed`, `cpu_high`
  through `observability/cloudwatch/alarm` (off by default).
- Inline key check and plan-time validation V1 to V32 (README).

### Recreation triggers to plan for

- Renaming `application`, `environment` or `name` replaces the launch template, the Auto Scaling
  group, the instance profile, the instance role and the security group.
- Renaming an alarm key recreates that alarm; renaming a `security_group` rule key recreates the
  rule.
- Any launch template change creates a new version and replaces instances through an instance
  refresh.
