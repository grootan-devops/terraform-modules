# Changelog: `integration/dlq`

Releases are tagged `aws/integration/dlq/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one SQS dead-letter queue (standard or FIFO), named
  `<application>-<environment>-<name>-dlq` (plus `.fifo`), encrypted with the caller's
  `kms_key_arn` and checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account).
- `aws_sqs_queue_redrive_allow_policy` as `byQueue` over `source_queue_arns` (1 to 10 distinct SQS
  ARNs, sorted, in the DLQ's partition, Region and account).
- Module-written queue policy: TLS-only deny, one `sqs:SendMessage` statement per `producers`
  entry (SNS topic, EventBridge rule, S3 bucket or IAM role, type derived from the ARN) and extra
  `queue_policy_statements`.
- Alarms `dlq_visible_messages` and `dlq_oldest_message_age` through
  `observability/cloudwatch/alarm` (`alarms.create`, off by default).
- Outputs `id`, `arn`, `name`, `url`, `kms_key_arn`, `alarm_arns`.
- Defaults: `queue.message_retention_seconds` 1209600 (14 days), `queue.max_message_size`
  1048576 (1 MiB), `queue.receive_wait_time_seconds` 20.
- `tags` keys starting with `aws:` in any casing fail at plan (reserved by AWS).

### Changed

- The queue policy is built with `jsonencode` instead of `data.aws_iam_policy_document`, so the
  `policy` argument and the 8192-byte precondition use the same minified JSON that AWS receives.
  The precondition previously measured the indented document. Unit tests now check the real
  rendered length (8192 passes, 8193 fails).
- Producer statements render `Action` and condition values as single strings, as the data source
  did; caller `queue_policy_statements` keep lists. The policy grants the same access.

### Recreation notes

- Changing `application`, `environment`, `name` or `queue.fifo` recreates the DLQ and deletes the
  messages it holds. Recreate the source queue's redrive policy (`integration/sqs`
  `dead_letter_queue_arn`) in the same apply. There are no `moved` blocks.
- Renaming an alarm key recreates that alarm.
