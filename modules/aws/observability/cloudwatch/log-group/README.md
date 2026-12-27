# AWS CloudWatch Log Group Module

Creates one encrypted CloudWatch log group, and everything that belongs to it: metrics from log lines, sending logs on,
masking of personal data, search indexes, structured logs and saved queries. Every service module of this repository uses
it for its own logs.

With only the required inputs it creates a log group that is encrypted with your key and keeps logs for 3 days.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `any` |
| Create it | One for each kind of log. Many modules make their own: look there first |
| Price while idle | Storage of what is kept |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the log |
| `subscription_filters[*].destination_arn` | `analytics/firehose` `arn`, `analytics/kinesis` `arn`, `compute/lambda` `alias_arn`, `observability/cloudwatch/cross-account-observability` `log_receiver_arns` | Sends lines on as they arrive, also into another account. A function also needs `function = true` |
| `subscription_filters[*].role_arn` | `security/iam/role` `arn` | Needed for Firehose and Kinesis, and for a receiver in another account that allows your whole organization |
| `data_protection.audit_destinations.s3_bucket` | `storage/s3/standard` `ready` | Report of masked data. The bucket needs `log_delivery = ["cloudwatch_delivery"]`, or its next apply stops the reports |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `integration/eventbridge/rules` `rules[*].targets[*].arn`, `observability/cloudwatch/export` `log_destinations[*].arn` |
| `name` | `observability/cloudwatch/dashboard` `dashboards[*].widgets[*].log_groups`, `observability/cloudwatch/dashboard` `insight_rules[*].log_groups` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `retention_in_days` | `3` | `14` | `30` | `90` |
| `protection.deletion_protection_enabled` | `false` | `false` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Masking of personal data is the same in every environment.

## Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| lg[aws_cloudwatch_log_group.this]
  producers[producers] --> rp[aws_cloudwatch_log_resource_policy.this]
  transformerin[transformer] --> tr[aws_cloudwatch_log_transformer.this]
  mfin[metric_filters] --> mf["aws_cloudwatch_log_metric_filter.this[key]"]
  sfin[subscription_filters] --> sf["aws_cloudwatch_log_subscription_filter.this[key]"]
  dpin[data_protection] --> dp[aws_cloudwatch_log_data_protection_policy.this]
  ixin[index_policy] --> ix[aws_cloudwatch_log_index_policy.this]
  adin[anomaly_detector] --> ad[aws_cloudwatch_log_anomaly_detector.this]
  qin[saved_queries] --> q["aws_cloudwatch_query_definition.this[name]"]
  rp --> lg
  tr --> lg
  dp --> lg
  ix --> lg
  ad --> lg
  q --> lg
  mf --> lg
  sf --> lg
  lg -->|metrics| alarm[module.alarms]
  mf -->|metric| alarm
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_log_group.this` | Always | `log_group_name`, `retention_in_days`, `log_group_class`, `protection`, `encryption` |
| `aws_cloudwatch_log_stream.this["<name>"]` | One per entry | `log_streams` |
| `aws_cloudwatch_log_resource_policy.this[0]` | When asked | `producers` |
| `aws_cloudwatch_log_transformer.this[0]` | When asked | `transformer` |
| `aws_cloudwatch_log_metric_filter.this["<key>"]` | One per entry | `metric_filters` |
| `aws_cloudwatch_log_subscription_filter.this["<key>"]` | One per entry | `subscription_filters` |
| `aws_lambda_permission.this["<key>"]` | One per entry with `function = true` | `subscription_filters` |
| `aws_cloudwatch_log_data_protection_policy.this[0]` | When asked | `data_protection` |
| `aws_cloudwatch_log_index_policy.this[0]` | When asked | `index_policy` |
| `aws_cloudwatch_log_anomaly_detector.this[0]` | When asked | `anomaly_detector` |
| `terraform_data.detector_name[0]` | With the detector. A new name makes a new detector, because AWS cannot rename one. Nothing in AWS | `anomaly_detector` |
| `aws_cloudwatch_query_definition.this["<name>"]` | One per entry | `saved_queries` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per alarm | `alarms` |

### Choosing inputs

| You need | Use |
| --- | --- |
| Logs for longer, or for ever | `retention_in_days`. `0` keeps them for ever |
| An alarm when a word appears in the logs | `metric_filters`, and `alarms` with a threshold for it |
| Logs in S3, OpenSearch or a Lambda function | `subscription_filters` |
| An AWS service that writes here itself | `producers` |
| Personal data hidden | `data_protection`. It hides only logs that arrive afterwards |
| Text logs as JSON, or fields renamed | `transformer` |
| Faster and cheaper searches | `index_policy` |
| To hear about unusual log lines | `anomaly_detector` |
| Logs that you rarely read, for less money when they arrive. Storage and searches cost the same, and only Logs Insights can read them | `log_group_class = "INFREQUENT_ACCESS"` |

Only the class `STANDARD` supports `metric_filters`, `subscription_filters`, `transformer`, `index_policy` and
`anomaly_detector`. With another class they fail at plan.

### Transformer steps

`transformer` is a list. Each step has one action, and the first is a parser. `parse_aws` and `parse_ocsf` work only as the first step.

| Action | Value |
| --- | --- |
| `parse_aws` | `cloudfront`, `postgres`, `route53`, `vpc` or `waf`: logs of that service |
| `parse_ocsf` | `CloudTrail`, `Route53Resolver`, `VPCFlow`, `EKSAudit` or `AWSWAF`, into the OCSF format |
| `parse_json` | `{ source, destination }`, or `{}` for the whole line |
| `parse_key_value` | `{ source, destination, field_delimiter, key_value_delimiter, key_prefix, non_match_value, overwrite }` |
| `csv` | `{ source, columns, delimiter, quote_character }` |
| `grok` | `{ match, source }` |
| `add_keys` | List of `{ key, value, overwrite }` |
| `copy_value`, `move_keys` | List of `{ source, target, overwrite }` |
| `rename_keys` | List of `{ key, rename_to, overwrite }` |
| `delete_keys`, `trim_string`, `lower_case_string`, `upper_case_string` | List of fields |
| `split_string` | List of `{ source, delimiter }` |
| `substitute_string` | List of `{ source, from, to }` |
| `type_converter` | List of `{ key, type }`: `integer`, `double`, `string` or `boolean` |
| `date_time_converter` | `{ source, target, match_patterns, source_timezone, target_timezone, target_format, locale }` |
| `list_to_map` | `{ source, key, value_key, target, flatten, flattened_element }` |

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | To see the logs: `observability/cloudwatch/cross-account-observability`. To copy them: `subscription_filters` with an ARN of `log_receiver_arns` of that module, called in the other account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The key must be in the same Region |
| Copy it to other Regions | `central_logs` of `observability/cloudwatch/cross-account-observability` copies the logs of many Regions into one, for the whole organization |

### Argument coverage

Every argument of the ten resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_log_group` | `name` | `log_group_name` |
| | `name_prefix` | Not an input: the name is always known |
| | `kms_key_id` | `encryption` and `kms_key_arn` |
| | `deletion_protection_enabled`, `skip_destroy` | Same name in `protection` |
| | `retention_in_days`, `log_group_class`, `tags` | Same name |
| `aws_cloudwatch_log_stream` | `name` | `log_streams` |
| `aws_cloudwatch_log_resource_policy` | `policy_document`, `resource_arn` | `producers`, always for this log group |
| | `policy_name` | Not an input: only for a policy of the whole account, and AWS allows either it or `resource_arn` |
| `aws_cloudwatch_log_transformer` | `transformer_config` | `transformer` |
| `aws_cloudwatch_log_metric_filter` | All | `metric_filters` |
| `aws_cloudwatch_log_subscription_filter` | All | Same name in `subscription_filters` |
| `aws_cloudwatch_log_data_protection_policy` | `policy_document` | `data_protection` |
| `aws_cloudwatch_log_index_policy` | `policy_document` | `index_policy` |
| `aws_cloudwatch_log_anomaly_detector` | `anomaly_visibility_time` | `anomaly_detector.visibility_days` |
| | `kms_key_id` | The key of the log group |
| | All others | Same name in `anomaly_detector` |
| `aws_cloudwatch_query_definition` | `name`, `query_string` | `saved_queries` |

### What Terraform does not show

