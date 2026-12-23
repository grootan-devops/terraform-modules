# AWS CloudWatch Alarm Module

Creates CloudWatch alarms and sends their messages to an SNS topic: metric alarms, composite alarms that combine others,
and mute rules for planned work. Every service module of this repository uses it for its own alarms.

With only the required inputs it creates nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  alarmsin[alarms] --> metric["aws_cloudwatch_metric_alarm.this[key]"]
  compin[composite_alarms] --> comp["aws_cloudwatch_composite_alarm.this[key]"]
  comp -->|alarm_rule| metric
  mutein[mute_rules] --> mute["aws_cloudwatch_alarm_mute_rule.this[key]"]
  mute -->|alarm_names| metric
  mute -->|alarm_names| comp
  topic[sns_topic_arn] --> metric
  topic --> comp
  metric -->|message| sns[Your SNS topic]
  comp -->|message| sns
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_metric_alarm.this["<key>"]` | One per entry | `alarms` |
| `aws_cloudwatch_composite_alarm.this["<key>"]` | One per entry | `composite_alarms` |
| `aws_cloudwatch_alarm_mute_rule.this["<key>"]` | One per entry | `mute_rules` |

Everything is named `<application>-<environment>-<name>-<key>`.

#### Choosing inputs

Each entry of `alarms` has exactly one way to get its number:

| You need | Set |
| --- | --- |
| An alarm on one metric | `namespace`, `metric_name`, `period`, and `statistic` or `extended_statistic` (such as `p99`) |
| A calculation, such as errors as a percentage | `metric_queries`, with `return_data = true` on the result |
| "Not as usual" instead of a fixed limit | `metric_queries` with `ANOMALY_DETECTION_BAND`, and `threshold_metric_id` instead of `threshold` |
| A metric of another account | `metric_queries` with `account_id` |
| A PromQL query, for OpenTelemetry metrics | `promql_query` and `evaluation_interval` |

| You also need | Use |
| --- | --- |
| One message for one problem, instead of ten | `composite_alarms`, and `alarm_actions = []` on the alarms in it |
| Silence during planned work | `mute_rules` |
| Silence while another alarm is on, such as "deploy is running" | `composite_alarms[*].suppressor` |
| No alarm for the first minutes | `warm_up_period_duration_in_minutes` |
| Another topic, or a Lambda function, for one alarm | `alarm_actions` and `ok_actions` of that alarm |
| Alarms on something that another module here creates | The `alarms` input of that module first. It knows the right metrics |

**The rule of a composite alarm** uses keys, not names: `ALARM(cpu) AND NOT ALARM(deploy)`. A key is one of `alarms`, or
one of its own `other_alarms`, which holds names or ARNs from elsewhere. You can write `ALARM`, `OK`,
`INSUFFICIENT_DATA`, `AND`, `OR`, `NOT`, `AT_LEAST(2, ALARM, (a, b, c))` and parentheses.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `metric_queries[*].account_id` watches a metric of another account. That account must share it, with `observability/cloudwatch/cross-account-observability`. The SNS topic may be in another account too, if its policy allows it |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. An alarm sees only metrics of its own Region |
| Copy it to other Regions | Not supported by AWS. Call the module for each Region with the same inputs |

#### Argument coverage

Every argument of the three resources in `hashicorp/aws` v6.75.0, and the input that sets it.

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
| All | `region` | Not an input: the provider's Region |

#### What this module cannot set

The Terraform provider has no resource for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Alarms directly on a log query | Console or `aws cloudwatch put-log-alarm`. Or count log lines with `metric_filters` of `log-group` and use an alarm on that metric |

#### What Terraform does not show

- Whether a message arrives. CloudWatch does not test the topic: use `aws cloudwatch set-alarm-state` to try it.
- That an alarm has no data, because of a wrong dimension. It stays in "Insufficient data" in the console.

### Security & Compliance Guardrails

- **An alarm without a topic tells nobody.** With `sns_topic_arn = null` and no actions, only the console shows it.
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

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported: an alarm has no KMS setting. The SNS topic keeps its own key, see above. |
| Deletion protection | CloudWatch has no such switch. |
| Backup | Not needed: the code recreates every alarm. The history of an alarm is lost. |
| High availability | CloudWatch is Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | This is the module that makes them. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each alarm. Nothing grows. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and CloudWatch alarms was on none of the AWS maintenance,
sunset or shutdown lists.

AWS charges for each alarm. A composite alarm costs more than a metric alarm, and mute rules are free.

## Usage Examples

### Minimal Working Example

```hcl
module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "api"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"

  alarms = {
    queue_depth = {
      description         = "Messages are waiting. Check that the consumer is running."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      dimensions          = { QueueName = "orders-prod-api" }
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
      threshold           = 1000
    }
  }
}
```

### Complete Production Example

Everything from start to end: a KMS key that CloudWatch may use, an SNS topic that sends to a chat function, every kind of
alarm, three composite alarms and two mute rules. All names and IDs are placeholders.

- The two Lambda functions exist already. The pager, which alarms call without SNS, must allow
  `lambda.alarms.cloudwatch.amazonaws.com`.
- `orders-prod-deploy-running` and `orders-prod-maintenance` are alarms from elsewhere.
- `partner_errors` needs the link of `cross-account-observability` to account `444455556666`.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "alerts"

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }

  subscriptions = {
    chat = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-chat" }
  }
}

module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "api"
  sns_topic_arn = module.alerts.arn

  tags = {
    Team = "payments"
  }

  alarms = {
    queue_depth = {
      description                        = "Messages are waiting in orders-prod-api. Check that the consumer is running and scaled."
      namespace                          = "AWS/SQS"
      metric_name                        = "ApproximateNumberOfMessagesVisible"
      dimensions                         = { QueueName = "orders-prod-api" }
      statistic                          = "Maximum"
      period                             = 60
      evaluation_periods                 = 5
      datapoints_to_alarm                = 3
      comparison_operator                = "GreaterThanOrEqualToThreshold"
      threshold                          = 1000
      treat_missing_data                 = "notBreaching"
      warm_up_period_duration_in_minutes = 15
    }

    latency_p99 = {
      description                           = "p99 latency is above 2 seconds. Check the slowest dependency in the trace view."
      namespace                             = "AWS/ApplicationELB"
      metric_name                           = "TargetResponseTime"
      dimensions                            = { LoadBalancer = "app/orders-prod/0123456789abcdef" }
      extended_statistic                    = "p99"
      evaluate_low_sample_count_percentiles = "ignore"
      unit                                  = "Seconds"
      period                                = 300
      evaluation_periods                    = 3
      comparison_operator                   = "GreaterThanThreshold"
      threshold                             = 2
      alarm_actions                         = []
      ok_actions                            = []
    }

    error_rate = {
      description         = "The 5xx rate is above 5 percent. Check the target group health and the last deploy."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 5
      evaluation_periods  = 2
      alarm_actions       = []
      ok_actions          = []
      metric_queries = {
        rate = {
          expression  = "errors / requests * 100"
          label       = "5xx rate"
          return_data = true
        }
        requests = {
          namespace   = "AWS/ApplicationELB"
          metric_name = "RequestCount"
          dimensions  = { LoadBalancer = "app/orders-prod/0123456789abcdef" }
          stat        = "Sum"
          period      = 300
          unit        = "Count"
        }
        errors = {
          namespace   = "AWS/ApplicationELB"
          metric_name = "HTTPCode_ELB_5XX_Count"
          dimensions  = { LoadBalancer = "app/orders-prod/0123456789abcdef" }
          stat        = "Sum"
          period      = 300
          unit        = "Count"
        }
      }
    }

    healthy_hosts = {
      description         = "No healthy target is left. Check the health check path and the last deploy."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "HealthyHostCount"
      dimensions          = { LoadBalancer = "app/orders-prod/0123456789abcdef", TargetGroup = "targetgroup/orders-prod-api/0123456789abcdef" }
      statistic           = "Minimum"
      period              = 60
      evaluation_periods  = 3
      comparison_operator = "LessThanThreshold"
      threshold           = 1
      treat_missing_data  = "breaching"
      alarm_actions       = []
      ok_actions          = []
    }

    cpu_band = {
      description         = "CPU is above its usual band. Compare with the deploy history."
      comparison_operator = "GreaterThanUpperThreshold"
      threshold_metric_id = "band"
      evaluation_periods  = 3
      metric_queries = {
        band = {
          expression  = "ANOMALY_DETECTION_BAND(cpu, 2)"
          label       = "CPU (expected)"
          return_data = true
        }
        cpu = {
          namespace   = "AWS/EC2"
          metric_name = "CPUUtilization"
          dimensions  = { AutoScalingGroupName = "orders-prod-api" }
          stat        = "Average"
          period      = 300
          return_data = true
        }
      }
    }

    oldest_message = {
      description         = "A message in one of the queues is older than 15 minutes. Find the queue in the console."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 900
      evaluation_periods  = 3
      metric_queries = {
        oldest = {
          expression  = "SELECT MAX(ApproximateAgeOfOldestMessage) FROM SCHEMA(\"AWS/SQS\", QueueName)"
          label       = "Oldest message"
          period      = 60
          return_data = true
        }
      }
    }

    partner_errors = {
      description         = "The function of the partner account fails. Tell the partner team."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      evaluation_periods  = 1
      treat_missing_data  = "ignore"
      metric_queries = {
        errors = {
          account_id  = "444455556666"
          namespace   = "AWS/Lambda"
          metric_name = "Errors"
          dimensions  = { FunctionName = "partner-prod-import" }
          stat        = "Sum"
          period      = 300
          return_data = true
        }
      }
    }

    daily_orders = {
      description               = "Fewer than 100 orders today. Check the checkout flow."
      namespace                 = "Orders"
      metric_name               = "OrdersPlaced"
      statistic                 = "Sum"
      period                    = 86400
      evaluation_periods        = 1
      comparison_operator       = "LessThanThreshold"
      threshold                 = 100
      wall_clock_window         = true
      wall_clock_timezone       = "Europe/Berlin"
      alarm_actions             = [module.alerts.arn, "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-pager"]
      ok_actions                = []
      insufficient_data_actions = [module.alerts.arn]
    }

    cpu_promql = {
      description            = "Average CPU is above 80 percent. Scale out or find the slow code."
      promql_query           = "avg(cpu_utilization_percent) > 80"
      evaluation_interval    = 60
      promql_pending_period  = 300
      promql_recovery_period = 120
    }

    new_api_errors = {
      description                                             = "On trial, sends no message yet. The new API answers with errors."
      namespace                                               = "AWS/ApiGateway"
      metric_name                                             = "5XXError"
      dimensions                                              = { ApiName = "orders-prod-v2" }
      statistic                                               = "Sum"
      period                                                  = 60
      evaluation_periods                                      = 5
      comparison_operator                                     = "GreaterThanThreshold"
      threshold                                               = 10
      actions_enabled                                         = false
      warm_up_period_duration_in_minutes                      = 60
      warm_up_only_start_evaluating_after_warm_up_period_ends = true
    }
  }

  composite_alarms = {
    unhealthy = {
      description  = "Customers notice this: errors or slow answers, and no deploy is running. Follow the orders runbook."
      rule         = "(ALARM(error_rate) OR ALARM(latency_p99)) AND NOT ALARM(deploy)"
      other_alarms = { deploy = "orders-prod-deploy-running" }
      suppressor   = { alarm = "orders-prod-maintenance", wait_seconds = 60, extension_seconds = 300 }
    }

    outage = {
      description               = "At least two signals are bad at once. Call the person on duty."
      rule                      = "AT_LEAST(2, ALARM, (error_rate, latency_p99, healthy_hosts))"
      alarm_actions             = [module.alerts.arn, "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-pager"]
      ok_actions                = [module.alerts.arn]
      insufficient_data_actions = [module.alerts.arn]
    }

    backlog = {
      description     = "On trial, sends no message yet. Messages wait although targets are healthy."
      rule            = "ALARM(queue_depth) AND OK(healthy_hosts)"
      actions_enabled = false
      suppressor      = { alarm = "cpu_band" }
    }
  }

  mute_rules = {
    weekly_maintenance = {
      alarm_keys  = ["queue_depth", "unhealthy", "outage"]
      expression  = "cron(0 2 * * SUN)"
      duration    = "PT2H"
      timezone    = "Europe/Berlin"
      description = "Weekly maintenance window."
      start_date  = "2030-01-06T00:00:00Z"
      expire_date = "2030-12-31T23:59:00Z"
    }

    migration = {
      alarm_keys = ["oldest_message"]
      expression = "at(2030-06-15T22:00)"
      duration   = "PT4H"
    }
  }
}

output "alarm_arns" {
  description = "ARN of each alarm, by key."
  value       = module.alarms.alarm_arns
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `sns_topic_arn` | Topic for messages when an alarm starts and ends. | `string` | `null` | No |
| `alarms` | Metric alarms by key. `description` is always required, see [Choosing inputs](#choosing-inputs). | `map(object({...}))` | `{}` | No |
| `composite_alarms` | Key to `{ description, rule, other_alarms = {}, actions_enabled = true, alarm_actions, ok_actions, insufficient_data_actions, suppressor = null }`. | `map(object({...}))` | `{}` | No |
| `mute_rules` | Key to `{ alarm_keys, expression, duration, timezone, description, start_date, expire_date }`. `expression` is `cron(...)` or `at(...)`, `duration` such as `PT2H`. | `map(object({...}))` | `{}` | No |

Keys have lowercase letters, digits, `_` and `-`. `alarms` and `composite_alarms` must not use the same key.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `alarm_arns` | Key to ARN, of both kinds of alarms. | No |
| `alarm_names` | Key to name, of both kinds. Used by `composite_alarms[*].other_alarms` of another call. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Limits, descriptions, actions, rules | In place |
| `application`, `environment`, `name`, a key | Replaces the alarm. Its history is lost |
| `actions_enabled` of a composite alarm | Replaces it |
| Removing an alarm that a composite alarm uses | **Needs two applies:** first take it out of `rule`, then remove the alarm. AWS does not delete an alarm that is in use |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "Cannot delete ... as there are composite alarm(s) depending on it" | The alarm is still in a rule | See the row above |
| The alarm never leaves "Insufficient data" | A dimension or namespace is misspelled, or the service sends nothing | Compare with the metric in the console; set `treat_missing_data` |
| No message arrives | The policy of the topic or its KMS key does not allow CloudWatch | See [Security](#security--compliance-guardrails) |

### Sandbox test

`tests/sandbox` creates one alarm of each kind, a composite alarm and a mute rule. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs a few cents, leaves nothing behind and works in any Region.
- It sends no message.

## AWS References

- Alarms: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/AlarmThatSendsEmail.html
- Composite alarms: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Create_Composite_Alarm.html
- Mute rules: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-mute-rules.html
