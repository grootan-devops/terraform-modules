# Changelog: `observability/cloudwatch/export`

Releases are tagged `aws/observability/cloudwatch/export/v<semver>`.

## Unreleased

New module. Sends logs of AWS services to a log group, an S3 bucket, a Firehose stream or X-Ray, and CloudWatch metrics to
Firehose. Nothing is on by default.

It replaces `log-delivery` and `metric-stream`, which were never released:

- `sources`, `destinations` and `deliveries` are now `log_sources`, `log_destinations` and `log_deliveries`. The outputs also
  start with `log_`.
- One call can create several metric streams: the old inputs are now fields of an entry in `metric_streams`. The outputs `arn`,
  `name` and `role_arn` are now the maps `metric_stream_arns`, `metric_stream_names` and `metric_stream_role_arns`.
- New in `metric_streams`: `managed_policy_arns`, more policies for the role.
- The name of a metric stream now ends with its label.
- The alarm of a metric stream moved from `metric_streams[*].alarms` to `alarms`, as in the other modules. `error_rate` is now
  `thresholds = { <stream>_publish_errors = ... }`.
- Labels of `metric_streams` have only lowercase letters, digits, `_` and `-`, and start with a letter.
