# Changelog: `integration/sqs`

Releases are tagged `aws/integration/sqs/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Breaking rewrite of `integration/sqs`. The module now creates one queue (standard or FIFO) with
  its encryption, redrive pointer to an existing dead-letter queue ARN, queue policy and alarms.
  The dead-letter queue itself moved to `integration/dlq`.
- The queue policy is built from `producers`, `event_sources` (one `ConsumerRoles` statement) and
  `queue_policy_statements`, and is authoritative. Principal and condition counts are checked per
  policy (50 principals, 10 conditions).
- `queue_policy_statements` rejects any wildcard action, including partial ones such as
  `sqs:Send*`.
- Required `dead_letter_queue_arn` and `max_receive_count` (default 5) replace the old `dlq`
  object; the queue's redrive policy is a separate `aws_sqs_queue_redrive_policy`.
- `max_message_size` defaults to 1048576 (1 MiB).
- `consumer_policy_json` is an output only; the module never attaches it to a role.
- Recreation: changing `name` or `fifo` replaces the queue.
- DLQ-ARN and policy-size checks run at apply, because they depend on values that are unknown at
  plan time.
- `tags` keys starting with `aws:` in any casing fail at plan (reserved by AWS).