- Settings for the whole account win over these: an account policy for retention, data protection or subscriptions.
- Whether a subscription delivers. Turn on [`alarms`](#alarms).

## Security & Compliance Guardrails

- **Encrypted with your key by default.** `encryption = "aws_key"` uses a key that AWS owns. AWS always encrypts logs, so
  there is no `off`.
- **The key is checked before the log group is created:** enabled, yours, symmetric, and in the same account and Region.
- `producers` may only write to this log group, and only for the accounts or ARNs that you name.
- Log lines can hold passwords and personal data. Limit who may read them, and use `data_protection`.

### Key policy

The key must allow CloudWatch Logs, or creating the log group fails. The
[complete example](examples/main.tf) has both statements, for `key_policy_statements` of `security/kms`:

| Statement | Needed for |
| --- | --- |
| `logs`: service `logs.<Region>.amazonaws.com`, limited to the log groups of your account | The log group, and the anomaly detector reading it |
| `anomaly-detector`: the same service, limited to anomaly detectors | Only with `anomaly_detector.create = true` |

People and roles that read encrypted logs need `kms:Decrypt` on the key too.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | On by default with your key, see above. |
| Deletion protection | `protection.deletion_protection_enabled`, off by default. |
| Backup | AWS Backup does not support CloudWatch Logs. Keep logs with `retention_in_days`, or send a copy to S3 with `subscription_filters`. |
| High availability | CloudWatch Logs is Regional and managed by AWS. |
| Logging | This is the module for logs. Retention is always set: 3 days by default. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `producers` allow AWS services to write, only to this log group. |
| Public access | Not public. |
| Secrets | `data_protection` can hide secrets in logs. |
| Cost | 3 days by default. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and CloudWatch Logs was on none of the AWS maintenance,
sunset or shutdown lists.

AWS charges for each GB that arrives, is stored and is searched. `anomaly_detector` is free, `data_protection`
is free for the Standard class and costs extra for each GB of Infrequent Access.

**Each metric filter is a custom metric with a [price for each month](https://aws.amazon.com/cloudwatch/pricing/), and each different value of a dimension is one more.** Never use a request ID, a
user or an address as a dimension: AWS may also switch off a filter that makes 1,000 values in an hour.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

The logs of an API from start to end, with everything around them. All names and IDs are placeholders.

| Module | Shows |
| --- | --- |
| `kms`, `alerts` | The key with its policy for CloudWatch Logs, SNS and alarms, and the topic for the alarms |
| `archive_bucket`, `archive`, `live`, `send_logs_role` | Every log line to S3 through Firehose, errors to Kinesis, and the role for both |
| `log_group` | The API logs with every feature of the class `STANDARD` |
| `masking_audit`, `flow_logs` | Log groups that an AWS service writes to. `flow_logs` also goes to another account, where the CloudWatch Logs destination must allow this account |
| `debug_logs` | Cheaper logs without a key of yours, which stay in AWS after a destroy |

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `log_group_name` | Full name, often fixed by the service, such as `/aws/lambda/orders`. | `string` | `**Required**` | Yes |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Required with `customer_key`. | `string` | `null` | No |
| `retention_in_days` | Days to keep logs. `0` is for ever. | `number` | `3` | No |
| `log_group_class` | `STANDARD`, `INFREQUENT_ACCESS` or `DELIVERY`. | `string` | `"STANDARD"` | No |
| `protection` | `{ deletion_protection_enabled = false, skip_destroy = false }`. | `object({...})` | `{}` | No |
| `producers` | Label to `{ service, source_accounts = [], source_arns = [] }`. | `map(object({...}))` | `{}` | No |
| `log_streams` | Names of streams to create in advance. Not with `protection.skip_destroy`. | `set(string)` | `[]` | No |
| `metric_filters` | Label to `{ pattern, metric_name, metric_value, metric_namespace = "<application>-<environment>-<name>", default_value = null, dimensions = {}, unit = "None", apply_on_transformed_logs = false }`. | `map(object({...}))` | `{}` | No |
| `subscription_filters` | Label to `{ destination_arn, filter_pattern = "", role_arn = null, distribution = null, emit_system_fields = null, apply_on_transformed_logs = false, function = null }`. `function = true` for a Lambda function. At most 5. | `map(object({...}))` | `{}` | No |
| `data_protection` | `{ create = false, description, data_identifiers = [], audit_destinations = {}, custom_data_identifiers = {} }`. | `object({...})` | `{}` | No |
| `index_policy` | `{ create = false, fields = {} }`. A field is `{ type = "FIELD_INDEX" }` or `FACET`. | `object({...})` | `{}` | No |
| `anomaly_detector` | `{ create = false, enabled = true, visibility_days = null, evaluation_frequency = null, filter_pattern = null }`. | `object({...})` | `{}` | No |
| `transformer` | Steps, see [Transformer steps](#transformer-steps). At most 20. | `list(object({...}))` | `[]` | No |
| `saved_queries` | Name to query. | `map(string)` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the log group. | No |
| `arn` | ARN without `:*`. | No |
| `name` | Name, which waits for the log group. Used by service modules. | No |
| `kms_key_arn` | Key of the log group, or null. Used by service modules. | No |
| `log_stream_arns` | Name to ARN. | No |
| `metric_filter_names` | Label to name. | No |
| `subscription_filter_names` | Label to name. | No |
| `anomaly_detector_arn` | ARN, or null. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `log_group_name` | **Replaces the log group and deletes its logs** |
| `log_group_class` | No effect on an existing log group, because AWS may show another name for the class than the one you gave. Use `terraform apply -replace`, which deletes the logs |
| `application`, `environment`, `name` | Replaces the metric and subscription filters and the anomaly detector, which learns again. The log group stays |
| Taking a name out of `log_streams` | **Deletes the stream and its logs** |
| `kms_key_arn`, `encryption` | In place for the log group: old logs keep the old key, so do not delete it. Replaces the anomaly detector |
| `retention_in_days` to fewer days | AWS deletes the older logs |
| Destroying the module | Deletes the logs, unless `protection` says otherwise |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["archive_delivery_throttling"]` |
| Another limit | `thresholds = { errors_count = 10 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](examples/main.tf) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `<subscription>_delivery_errors` | This many log lines did not arrive, in 5 minutes | 1 |
| `<subscription>_delivery_throttling` | The destination is too slow for this many lines, three times in a row | 1 |
| `transformation_errors` | `transformer` could not read this many lines, in 5 minutes | 1 |
| `anomalies` | `anomaly_detector` found this many of high priority, in 5 minutes | 1 |
| `<metric filter>_count` | The metric of the filter adds up to this, in 5 minutes | None: only with a threshold |
| `<subscription>_forwarded_bytes` | This many compressed bytes go to the destination in one hour | None: only with a threshold |
| `emf_parsing_errors` | This many log lines look like metrics, but CloudWatch cannot read them, in 5 minutes. Start with `1` if your app writes metrics into its logs | None: only with a threshold |
| `emf_validation_errors` | This many metrics in log lines have a wrong name, unit or dimension, in 5 minutes | None: only with a threshold |
| `incoming_bytes` | This many bytes arrive in one hour. Finds a debug setting before the bill does | None: only with a threshold |
| `incoming_events` | **Fewer** lines than this arrive in one hour. Finds an app that stopped | None: only with a threshold |

- A log group with only the required inputs has no alarm until you give a threshold.
- **AWS allows 200 alarms with a Metrics Insights query in a Region**, for all modules together. The three `<subscription>_...` alarms and
  `transformation_errors` are such alarms: turn off what you do not need with `disabled`.
- `<metric filter>_count` works for filters without `dimensions`. It reads the metric by its name. Leave `metric_namespace` out and each log
  group has its own metric; two log groups with the same namespace and `metric_name` are counted together. For an average or p99 use `observability/cloudwatch/alarm`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "The specified KMS key does not exist or is not allowed to be used" | The key policy does not allow CloudWatch Logs, or the key is in another Region | See [Key policy](#key-policy) |
| `ResourceAlreadyExistsException` | The service created the log group itself | Import it |
| Metrics stay empty | The filter reads the original line and not the transformed one | `apply_on_transformed_logs = true` |

### Sandbox test

`tests/sandbox` creates a key and one log group with every feature except subscriptions. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- The KMS key stays in "Pending deletion" for 7 days. Everything else costs nothing without logs.
- It works in any Region, in the standard partition only.

## AWS References

- Encryption: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>
- Anomaly detector and KMS: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/LogsAnomalyDetection-KMS.html>
- Transformation: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatch-Logs-Transformation.html>
- Log classes: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CloudWatch_Logs_Log_Classes.html>
