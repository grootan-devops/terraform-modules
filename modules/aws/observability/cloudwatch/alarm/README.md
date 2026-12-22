# AWS CloudWatch Alarm Module

Creates CloudWatch metric alarms from a map of definitions and, optionally, alarm mute rules that
silence those alarms on a schedule. It is the alarm engine that every service module calls: the
service module owns its alarm keys, metrics and thresholds (standard 03 section 3.1) and passes the
resulting definitions here. One call creates one alarm per `alarms` key and one mute rule per
`mute_rules` key.

### Architecture & Managed Resources

```text
caller (service module or stack)
  |  application, environment, name, sns_topic_arn, alarms{key => definition}, mute_rules{key => rule}
  v
observability/cloudwatch/alarm
  |-- aws_cloudwatch_metric_alarm.this[key]      <application>-<environment>-<name>-<key>
  |       alarm_actions / ok_actions -> sns_topic_arn (or the per-alarm override)
  `-- aws_cloudwatch_alarm_mute_rule.this[key]   <application>-<environment>-<name>-<key>
          mute_targets -> alarm names of alarm_keys (alarms of this call only)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_cloudwatch_metric_alarm` | Owned, one per `alarms` key | Primary resource. Every mode of the provider: simple metric, metric math or Metrics Insights, anomaly detection, PromQL, wall-clock window, warm-up. |
| `aws_cloudwatch_alarm_mute_rule` | Owned, one per `mute_rules` key | Mutes only alarms created by the same call. |
| SNS topic, its policy, its KMS key | Referenced (`sns_topic_arn`) | Owned by the caller. |
| Lambda, Auto Scaling, EC2, SSM, Incident Manager, AIOps action targets | Referenced (per-alarm action lists) | Owned by the caller. The module checks the ARN family only. |

Out of scope: composite alarms (a separate module), log alarms (`PutLogAlarm` has no provider
resource at 6.75.0), dashboards, metric filters, and mute rules for alarms owned by other calls.

**Modes.** Each alarm has exactly one mode:

| Mode | Set | Not allowed |
| --- | --- | --- |
| Simple metric | `namespace`, `metric_name`, `period`, one of `statistic` or `extended_statistic` | `metric_queries`, `promql_query` |
| Metric math, Metrics Insights, anomaly detection | `metric_queries` (1 to 20, keyed by query id) | `metric_name`, `namespace`, `period`, `statistic`, `extended_statistic`, top-level `unit` and `dimensions` (set them on each query), `promql_query` |
| PromQL | `promql_query`, `evaluation_interval` | every metric-alarm field (`comparison_operator`, `threshold`, `threshold_metric_id`, `evaluation_periods`, `datapoints_to_alarm`, `namespace`, `metric_name`, `dimensions`, `statistic`, `extended_statistic`, `unit`, `period`, `evaluate_low_sample_count_percentiles`, `treat_missing_data`), `wall_clock_window` |

**Actions.** `alarm_actions` and `ok_actions` default to `[sns_topic_arn]`, or `[]` when
`sns_topic_arn` is null. `insufficient_data_actions` defaults to `[]`. A per-alarm list replaces the
default, so `ok_actions = []` turns OK notifications off for one alarm.

**Alarm keys.** This module defines no alarm keys of its own. Keys come from the caller and are
documented in the calling service module's README. The `alarms.create` switch, `disabled` and
`thresholds` of standard 03 section 3.1 live in each service module's `alarms` object; this module
has no `create` input, and an empty `alarms` map creates nothing.

**Baseline items that do not apply** (standard 03):

| Item | Why |
| --- | --- |
| `kms_key_arn` (3.3) and the `kms_key_arn` output (04) | Neither resource has an encryption-at-rest argument. Alarm and mute rule configuration is stored by CloudWatch. |
| `permissions_boundary_arn` (3.4) | The module creates no IAM role. |
| Backup (3.2) | Alarm configuration is Terraform state; recovery is a re-apply. |
| `ha` (3.5) | CloudWatch alarms are regional; there is no AZ setting. Run the module in each Region that needs alarms. |
| Logging (3.7) | The module creates no log group. Alarm history is kept by CloudWatch. |
| Top-level `create` (02) | Not allowed; an empty `alarms` map creates nothing. |

**Outputs deviation (standard 04).** A multi-alarm module has no single primary resource, so the
keyed maps `alarm_arns`, `alarm_names`, `mute_rule_arns` and `mute_rule_names` replace the
singular `id`, `arn` and `name`. `id` is not exported: the provider documents it as "the ID of the
health check" (a documentation error), and the import identity is the alarm name.

### Security & Compliance Guardrails

- **No encryption setting.** Neither resource supports a customer managed key. Do not put secrets
  in descriptions, dimensions, expressions or PromQL queries: they are stored in plain text in
  CloudWatch and in Terraform state. No input is `sensitive`.
- **Silent alarms.** With `sns_topic_arn = null` and no per-alarm actions, alarms change state but
  notify nobody. The module allows this; calling service modules warn about it.
- **Actions are not verified.** CloudWatch does not test alarm actions, and this module checks only
  the ARN family (`sns`, `lambda`, `autoscaling`, `automate`, `swf`, `ssm`, `ssm-incidents`,
  `aiops`; `aiops` only in `alarm_actions`). A missing topic policy or key grant fails silently at
  notification time.
- **SNS topic policy** (the topic owner adds it; `integration/sns` writes it):

  | Effect | Principal | Action | Resource | Condition |
  | --- | --- | --- | --- | --- |
  | Allow | `cloudwatch.amazonaws.com` | `SNS:Publish` | the topic ARN | `ArnLike aws:SourceArn = arn:aws:cloudwatch:<region>:<account>:alarm:*` and `StringEquals aws:SourceAccount = <account>` |

  If an alarm ARN contains non-ASCII characters, use only the `aws:SourceAccount` condition.
- **KMS key policy for an encrypted SNS topic.** The caller adds this statement when it creates the
  topic's key with `security/kms`, as one `service_principals` entry. `security/kms` accepts exact
  action names only (no wildcards such as `kms:GenerateDataKey*`) and requires each service principal
  to carry `source_accounts`, `source_arns` or `encryption_context`:

  ```hcl
  service_principals = {
    cloudwatch_alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
  ```

  The SNS key management guide lists `kms:GenerateDataKey*` for CloudWatch; the exact
  `kms:GenerateDataKey` and the `aws:SourceAccount` condition are not yet confirmed in a sandbox
  delivery test.
- **Cross-account metrics** (`metric_queries[*].account_id`): the sharing account needs the
  `CloudWatch-CrossAccountSharingRole`, and the monitoring account the
  `AWSServiceRoleForCloudWatchCrossAccount` service-linked role.
- **Deployer IAM** (the identity that runs Terraform): `cloudwatch:PutMetricAlarm`,
  `cloudwatch:DescribeAlarms`, `cloudwatch:DeleteAlarms`, `cloudwatch:TagResource`,
  `cloudwatch:UntagResource`, `cloudwatch:ListTagsForResource`, `cloudwatch:PutAlarmMuteRule`,
  `cloudwatch:GetAlarmMuteRule`, `cloudwatch:DeleteAlarmMuteRule`; `iam:CreateServiceLinkedRole`
  when an alarm uses EC2 (`automate`) or Systems Manager actions. `cloudwatch:PutAlarmMuteRule` is
  authorized on the mute rule and also on each alarm it targets, so a policy scoped by resource
  must also allow it on every targeted alarm ARN
  (`arn:aws:cloudwatch:<region>:<account>:alarm:<application>-<environment>-<name>-*`). SCPs can restrict alarm actions
  with the condition keys `cloudwatch:AlarmActions` and `cloudwatch:AlarmTagsPropagationEnabled`.
- **Muted alerts.** An active mute rule suppresses actions of its alarms. When the window ends,
  actions run only if the alarm's state differs from its state when the window started.
- **No guardrails, no environment logic.** No default or check reads `environment`.
- Security best practices: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| hashicorp/aws | `>= 6.75.0` |

Validated against `hashicorp/aws` 6.75.0 (argument names checked with
`terraform providers schema -json`). The module declares no provider block and no provider alias;
the calling stack's `aws` provider sets the Region.

## Usage Examples

### Minimal Working Example

```hcl
module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "dev"
  name          = "api"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"

  alarms = {
    queue_depth = {
      description         = "Messages are waiting in orders-dev-api. Check that the consumer is running."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 100
      dimensions = {
        QueueName = "orders-dev-api"
      }
    }
  }
}
```

### Complete Production Example

```hcl
module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "api"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"

  tags = {
    Team = "payments"
  }

  alarms = {
    queue_depth = {
      description                        = "Messages are waiting in orders-prod-api. Check that the consumer is running and scaled."
      namespace                          = "AWS/SQS"
      metric_name                        = "ApproximateNumberOfMessagesVisible"
      statistic                          = "Maximum"
      period                             = 60
      evaluation_periods                 = 5
      datapoints_to_alarm                = 3
      comparison_operator                = "GreaterThanOrEqualToThreshold"
      threshold                          = 1000
      treat_missing_data                 = "notBreaching"
      warm_up_period_duration_in_minutes = 15
      dimensions = {
        QueueName = "orders-prod-api"
      }
    }

    error_rate = {
      description         = "5xx rate is above 5 percent. Check the target group health and the last deploy."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 5
      evaluation_periods  = 2
      ok_actions          = []
      metric_queries = {
        e1 = {
          expression  = "m2/m1*100"
          label       = "5xx rate"
          return_data = true
        }
        m1 = {
          metric_name = "RequestCount"
          namespace   = "AWS/ApplicationELB"
          period      = 300
          stat        = "Sum"
        }
        m2 = {
          metric_name = "HTTPCode_ELB_5XX_Count"
          namespace   = "AWS/ApplicationELB"
          period      = 300
          stat        = "Sum"
        }
      }
    }

    cpu_promql = {
      description            = "Average CPU is above 80 percent. Scale out or find the hot path."
      promql_query           = "avg(cpu_utilization_percent) > 80"
      evaluation_interval    = 60
      promql_pending_period  = 300
      promql_recovery_period = 120
    }
  }

  mute_rules = {
    weekly_maintenance = {
      alarm_keys  = ["queue_depth"]
      expression  = "cron(0 2 * * SUN)"
      duration    = "PT2H"
      timezone    = "Europe/Berlin"
      start_date  = "2030-01-06T00:00:00Z"
      expire_date = "2030-12-31T23:59:00Z"
    }
  }
}
```

`examples/complete` adds anomaly detection, a percentile alarm, a wall-clock alarm, a per-alarm
Lambda action and an `at()` mute rule.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of every rendered name and the `Application` tag. Non-empty. | `string` | `**Required**` | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | `**Required**` | Yes |
| `name` | Name of the alarm set, usually the calling module's primary name. Non-empty. | `string` | `**Required**` | Yes |
| `tags` | Caller tags merged under the mandatory tags. At most 46; no key starting with `aws:`. | `map(string)` | `{}` | No |
| `sns_topic_arn` | SNS topic ARN used as the default alarm and OK action. | `string` | `null` | No |
| `alarms` | Metric alarms keyed by stable alarm key (fields below). | `map(object({...}))` | `{}` | No |
| `mute_rules` | Mute rules keyed by stable rule key (fields below). | `map(object({...}))` | `{}` | No |

Keys of `alarms` and `mute_rules` match `^[a-z][a-z0-9_]{0,63}$`. The rendered name
`<application>-<environment>-<name>-<key>` is at most 255 characters (`AlarmName` and mute rule
`Name` limit).

**`alarms` entry fields** (flat; only `description` is required):

| Field | Type | Default | Maps to |
| --- | --- | --- | --- |
| `description` | `string` | `**Required**` | `alarm_description` |
| `comparison_operator` | `string` | `null` | `comparison_operator` (required outside PromQL) |
| `threshold` | `number` | `null` | `threshold` |
| `threshold_metric_id` | `string` | `null` | `threshold_metric_id` |
| `evaluation_periods` | `number` | `null` | `evaluation_periods` (required outside PromQL) |
| `datapoints_to_alarm` | `number` | `null` | `datapoints_to_alarm` |
| `namespace` | `string` | `null` | `namespace` |
| `metric_name` | `string` | `null` | `metric_name` |
| `dimensions` | `map(string)` | `{}` | `dimensions` |
| `statistic` | `string` | `null` | `statistic` |
| `extended_statistic` | `string` | `null` | `extended_statistic` |
| `unit` | `string` | `null` | `unit` |
| `period` | `number` | `null` | `period` (required in simple mode) |
| `treat_missing_data` | `string` | `null`, rendered as `"missing"` outside PromQL | `treat_missing_data` |
| `evaluate_low_sample_count_percentiles` | `string` | `null` | `evaluate_low_sample_count_percentiles` |
| `actions_enabled` | `bool` | `true` | `actions_enabled` |
| `alarm_actions` | `list(string)` | `null` (uses `[sns_topic_arn]`) | `alarm_actions` |
| `ok_actions` | `list(string)` | `null` (uses `[sns_topic_arn]`) | `ok_actions` |
| `insufficient_data_actions` | `list(string)` | `null` (uses `[]`) | `insufficient_data_actions` |
| `metric_queries` | `map(object({...}))`, key = query id | `{}` | `metric_query` blocks |
| `promql_query` | `string` | `null` | `evaluation_criteria.promql_criteria.query` |
| `promql_pending_period` | `number` | `null` | `promql_criteria.pending_period` |
| `promql_recovery_period` | `number` | `null` | `promql_criteria.recovery_period` |
| `evaluation_interval` | `number` | `null` | `evaluation_interval` (PromQL only) |
| `wall_clock_window` | `bool` | `false` | `evaluation_window.wall_clock_window` block |
| `wall_clock_timezone` | `string` | `null` (UTC) | `wall_clock_window.timezone` (1 to 50 characters) |
| `warm_up_period_duration_in_minutes` | `number` | `null` | `warm_up_configuration.warm_up_period_duration_in_minutes` |
| `warm_up_only_start_evaluating_after_warm_up_period_ends` | `bool` | `false` | `warm_up_configuration.only_start_evaluating_after_warm_up_period_ends` |

**`metric_queries` entry fields** (key = query `id`, `^[a-z][A-Za-z0-9_]{0,254}$`):

| Field | Type | Default | Maps to |
| --- | --- | --- | --- |
| `expression` | `string` | `null` | `metric_query.expression` (metric math or Metrics Insights) |
| `metric_name` | `string` | `null` | `metric.metric_name`; renders the `metric` block |
| `namespace` | `string` | `null` | `metric.namespace` (required with `metric_name`) |
| `stat` | `string` | `null` | `metric.stat` (required with `metric_name`; a basic or extended statistic) |
| `period` | `number` | `null` | `metric.period` with `metric_name` (required); `metric_query.period` with `expression` |
| `dimensions` | `map(string)` | `{}` | `metric.dimensions` |
| `unit` | `string` | `null` | `metric.unit` |
| `account_id` | `string` | `null` | `metric_query.account_id` (12 digits) |
| `label` | `string` | `null` | `metric_query.label` |
| `return_data` | `bool` | `false` | `metric_query.return_data` |

**`mute_rules` entry fields:**

| Field | Type | Default | Maps to |
| --- | --- | --- | --- |
| `alarm_keys` | `set(string)` | `**Required**` | `mute_targets.alarm_names` (the rendered names, sorted) |
| `expression` | `string` | `**Required**` | `rule.schedule.expression`: `cron(...)` or `at(yyyy-MM-ddThh:mm)` |
| `duration` | `string` | `**Required**` | `rule.schedule.duration`: day, hour and minute fields only (`PnDTnHnM`, for example `PT30M`, `PT4H`, `P1DT12H`), from 1 minute to 15 days. Week (`W`) and second (`S`) fields are rejected; this is a deviation from spec section 3 (see Deviations from the Spec). |
| `timezone` | `string` | `null` (UTC) | `rule.schedule.timezone` (1 to 50 characters) |
| `description` | `string` | `null` | `description` |
| `start_date` | `string` | `null` | `start_date` (RFC 3339, seconds `00`) |
| `expire_date` | `string` | `null` | `expire_date` (RFC 3339, seconds `00`) |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `alarm_arns` | Map of alarm key to alarm ARN. `{}` when `alarms` is empty. | No |
| `alarm_names` | Map of alarm key to alarm name. `{}` when `alarms` is empty. | No |
| `mute_rule_arns` | Map of mute rule key to mute rule ARN. `{}` when `mute_rules` is empty. | No |
| `mute_rule_names` | Map of mute rule key to mute rule name. `{}` when `mute_rules` is empty. | No |

## Plan-time Validation

Every rule below fails at plan with a message that names the key, the value given and the allowed
values (standard 08 section 8.9). Each has a negative run in `tests/unit.tftest.hcl`.

| Input | Rule |
| --- | --- |
| `environment` | `dev`, `staging` or `prod` |
| `application`, `name` | Non-empty |
| `tags` | At most 46 entries; no key starting with `aws:` (any casing) |
| `sns_topic_arn` | Null or `^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\.fifo)?$` |
| `alarms` keys | `^[a-z][a-z0-9_]{0,63}$`; rendered name at most 255 characters |
| Mode | Exactly one of simple (`namespace` and `metric_name`), non-empty `metric_queries`, or `promql_query`; `metric_queries` with `metric_name`, `namespace`, `period`, `statistic`, `extended_statistic`, `unit` or top-level `dimensions` fails |
| Statistic | Simple mode: exactly one of `statistic` (`SampleCount`, `Average`, `Sum`, `Minimum`, `Maximum`) or `extended_statistic` (`^((p\|tm\|tc\|ts\|wm)[0-9]+(\.[0-9]+)?\|IQM\|(PR\|TC\|TM\|TS\|WM)\(.+\))$`; numeric ranges are left to AWS) |
| `description` | Non-empty, at most 1024 characters |
| `comparison_operator` | One of the 7 operators, required outside PromQL; anomaly operators need `threshold_metric_id` and a null `threshold`; static operators need `threshold` and a null `threshold_metric_id`; `threshold_metric_id` names a `metric_queries` key |
| `evaluation_periods`, `datapoints_to_alarm` | `evaluation_periods` >= 1, required outside PromQL; `datapoints_to_alarm` from 1 to `evaluation_periods` (an inference from "M out of N"; AWS does not state it on the API page) |
| `period` | 10, 20, 30 or a multiple of 60, required in simple mode; `period * evaluation_periods` <= 604800, and <= 86400 when `period` < 3600. With `metric_queries`, the largest query `period` is used in this product |
| `treat_missing_data` | `missing`, `ignore`, `breaching`, `notBreaching`; not with `promql_query` |
| `evaluate_low_sample_count_percentiles` | `evaluate` or `ignore`, only with `extended_statistic` |
| `unit` (alarm and query) | One of the 27 PutMetricAlarm units |
| `dimensions` (alarm and query) | At most 30 |
| `namespace` (alarm and query) | 1 to 255 characters, not starting with `:` |
| `metric_queries` | At most 20; not with top-level `metric_name`, `namespace`, `period`, `statistic`, `extended_statistic`, `unit` or `dimensions`; key `^[a-z][A-Za-z0-9_]{0,254}$`; exactly one of `metric_name` or `expression`; `namespace`, `stat`, `period` with `metric_name`; `stat` a basic statistic or an extended statistic form; `account_id` 12 digits; `period` 1, 5, 10, 20, 30 or a multiple of 60; at least one `return_data = true` |
| PromQL | `evaluation_interval` required, 10, 20, 30 or a multiple of 60, from 10 to 3600; pending and recovery periods 0 to 86400; no metric-alarm fields; no `wall_clock_window`; `evaluation_interval`, `promql_pending_period` and `promql_recovery_period` rejected without `promql_query` |
| Wall clock | `wall_clock_window = true` needs `period` in 60, 300, 3600, 86400, 604800. With `metric_queries`, at least one query must set a `period` (expression queries may leave it unset), and every query `period` that is set must be one of these values; `wall_clock_timezone` is 1 to 50 characters and needs `wall_clock_window` |
| Warm-up | Duration 1 to 2880 minutes; the `only_start` flag needs the duration |
| Actions | At most 5 per list; each ARN matches `^arn:aws[a-z-]*:(sns\|lambda\|autoscaling\|automate\|swf\|ssm\|ssm-incidents\|aiops):`; no `autoscaling` ARN with `threshold_metric_id`; `aiops` ARNs only in `alarm_actions`, never in `ok_actions` or `insufficient_data_actions` |
| `mute_rules` keys | `^[a-z][a-z0-9_]{0,63}$`; rendered name at most 255 characters |
| `mute_rules` fields | `description` at most 1024; `alarm_keys` 1 to 100, each an `alarms` key; `expression` `cron(...)` or `at(yyyy-MM-ddThh:mm)`; `duration` day, hour and minute fields only, from 1 minute to 15 days; dates RFC 3339 with seconds `00`, not with `at()`, `expire_date` after `start_date`; `timezone` 1 to 50 characters |

Known gap: time zone names (`wall_clock_timezone`, mute rule `timezone`) are checked for length
(1 to 50 characters) only; IANA names cannot be enumerated at plan time, so AWS rejects an unknown zone at apply.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| `PutMetricAlarm` request rate | 3 requests per second per Region (adjustable). One call creates N alarms, so large maps can throttle; lower `terraform apply -parallelism` if they do. | CloudWatch service quotas |
| Metrics Insights alarms | 200 per account and Region | CloudWatch service quotas |
| PromQL alarms | 15,000 per account and Region | CloudWatch service quotas |
| Mute rules | 2,000 per account and Region (not adjustable) | CloudWatch service quotas |
| Tags per alarm or mute rule | 50, including provider `default_tags`; the module uses 4 | Tagging limits |
| Alarm count | See the quota page; the API documents `LimitExceeded` for `PutMetricAlarm` | <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_limits.html> |

**Cost.** A `period` of 10, 20 or 30 seconds creates a high-resolution alarm, which costs more than
a standard alarm. See CloudWatch pricing.

## Operations and Caveats

- **Renaming a key recreates the alarm or mute rule**: names are built from keys, and a changed
  `alarm_name` or mute rule `name` replaces the resource. Keep keys static in the caller; record
  renames in `CHANGELOG.md` (standard 05). There are no `moved` blocks.
- **Name collisions.** Alarm and mute rule names are unique per account and Region. Two calls with
  the same `application`, `environment`, `name` and key collide; each service module passes its
  own primary `name`.
- **Warm-up applies once**, at creation. Changing the warm-up configuration later does not start a
  new warm-up period.
- **Tags on update.** `PutMetricAlarm` ignores `Tags` on an existing alarm. Whether a tag change on an
  existing alarm reaches AWS is checked by the `update_tags` run of `tests/sandbox/integration.tftest.hcl`
  in the sandbox; it has not been verified yet.
- **Mute rules and removed alarms.** `alarm_keys` must name keys of `alarms`, so removing an alarm
  that a mute rule targets fails at plan.
- **Missing data on DynamoDB.** AWS documents that `AWS/DynamoDB` alarms treat missing data
  specially; callers set `treat_missing_data` explicitly for DynamoDB metrics.
- **Failure modes.** A wrong metric name, namespace or dimension creates an alarm that stays in
  `INSUFFICIENT_DATA`; a missing topic policy or key grant drops notifications without an error.
  Check new alarms in the console after the first apply, and test a notification with
  `aws cloudwatch set-alarm-state` in a non-production account.
- **Recovery.** Re-apply the configuration. Alarm history is not restored.

## Testing

- **Unit tests** (`tests/unit.tftest.hcl`): mock provider only, no AWS access. A plain
  `terraform test` in the module directory runs only this file, because Terraform reads test files
  from the top level of `tests/` and does not descend into subdirectories.
- **Sandbox integration test** (`tests/sandbox/integration.tftest.hcl`): creates real alarms and a
  mute rule, and destroys them at the end of the run. It never runs in CI. Run it only in the
  sandbox account, from the module directory, with that account's credentials and Region set:

  ```bash
  terraform init -backend=false
  terraform test -test-directory=tests/sandbox
  ```

  It checks the extended statistic forms `p99.9`, `tm90` and `IQM`, and whether a tag change on
  an existing alarm reaches AWS.
- **Example lock files.** `examples/minimal` and `examples/complete` commit their
  `.terraform.lock.hcl` (`hashicorp/aws` 6.75.0, hashes for `linux_amd64`, `linux_arm64`,
  `darwin_amd64` and `darwin_arm64`) so example runs are reproducible. The repository `.gitignore`
  ignores lock files except `examples/**/.terraform.lock.hcl`. Refresh them with
  `terraform providers lock` in each example when the provider floor changes.

## Deviations from the Spec

| Spec item | Module behaviour | Why |
| --- | --- | --- |
| Section 3, mute rule `duration` ("ISO-8601 duration from `PT1M` to `P15D`") | Accepts day, hour and minute fields only (`PnDTnHnM`), 1 minute to 15 days. Week (`W`) and second (`S`) fields fail at plan. | Which ISO 8601 fields AWS accepts was not checked; the module accepts only day, hour and minute forms (the provider examples use `PT4H`). Week and second forms can be added after a sandbox check. |
| Section 3, `treat_missing_data` default `"missing"` | The input defaults to `null`. The module passes `"missing"` (or the set value) for every non-PromQL alarm. With `promql_query` the module passes `null`; the provider (v6.75.0) still sends its default `"missing"`. | Makes "not set with `promql_query`" checkable. The value sent to AWS matches the spec. |
| Section 3, wall-clock rule ("requires `period` in ...") | With `metric_queries`, the query periods are checked instead of the top-level `period`, which that mode forbids. | Read literally, the spec rule would block wall clock on every `metric_queries` alarm. |
| Section 3, period product | With `metric_queries`, the largest query `period` is used in `period * evaluation_periods`. | The top-level `period` is not set in that mode. |
| Section 3, validation list | Extra checks: `period` required in simple mode; `comparison_operator` required outside PromQL; PromQL pending and recovery periods rejected without `promql_query`; static operators reject `threshold_metric_id`; top-level `unit` and `dimensions` rejected with `metric_queries`; `aiops` actions only in `alarm_actions`; dimension and namespace limits also on queries; query `stat` and `account_id` checked; tag keys starting with `aws:` rejected. | Standard 08 section 8.9: catch known-invalid input at plan. |
| Section 4, outputs | Keyed maps replace singular `id`, `arn` and `name`. | Stated in the spec; see Architecture & Managed Resources. |

## Open Items

- **`mute_rules` in service modules (spec section 8 item 12).** Standard 03 section 3.1 has no
  `mute_rules` field. Not decided; service modules pass `{}` until it is.

## References

- PutMetricAlarm: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/APIReference/API_PutMetricAlarm.html>
- PutAlarmMuteRule: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/APIReference/API_PutAlarmMuteRule.html>
- MetricDataQuery: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/APIReference/API_MetricDataQuery.html>
- Alarm evaluation and missing data: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarms-and-missing-data.html>
- Alarm warm-up: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-warm-up.html>
- Alarm mute rules: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-mute-rules.html>
- Notifying users on alarm changes: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Notify_Users_Alarm_Changes.html>
- SNS key management: <https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html>
- SNS access policy use cases: <https://docs.aws.amazon.com/sns/latest/dg/sns-access-policy-use-cases.html>
- Service quotas: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_limits.html>
- Service authorization reference: <https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazoncloudwatch.html>
- Provider docs (v6.75.0): `website/docs/r/cloudwatch_metric_alarm.html.markdown`, `website/docs/r/cloudwatch_alarm_mute_rule.html.markdown`
