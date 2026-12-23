# Changelog: `observability/cloudwatch/log-group`

Releases are tagged `aws/observability/cloudwatch/log-group/v<semver>`.

## Unreleased

New module. Creates one CloudWatch log group and what belongs to it.

Changes since the first version in this repository, which was never released:

- New: `encryption = "aws_key"`, which works without a key of your own. The default is still your own key.
- New: `transformer` and `saved_queries`.
- Nothing changes for existing callers.
- New: `alarms`, off by default.
- New alarms: `<subscription>_forwarded_bytes`, `emf_parsing_errors` and `emf_validation_errors`, only with a threshold.
- `metric_namespace` of a metric filter is optional. The default is the name of the log group module, so that two log groups never add up in
  one metric.
