# Changelog: `management/resilience-hub`

Releases are tagged `aws/management/resilience-hub/v<semver>`.

## Unreleased

New module. Resilience policies, systems and services of the next generation of Resilience Hub.

Changes since the first version of this module, which was never released:

- **It uses `aws_resiliencehubv2_*` instead of `aws_resiliencehub_resiliency_policy`.** Policies of the old Resilience Hub do not work
  with the new one. The next apply deletes the old policies and creates new ones. To keep the old ones, take them out of the
  state first with `terraform state rm`.
- `policies` has new fields: `availability_target`, `minutes_between_backups`, `multi_az` and `multi_region`. `tier`, `hardware`,
  `software` and `data_location_constraint` do not exist any more.
- New: `systems`, `services`, `encryption`, `kms_key_arn` and `alarms`. `name` is required.
- The outputs are `policy_arns`, `system_arns`, `service_arns`, `role_arns` and `alarm_arns`.
- `services` take `managed_policy_arns` and `permissions_boundary_arn` for the role of the module.
- New: `failure_tests`, `failure_test_logs` and `safety_lever`. They break resources on purpose with AWS Fault Injection Service: a zone, the
  way to a Region, a dependency, or 48 single failures. A person starts them.
- New: `alerts`, for a failed assessment, a new dependency, and a failure test that failed or was stopped.
- New: `failure_tests[*].schedule` starts a failure test with EventBridge Scheduler, off by default.
