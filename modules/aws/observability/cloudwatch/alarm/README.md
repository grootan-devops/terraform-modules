# AWS CloudWatch Alarm Module

Creates CloudWatch alarms and sends their messages to an SNS topic: metric alarms, alarms on a search in logs, composite alarms
that combine others, and mute rules for planned work. Every service module of this repository uses it for its own alarms.

With only the required inputs it creates nothing.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `any` |
| Create it | Only for alarms that no module has. Every service module makes its own with `alarms` |
| Price while idle | Each metric of an alarm by the month. A log alarm also costs for the data that each search reads |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alarms[*].alarm_actions` | `integration/sns` `arn` | Another receiver for one alarm |
| `alarms[*].insufficient_data_actions` | `integration/sns` `arn` | Who hears when the numbers stop |
| `alarms[*].metric_queries[*].expression` | `observability/cloudwatch/dashboard` `insight_rule_names` | An alarm on the top list of a dashboard |
| `log_alarms[*].log_group_arns` | `observability/cloudwatch/log-group` `arn` | The logs that an alarm searches |
| `log_alarms[*].kms_key_arns` | `security/kms` `arn` | The keys of encrypted log groups |
| `log_alarms[*].alarm_actions` | `integration/sns` `arn` | Another receiver for one alarm on logs |
| `log_alarm_roles.query_role.arn` | `security/iam/role` `arn` | Your own role for the searches |
| `composite_alarms[*].alarm_actions` | `integration/sns` `arn` | One message for several alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `alarm_arns` | `integration/sns` `publishers[*]`, `management/appconfig` `environments[*].rollback_alarm_arns`, `network/arc` `zonal_autoshift[*].blocking_alarm_arns`, `network/arc` `zonal_autoshift[*].outcome_alarm_arns`, `observability/cloudwatch/dashboard` `dashboards[*].widgets[*].alarm_arns`, `observability/resilience-hub` `failure_tests[*].stop_alarm_arns` |

## Values by environment

Leave the module out in dev. From uat on the alarms and limits are the same, or prod is the first to test them. `mute_rules` keep planned work quiet.

## Architecture & Managed Resources

```mermaid
flowchart LR
  alarmsin[alarms] --> metric["aws_cloudwatch_metric_alarm.this[key]"]
  login[log_alarms] --> logalarm["aws_cloudcontrolapi_resource.log_alarm[key]"]
  role["Role that may search"] -->|ScheduledQueryRoleARN| logalarm
  comp -->|alarm_rule| logalarm
  compin[composite_alarms] --> comp["aws_cloudwatch_composite_alarm.this[key]"]
  comp -->|alarm_rule| metric
  mutein[mute_rules] --> mute["aws_cloudwatch_alarm_mute_rule.this[key]"]
  mute -->|alarm_names| metric
  mute -->|alarm_names| comp
  topic[sns_topic_arn] --> metric
  topic --> comp
  topic --> logalarm
  metric -->|message| sns[Your SNS topic]
  logalarm -->|message| sns
  comp -->|message| sns
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_metric_alarm.this["<key>"]` | One per entry | `alarms` |
| `aws_cloudcontrolapi_resource.log_alarm["<key>"]` | One per entry | `log_alarms` |
| `module.log_query_role` | With `log_alarms` | `log_alarm_roles.query_role` replaces it |
| `module.log_lines_role` | When a log alarm has `log_lines` | `log_alarm_roles.log_lines_role` replaces it |
| `terraform_data.region` | With `log_alarms` | Keeps the names of the roles |
| `aws_cloudwatch_composite_alarm.this["<key>"]` | One per entry | `composite_alarms` |
| `aws_cloudwatch_alarm_mute_rule.this["<key>"]` | One per entry | `mute_rules` |

Everything is named `<application>-<environment>-<name>-<key>`.

### Choosing inputs

Each entry of `alarms` has exactly one way to get its number:

| You need | Set |
| --- | --- |
| An alarm on one metric | `namespace`, `metric_name`, `period`, and `statistic` or `extended_statistic` (such as `p99`) |
| A calculation, such as errors as a percentage | `metric_queries`, with `return_data = true` on the result |
| "Not as usual" instead of a fixed limit | `metric_queries` with `ANOMALY_DETECTION_BAND`, and `threshold_metric_id` instead of `threshold` |
| A metric of another account | `metric_queries` with `account_id` |
| A PromQL query, for OpenTelemetry metrics | `promql_query` and `evaluation_interval` |

**An alarm on logs** is an entry of `log_alarms`, not of `alarms`, because none of the fields for metrics fit it. There is a second way:

| | `log_alarms` | A metric filter of `log-group`, with its `alarms` |
| --- | --- | --- |
| Finds | What a search in Logs Insights finds, also averages, groups and several log groups | Lines with a fixed pattern in one log group |
| Reacts | After the next search | Within a minute or so |
| Costs | The alarm, and each search by the data that it reads | One metric and one alarm |
| Take it for | A question that needs more than a pattern | Simple errors in logs with many lines |

| You also need | Use |
| --- | --- |
| One message for one problem, instead of ten | `composite_alarms`, and `alarm_actions = []` on the alarms in it |
| Silence during planned work | `mute_rules` |
| Silence while another alarm is on, such as "deploy is running" | `composite_alarms[*].suppressor` |
| No alarm for the first minutes | `warm_up_period_duration_in_minutes` |
| Another topic, or a Lambda function, for one alarm | `alarm_actions` and `ok_actions` of that alarm |
| Alarms on something that another module here creates | The `alarms` input of that module first. It knows the right metrics |

**The rule of a composite alarm** uses keys, not names: `ALARM(cpu) AND NOT ALARM(deploy)`. A key is one of `alarms` or `log_alarms`, or
one of its own `other_alarms`, which holds names or ARNs from elsewhere. You can write `ALARM`, `OK`,
`INSUFFICIENT_DATA`, `AND`, `OR`, `NOT`, `AT_LEAST(2, ALARM, (a, b, c))` and parentheses.

### Fields of an alarm

| Field of `alarms` | Default | Meaning |
| --- | --- | --- |
| `description` | Required | What to do when it fires |
| `comparison_operator` | Required, but not with `promql_query` | `GreaterThanThreshold`, `GreaterThanOrEqualToThreshold`, `LessThanThreshold` or `LessThanOrEqualToThreshold`. With a band `GreaterThanUpperThreshold`, `LessThanLowerThreshold` or `LessThanLowerOrGreaterThanUpperThreshold` |
| `threshold`, or `threshold_metric_id` | One is required, but not with `promql_query` | The limit, or the key of the query with the band |
| `evaluation_periods` | Required, but not with `promql_query` | How many periods it looks at. All together at most 7 days, 1 day with a `period` below one hour, and **3 hours with a `SELECT` query**. AWS allows [200 alarms with `SELECT`](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch-metrics-insights-limits.html) in a Region and does not raise it |
| `datapoints_to_alarm` | All of them | How many of these periods must be bad |
| `namespace`, `metric_name`, `dimensions` | `null`, `{}` | The one metric, with **all** its dimensions |
| `statistic`, or `extended_statistic` | One is required for one metric | `Sum`, `Average`, `Minimum`, `Maximum` or `SampleCount`, or such as `p99` |
| `period` | Required for one metric | 10, 20, 30 or a multiple of 60 seconds. Below 60 it costs more |
| `unit` | `null` | Best left out: with a wrong unit there is no data |
| `treat_missing_data` | `missing` | No data is unknown (`missing`), changes nothing (`ignore`), is bad (`breaching`) or good (`notBreaching`) |
| `evaluate_low_sample_count_percentiles` | `null` | `ignore` changes nothing while there are too few values for `p99` |
| `actions_enabled` | `true` | `false` sends no message |
| `alarm_actions`, `ok_actions` | `sns_topic_arn` | At most 5 ARNs each. `[]` sends nothing |
| `insufficient_data_actions` | None | At most 5 ARNs |
| `metric_queries` | `{}` | Key to `{ metric_name, namespace, dimensions, stat, period, unit, account_id }` or `{ expression, period }`, both with `label` and `return_data = false`. At most 10 of each kind. Exactly one has `return_data = true`; with a band the metric and the band have it |
| `promql_query`, `evaluation_interval` | `null` | The query, and how often it runs: 10, 20, 30 or a multiple of 60 seconds, at most 3600. Not in every Region, see [Sandbox test](#sandbox-test) |
| `promql_pending_period`, `promql_recovery_period` | `null` | Seconds that it must be bad before the alarm, and good before it ends |
| `wall_clock_window`, `wall_clock_timezone` | `false`, UTC | Whole minutes, hours, days or weeks of the clock. Only periods of 60, 300, 3600, 86400 and 604800 |
| `warm_up_period_duration_in_minutes` | `null` | No alarm in the first 1 to 2880 minutes. It ends early when there is enough data |
| `warm_up_only_start_evaluating_after_warm_up_period_ends` | `false` | `true` always waits to the end |

### Fields of a log alarm

AWS runs the search on a schedule, makes one number from the lines that it finds, and compares it with the limit.

| Field of `log_alarms` | Default | Meaning |
| --- | --- | --- |
| `description` | Required | What to do when it fires |
| `log_group_arns` | Required | 1 to 50 log groups, without `:*` at the end |
| `kms_key_arns` | `[]` | The keys of these log groups, when they have one. Without them the search fails |
| `query` | Required | A search of Logs Insights, at most 10,000 characters. Filter early: it makes the search faster |
| `aggregation` | `count(*)` | The number: `count(*)`, or `count`, `avg`, `sum`, `min` or `max` of a field. `by` and at most 5 fields watch each value on its own, such as `avg(latency) by endpoint \| sort desc`. AWS takes the first 500 values. No `bin()` |
| `run_every_minutes` | `5` | How often it searches, 1 to 43200 |
| `window_minutes` | Same as `run_every_minutes` | How many minutes of logs each search reads |
| `delay_seconds` | `120` | The search ends this long ago, because new lines take a while to arrive |
| `comparison_operator`, `threshold` | Required | As in `alarms`, without a band |
| `evaluation_periods`, `datapoints_to_alarm` | `1`, all of them | How many of the last searches count, at most 100, and how many of them must be bad |
| `treat_missing_data` | `missing` | As in `alarms`. `count(*)` without a hit is 0 and not missing |
| `actions_enabled`, `alarm_actions`, `ok_actions`, `insufficient_data_actions` | As in `alarms` | Only SNS and Lambda, and Systems Manager OpsItems in `alarm_actions` |
| `log_lines` | `0` | Up to 50 log lines in the e-mails of SNS. Not with `by` or `unmask()`. **The lines leave the log group and its key**: check that they have no personal data |
| `tags_in_messages` | `null` | `{}` puts all tags of the alarm into the message, `only` or `except` some of them |
| `warm_up_period_duration_in_minutes`, `warm_up_only_start_evaluating_after_warm_up_period_ends` | `null`, `false` | As in `alarms` |

- **Roles:** the module makes one role that may search the log groups of all entries, and a second one when an entry has `log_lines`.
  `log_alarm_roles` attaches more policies (`query_policy_arns`, `log_lines_policy_arns`), sets `permissions_boundary_arn`, or takes your own
  roles with `query_role = { arn }` and `log_lines_role = { arn }`. The first trusts `logs.amazonaws.com`, the second `cloudwatch.amazonaws.com`.
- A search with `unmask()` needs a policy with `logs:Unmask` in `query_policy_arns`.
- AWS keeps its own scheduled query for each alarm. You see it in the console, and only the alarm changes it. Up to 100 searches run at the
  same time in an account, together with dashboards and people.
- **It is made through Cloud Control** (`AWS::CloudWatch::LogAlarm`), because the provider has no resource for it. Who applies needs
  `cloudwatch:` `PutLogAlarm`, `DescribeAlarms`, `DeleteAlarms`, `TagResource`, `UntagResource` and `ListTagsForResource`; `logs:`
  `CreateScheduledQuery`, `GetScheduledQuery`, `UpdateScheduledQuery`, `DeleteScheduledQuery`, `TagResource`, `UntagResource` and
  `ListTagsForResource`; `iam:PassRole` for the roles; and `cloudformation:` `CreateResource`, `GetResource`, `UpdateResource`,
  `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.
