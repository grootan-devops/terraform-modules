# Changelog: `integration/sns`

Releases are tagged `aws/integration/sns/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Breaking: `data_protection` is removed, because AWS closed SNS message data protection to new
  customers. Remove the input from your call. The next apply deletes an existing data protection policy.

### Added

- New module: one SNS topic (standard or FIFO) encrypted with the caller's `kms_key_arn` and
  checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account).
- Module-written topic policy: TLS-only deny, one statement per S3, CloudWatch or Backup
  publisher, and Allow-only `policy_statements`.
- SQS and Lambda subscriptions from `subscriptions`, with a redrive policy to each
  `dead_letter_queue_arn` (required for SQS).
- Alarms `notifications_failed`, `redriven_to_dlq` and `redrive_failed` through
  `observability/cloudwatch/alarm` (`alarms.create`, off by default).
- Outputs `id`, `arn`, `name`, `kms_key_arn`, `alarm_arns`, `subscription_arns`.
- Plan-time checks: an SQS queue name in a subscription or DLQ ARN is at most 80 characters
  including `.fifo`; with `alarms.create = true`, an alarm name over 255 characters fails on
  `alarms`.
- Subscriptions per FIFO topic (100) and filter policies per topic (200) are not checked at plan,
  because they are adjustable quotas.
- Plan-time checks on `alarms`: `sns_topic_arn` is null or an SNS topic ARN, and every threshold
  is greater than 0 (as in `integration/sqs` and `storage/s3`).
- `tags` keys starting with `aws:` in any casing fail at plan (reserved by AWS).

### Recreation notes

- Changing `application`, `environment`, `name` or `fifo.enabled` recreates the topic and changes
  its ARN. Update key policies, queue `producers`, S3 notifications and alarm actions that name
  the old ARN first.
- Changing a subscription's `endpoint_arn` recreates that subscription.
- Renaming an alarm key recreates that alarm.
