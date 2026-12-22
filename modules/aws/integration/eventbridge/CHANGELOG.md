# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Breaking: `name` is required and validated (1 to 40 lowercase letters, digits or hyphens). The
  empty default is removed; the rendered name is always `<application>-<environment>-<name>`.
- Breaking: `environment` must be one of `dev`, `staging`, `prod`.
- Breaking: `kms_key_arn` must be a key ARN or key ID (aliases rejected) and is checked inline in
  `data.tf` (enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account).
- Added `archives` (`aws_cloudwatch_event_archive`, custom bus only, encrypted with `kms_key_arn`)
  and `schedules` (`aws_scheduler_schedule` in the `default` group, encrypted with `kms_key_arn`),
  with outputs `archive_arns` and `schedule_arns`.
- Provider floor raised to `hashicorp/aws >= 6.75.0`.
- Added `examples/minimal` and `examples/complete`.
- Breaking: removed the account-wide CloudWatch Logs resource policy
  (`aws_cloudwatch_log_resource_policy.this`, named `<rendered name>-eb-log-policy`) and the
  policy document behind it. Account-wide CloudWatch Logs resource policies are limited per Region
  and shared by the account, so the caller owns them. `cloudwatch_logs` still creates the log
  group; EventBridge cannot write to it until the caller grants `logs:CreateLogStream` and
  `logs:PutLogEvents` to `events.amazonaws.com`. The next apply destroys the existing policy.
- Breaking: `bus_policy` now requires `create_bus = true`. The module no longer writes a policy on
  the default event bus (one per Region, shared by the account). A plan with `bus_policy` set and
  `create_bus = false` fails validation, so a stack that used this path cannot plan until it drops
  `bus_policy`. Dropping it destroys the default bus policy on the next apply. To keep that policy,
  move it to the caller stack first (import it there and remove the module's instance from state).
- Added the `log_group_arn` output so the caller can scope its own CloudWatch Logs resource policy.
- `main.tf` and `cloudwatch.tf` were split into `eventbridge.tf`, `rules.tf`, `targets.tf`,
  `bus_policy.tf` and `log_group.tf`. Resource addresses are unchanged; no recreation.
- Removed the unused `aws_region` and `aws_caller_identity` data sources and the unused default
  bus ARN local.
