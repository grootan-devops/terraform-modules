# Changelog: `observability/cloudwatch/website-monitoring`

Releases are tagged `aws/observability/cloudwatch/website-monitoring/v<semver>`.

## Unreleased

New module. Creates canaries (CloudWatch Synthetics) and app monitors for real visitors (CloudWatch RUM), with their
alarms. Each part is off by default.

It replaces `observability/cloudwatch/synthetics` and `observability/cloudwatch/rum`, which were never released.

To move a call of `synthetics`:

- `create_group` is now `create_canary_group`, `group_names` is `canary_group_names` and `policy_arns` is
  `canary_policy_arns`.
- In the first version of `synthetics`, `artifact_s3_location` is now `artifact_bucket`, and the settings of the canary
  are in `canaries`.
- The keys in `alarms` are now `<canary>_failing`.
- The outputs `names`, `arns`, `runtime_versions`, `role_arn` and `group_arn` now start with `canary_`.
- The name is at most 194 characters.

To move a call of `rum`:

- The settings of the site are now an entry of `app_monitors`, so one call can cover several sites. The key is part of the
  name, so an existing app monitor is replaced.
- In the first version of `rum`, `domain` is now `domains`, `identity_pool_arn` is `identity_pool_id`, `enable_xray` is
  `tracing` and `cw_log_enabled` is `copy_to_logs`.
- The keys in `alarms` are now `<app monitor>_js_errors` and `<app monitor>_http_5xx`.
- The outputs are now maps by key: `app_monitor_ids`, `app_monitor_names`, `app_monitor_arns`, `guest_policies` and
  `log_group_names`.
- New alarms: `<canary>_duration` and `<app monitor>_page_speed`, only with a threshold.
