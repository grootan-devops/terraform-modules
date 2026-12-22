# Changelog

All notable changes to `modules/aws/management/auto-scaling` are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); releases are tagged
`aws/management/auto-scaling/vX.Y.Z` (standard 05).

## [Unreleased]

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module. Registers one Application Auto Scaling scalable target
  (`aws_appautoscaling_target`) per instance, with scaling policies
  (`aws_appautoscaling_policy`, `TargetTrackingScaling` or `StepScaling`) keyed by `policies` and
  scheduled actions (`aws_appautoscaling_scheduled_action`) keyed by `scheduled_actions`.
- Policy names are `<application>-<environment>-<name>-<key>` (at most 255 characters, checked at
  plan). Scheduled action names are their keys.
- `target.service_namespace` and `target.scalable_dimension` are checked at plan against the
  pairs in the Application Auto Scaling API reference.
- Outputs `id`, `arn`, `name`, `target_id`, `policy_arns`, `policy_alarm_arns` and
  `scheduled_action_arns`.
- Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`.
- No `kms_key_arn` (no resource supports encryption), no owned alarms (target tracking alarms are
  AWS-managed; step scaling alarms are the caller's), no IAM role (service-linked role unless
  `target.role_arn` is set; `elasticmapreduce` targets must set it, checked at plan). Predictive
  scaling is not supported.
- Scheduled action `min_capacity` and `max_capacity` must be whole numbers, as on the target.
- Recreation: renaming a `policies` key, or changing `application`, `environment` or `name`,
  recreates the affected policies; renaming a `scheduled_actions` key recreates that action;
  changing the target's namespace, resource ID or dimension replaces the target and all its
  policies and scheduled actions.
