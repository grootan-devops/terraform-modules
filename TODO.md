# TODO

## `security/cloudtrail`: later

- [ ] Rework `security/cloudtrail`. These modules cannot send logs to CloudWatch Logs, so CloudTrail is their only record: `kms`,
  `iam/*` without `identity-center`, `organization`, `ram`, `inspector`, `detective`, `verified-permissions`, `alarm`
  and `dashboard`.
  - Send the trail to `observability/cloudwatch/log-group`, with 7 days and the KMS key of the caller.
  - Alarms on it: a KMS key is scheduled for deletion, root login, IAM changes, somebody turns the trail off.
  - Data events of `verified-permissions`, off by default because they cost money.

## Alarms and logs of the reworked modules: tighten later

Do this when you work on the module. Rules for every item:

- **Only the module's own resources.** An alarm, metric query, log delivery, role or policy names the resource that the module
  creates. No `*`, and nothing of the whole account, unless the setting itself is for the account.
- **Same KMS key.** Log groups that the module creates use the module's `kms_key_arn` and `encryption`. With
  `encryption = "aws_key"` they use the AWS key too. No second key input.
- **Use `observability/cloudwatch/log-group` and `observability/cloudwatch/alarm`** with the same name and tags. Logs are kept for
  7 days by default.
- **Easy to turn off:** all alarms, one alarm, or the logs. Turning them off never changes the main resource.
- The key and topic policies in the examples allow only what is needed, for this account and this resource.

### Alarms that exist: check them against the rules

- [ ] `security/kms`: too many requests. The caller must give the limit
- [ ] `log-group`: failed or slow delivery, transformer errors, anomalies, metric filters, too many or too few logs
  - `<metric filter>_count` reads the metric by name only, so another log group with the same metric name is counted too
- [ ] `network-monitoring`: availability, performance, packet loss, round trip, AWS network problems, timeouts, retransmissions
  - AWS does not document the dimensions of the probe metrics. Confirm `Monitor` in the sandbox
- [ ] `account-settings`: errors and warnings of pipelines, account subscriptions, transformers. These are for the whole account
- [ ] `export`: metrics that do not reach Firehose
- [ ] `website-monitoring`: canary fails, JavaScript errors, 5xx errors
- [ ] `security/security-hub` and `security/ram`: `alerts` to SNS, because they have no metrics

### Alarms to add, off by default

- [ ] `log-group`: badly formatted metrics inside logs (`EMFParsingErrors`, `EMFValidationErrors`), and `ForwardedBytes`
- [ ] `network-monitoring`: share of traffic monitored (`TrafficMonitoredPercent`), bytes in and out
- [ ] `website-monitoring`: page speed of real visitors, and canary duration
- Bytes, page speed and duration have no good default, so they exist only with a threshold.

### Logs to add or tighten

- [ ] `security/security-hub`: every finding (`SECURITY_FINDING_LOGS`), off by default. Today only through `export`. Security Hub has
  no key input, so the new log group needs one. AWS charges for these logs
- [ ] `security/iam/identity-center`: sync errors with Active Directory (`ERROR_LOGS`). Test it with `export` first. No use without
  Active Directory
- [ ] `website-monitoring`: canary runs, and real-user data with `copy_to_logs`. AWS creates the log groups, without our 7 days
  and the key. Check if Terraform can manage them
- [ ] `network-monitoring`: Internet Monitor measurements. AWS creates the log groups too. Same check
