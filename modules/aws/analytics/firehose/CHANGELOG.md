# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- `analytics/firehose`: one Amazon Data Firehose stream per module call, with exactly one
  destination (`extended_s3`, `redshift`, `opensearch`, `opensearchserverless`, `http_endpoint`,
  `splunk`), Direct PUT or a Kinesis data stream source, server-side encryption with the caller's
  `kms_key_arn` on Direct PUT, `kms_key_arn` on every S3 block, a per-stream delivery role
  (`security/iam/role`), an always-on error log group (`observability/cloudwatch/log-group`) and
  optional alarms (`observability/cloudwatch/alarm`).
- Outputs `id`, `arn`, `name`, `role_arn`, `kms_key_arn`, `log_group_name`, `log_group_arn`,
  `producer_policy_json`, `alarm_arns`.

### Recreation

- The stream is replaced (new ARN, buffered records lost) when `name`, `waf_logs_prefix`, the
  destination type, `stream_source`, `network`, dynamic partitioning or the OpenSearch backup mode
  changes. Update WAF logging configurations and log subscriptions that reference the old ARN.