- [Every commercial Region has it, except UAE and Bahrain](https://aws.amazon.com/about-aws/whats-new/2026/07/amazon-cloudwatch-log-alarms/).
  AWS names neither GovCloud nor China there.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `metric_queries[*].account_id` watches a metric of another account. That account must share it, with `observability/cloudwatch/cross-account-observability`. `log_alarms[*].log_group_arns` takes log groups of linked accounts in the same way. The SNS topic may be in another account too, if its policy allows it |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. An alarm sees only metrics of its own Region. A log alarm can search log groups of other Regions, and the data then costs transfer |
| Copy it to other Regions | Not supported by AWS. Call the module for each Region with the same inputs |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_metric_alarm` | `alarm_name`, `tags` | Built from the name, the key and `tags` |
| | `alarm_description` | `alarms[*].description` |
| | `metric_query` | `alarms[*].metric_queries` |
| | `evaluation_criteria` | `alarms[*].promql_query`, `.promql_pending_period`, `.promql_recovery_period` |
| | `evaluation_window` | `alarms[*].wall_clock_window`, `.wall_clock_timezone` |
| | `warm_up_configuration` | The two `alarms[*].warm_up_...` fields |
| | All others | Same name in `alarms` |
| `aws_cloudwatch_composite_alarm` | `alarm_rule` | `composite_alarms[*].rule` and `.other_alarms` |
| | `actions_suppressor` | `composite_alarms[*].suppressor` |
| | All others | Same as for `alarms` |
| `aws_cloudwatch_alarm_mute_rule` | `mute_targets` | `mute_rules[*].alarm_keys` |
| | `rule` | `mute_rules[*].expression`, `.duration`, `.timezone` |
| | `description`, `start_date`, `expire_date` | Same name in `mute_rules` |
| `aws_cloudcontrolapi_resource` | `desired_state` | `log_alarms` and `log_alarm_roles`, see [Fields of a log alarm](#fields-of-a-log-alarm) |
| | `role_arn`, `schema`, `type_version_id` | Not inputs: Cloud Control uses the rights of whoever applies, and the current version of the type |
| All | `region` | Not an input: the provider's Region |

### What Terraform does not show

- A log alarm that somebody changed by hand. Cloud Control does not compare it with your code.
- That a search fails, because of a wrong field or a missing right. The alarm goes to "Insufficient data" with the reason in the console.
- Whether a message arrives. CloudWatch does not test the topic: use `aws cloudwatch set-alarm-state` to try it.
- That an alarm has no data, because of a wrong dimension. It stays in "Insufficient data" in the console.

## Security & Compliance Guardrails

- **An alarm without a topic tells nobody.** With `sns_topic_arn = null` and no actions, only the console shows it.
- `logs:StopQuery` and `logs:DescribeLogGroups` of the query role have the resource `*`, because
  [AWS lets nobody limit them to a log group](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazoncloudwatchlogs.html). They read no log lines.
- The trust of the two roles has no `aws:SourceAccount` condition: AWS does not say that log alarms send it.
- Descriptions, dimensions and queries are not secret. Do not put passwords in them.
- The SNS topic must allow `cloudwatch.amazonaws.com` to publish, with `aws:SourceAccount` as condition.
- If the topic has its own KMS key, the key must allow the same service, or messages are lost without an error. With
  `security/kms`:

  ```hcl
  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
  ```

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported: an alarm has no KMS setting. The SNS topic keeps its own key, see above. |
| Deletion protection | CloudWatch has no such switch. |
| Backup | Not needed: the code recreates every alarm. The history of an alarm is lost. |
| High availability | CloudWatch is Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | This is the module that makes them. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | No role without `log_alarms`. With it, a role that may search only the named log groups, and one that may read log lines for messages. Both take more policies and a boundary. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each metric of an alarm, not for each alarm. **A log alarm pays for each search again**, see below. **An alarm with `SELECT` grows with your resources**, see below. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and CloudWatch alarms was on none of the AWS maintenance,
sunset or shutdown lists.

[AWS charges](https://aws.amazon.com/cloudwatch/pricing/) for each metric in an alarm: `metric_queries` with three metrics cost three
times as much as one, and `ANOMALY_DETECTION_BAND` counts as two more. **A `SELECT` query costs one for each metric that it reads**, so
an alarm over all queues of an account costs as much as one alarm for each queue. PromQL also costs by the data that it reads. A composite
alarm costs more than a metric alarm, and mute rules are free.

**A log alarm** costs as much as a metric alarm, and each search costs by the data that it reads, also when it finds nothing. All log lines in the
window count, not only the hits. Twice as often with the same window costs twice as much, so give logs with many lines a longer
`run_every_minutes`, a `window_minutes` that is not longer than that, and an `index_policy` in `log-group` for the fields of the filter.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Everything from start to end: a KMS key that CloudWatch may use, an SNS topic that sends to a chat function, every kind of
alarm, two alarms on logs, three composite alarms and two mute rules. All names and IDs are placeholders.

- The two Lambda functions, the log groups and the IAM policies exist already. The pager, which alarms call without SNS, must allow
  `lambda.alarms.cloudwatch.amazonaws.com`.
- `orders-prod-deploy-running` and `orders-prod-maintenance` are alarms from elsewhere.
- `partner_errors` needs the link of `cross-account-observability` to account `444455556666`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `sns_topic_arn` | Topic for messages when an alarm starts and ends. | `string` | `null` | No |
| `alarms` | Metric alarms by key. `description` is always required, see [Choosing inputs](#choosing-inputs) and [Fields of an alarm](#fields-of-an-alarm). | `map(object({...}))` | `{}` | No |
| `log_alarms` | Alarms on a search in logs, see [Fields of a log alarm](#fields-of-a-log-alarm). | `map(object({...}))` | `{}` | No |
| `log_alarm_roles` | Own roles, more policies and a boundary for `log_alarms`: `{ query_role, query_policy_arns, log_lines_role, log_lines_policy_arns, permissions_boundary_arn }`. | `object({...})` | `{}` | No |
| `composite_alarms` | Key to `{ description, rule, other_alarms = {}, actions_enabled = true, alarm_actions, ok_actions, insufficient_data_actions, suppressor = null }`. | `map(object({...}))` | `{}` | No |
| `mute_rules` | Key to `{ alarm_keys, expression, duration, timezone, description, start_date, expire_date }`. `expression` is `cron(...)` or `at(...)`, `duration` such as `PT2H`. | `map(object({...}))` | `{}` | No |

Keys have lowercase letters, digits, `_` and `-`. `alarms`, `log_alarms` and `composite_alarms` must not use the same key.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `alarm_arns` | Key to ARN, of all kinds of alarms. | No |
| `alarm_names` | Key to name, of all kinds. Used by `composite_alarms[*].other_alarms` of another call. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Limits, descriptions, actions, rules | In place |
| `application`, `environment`, `name`, a key | Replaces the alarm. Its history is lost |
| The query, `aggregation`, schedule or log groups of a log alarm | In place. The alarm starts again at "Insufficient data" |
| `actions_enabled` of a composite alarm | Replaces it |
| Removing an alarm that a composite alarm uses | **Needs two applies:** first take it out of `rule`, then remove the alarm. AWS does not delete an alarm that is in use |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "Cannot delete ... as there are composite alarm(s) depending on it" | The alarm is still in a rule | See the row above |
| The alarm never leaves "Insufficient data" | A dimension or namespace is misspelled, or the service sends nothing | Compare with the metric in the console; set `treat_missing_data` |
| The first apply says that CloudWatch cannot use the role of a log alarm | IAM needs a few seconds until a new role works everywhere | Apply again |
| A log alarm stays in "Insufficient data" | The search fails: a missing key in `kms_key_arns`, a wrong field, or more than 60 minutes of run time | Read the reason in the console, and run the query in Logs Insights |
| A tag of a log alarm is missing after a change | Cloud Control changes tags by position, and AWS may keep another order | Correct it in the console |
| No message arrives | The policy of the topic or its KMS key does not allow CloudWatch | See [Security](#security--compliance-guardrails) |

### Sandbox test

`tests/sandbox` creates one alarm of each kind, two on an empty log group with their roles, a composite alarm and a mute rule, and then changes the search. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs a few cents and leaves nothing behind. It works in every Region that has PromQL: not in Bahrain, UAE (both have no log alarms either), Israel, Chile, GovCloud and China.
- It sends no message, so it does not show log lines in an e-mail.
- **Not confirmed without AWS:** the AWS docs name metric, PromQL and composite alarms as parts of a composite alarm and of a mute rule, and do not name
  log alarms. The test tries both.

## AWS References

- Alarms: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/AlarmThatSendsEmail.html>
- Log alarms: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-log.html>, their roles: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Alarm-On-Logs.html>
- Composite alarms: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Create_Composite_Alarm.html>
- Mute rules: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-mute-rules.html>
