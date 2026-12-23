# Changelog: `observability/cloudwatch/account-settings`

Releases are tagged `aws/observability/cloudwatch/account-settings/v<semver>`.

## Unreleased

New module. CloudWatch settings for a whole account in one Region. Nothing is on by default.

It replaces `observability/cloudwatch/observability`, which was never released:

- Removed: `evaluation`, `rules`, `evaluation_status` and `rule_names`. Rules turned on logs for all resources of an
  account. Now each module turns on the logs of its own resources.
- New: `log_policies`, `log_storage_tier`, `telemetry_enrichment`, `otel_enrichment`, `resource_metrics`, `pipelines`
  and `s3_tables`.
- New: `alarms`, off by default, for pipelines, subscriptions and transformers.
- `pipelines` and `s3_tables` take `managed_policy_arns` and `permissions_boundary_arn` for the roles of the module.
