# AWS CloudWatch Dashboard Module

Creates CloudWatch dashboards, and Contributor Insights rules to show on them.

- A **dashboard** puts graphs, log queries, alarm states and text on one page. You list what to show, and the module
  writes the
  JSON. A copy of the JSON from the console works too.
- An **insight rule** reads your logs and ranks who or what is most active: the customers with the most errors, the
  clients with
  the most traffic, the slowest pages.

With only the required inputs it creates nothing.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each app and environment |
| Price while idle | Each dashboard and each enabled rule by the month, after some free ones. Managed rules are never free |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `dashboards[*].widgets[*].alarm_arns` | `observability/cloudwatch/alarm` `alarm_arns`, `compute/ecs` `alarm_arns`, `database/rds/aurora` `alarm_arns` | State of the alarms |
| `dashboards[*].widgets[*].log_groups` | `observability/cloudwatch/log-group` `name` | Lines of the log |
| `dashboards[*].widgets[*].metrics[*].expression` | `observability/cloudwatch/dashboard` `insight_rule_names` | The top list as a graph |
| `insight_rules[*].log_groups` | `observability/cloudwatch/log-group` `name` | The logs behind the top list |

## Used by

| Output | Goes to |
| --- | --- |
| `insight_rule_names` | `observability/cloudwatch/alarm` `alarms[*].metric_queries[*].expression`, `observability/cloudwatch/dashboard` `dashboards[*].widgets[*].metrics[*].expression` |

## Values by environment

Make it in uat, preprod and prod with the same widgets. Dev can look at the console.

## Architecture & Managed Resources

```mermaid
flowchart LR
  dashin[dashboards] --> dash["aws_cloudwatch_dashboard.this[key]"]
  region[data.aws_region.current] -->|default Region of graphs| dash
  rulesin[insight_rules] --> rule["aws_cloudwatch_contributor_insight_rule.this[key]"]
  managedin[managed_insight_rules] --> managed["aws_cloudwatch_contributor_managed_insight_rule.this[key/template]"]
  dash -.->|shows| metrics[Metrics and alarms]
  dash -.->|queries| logs[Log groups]
  logs --> rule
  service[VPC endpoint service] --> managed
  rule -.->|INSIGHT_RULE_METRIC| dash
  rule -.->|INSIGHT_RULE_METRIC| alarm[Alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_dashboard.this["<key>"]` | One per entry | `dashboards` |
| `aws_cloudwatch_contributor_insight_rule.this["<key>"]` | One per entry | `insight_rules` |
| `aws_cloudwatch_contributor_managed_insight_rule.this["<key>/<template>"]` | One per template | `managed_insight_rules` |

Dashboards and rules are named `<application>-<environment>-<name>-<key>`. AWS names the managed rules.

### Choosing inputs

A dashboard has `widgets` or `body_json`. Each entry of `widgets` shows exactly one of these:

| You need | Set |
| --- | --- |
| Text, links, a heading | `text`, in Markdown |
| A graph or number | `metrics`, each with `namespace`, `name` and `dimensions` |
| A calculation | An entry of `metrics` with `expression`, which uses the `id` of the others. Hide those with `visible = false` |
| The top of an insight rule over time | An entry of `metrics` with `expression = "INSIGHT_RULE_METRIC('<rule name>', 'MaxContributorValue')"` |
| The result of a log query | `log_groups` and `log_query`. The module adds the `SOURCE` part of the query |
| The state of alarms | `alarm_arns`, from output `alarm_arns` of `alarm` or of any module with alarms |
| Something else: explorer, variables, own positions | `body_json` instead of `widgets`: build it in the console, then copy it from View/edit source |

Entries go from left to right on a grid 24 wide, and continue on the next line. The default size is 12 by 6, so two fit side
by side.

| For metrics only | Meaning |
| --- | --- |
| `view` | `timeSeries` (default), `singleValue`, `gauge` (needs `y_min` and `y_max`), `bar`, `pie`, `table` |
| `stat`, `period` | For all metrics of the widget: `Average` and 300 seconds. Each metric can have its own |
| `lines` | Horizontal lines, such as the limit of an alarm |
| `y_min`, `y_max`, `stacked` | The left axis, and areas on top of each other |

Log queries can use `view` too: `table` (default), `timeSeries`, `bar` or `pie`.

| You need a ranking | Set in `insight_rules` |
| --- | --- |
| By number of log lines | `log_groups` and `keys`, 1 to 4 fields such as `$.clientIp` |
| By a sum, such as bytes | `sum_of = "$.bytes"` too |
| Of only some log lines | `filters`, at most 4. A line must pass all of them |
| Of all log groups with the same start | A name that ends in `*`, such as `/orders/prod/*` |
| Of web server logs, which are not JSON | `log_format = "CLF"`, and `clf_fields` to name the positions: `{ "1" = "clientIp" }` |
| Paused, without cost | `enabled = false` |

Each filter has a `field` and exactly one of `in`, `not_in`, `starts_with` (lists of 1 to 10 texts), `greater_than`,
`less_than`,
`equal_to`, `not_equal_to` (a number) and `is_present` (true or false).

**`managed_insight_rules`** need no log group. For a VPC endpoint service the templates are
`VpcEndpointService-ActiveConnectionsByEndpointId-v1`,
and the same with `Bytes`, `NewConnections` or `RstPackets`.
`aws cloudwatch list-managed-insight-rules --resource-arn <arn>` lists them.
**Each template of each service is a rule with an own price, many times higher than that of a rule on your logs, and none is free.**
DynamoDB has its own switch on the table and does not use this module.

**An alarm** on a rule uses the same `INSIGHT_RULE_METRIC`, see the complete example.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `metrics[*].account_id` shows a metric, and `log_group_arns` of a rule reads a log group, of an account linked with `observability/cloudwatch/cross-account-observability` |
| Create it in another Region | Rules: one call for each Region. A rule reads only log groups of its own Region. Dashboards: not needed, they belong to the whole account, and `region` of a widget or metric shows another Region. **Two calls with the same dashboard name in two Regions overwrite each other** |
| Copy it to other Regions | Dashboards: not needed, every Region shows the same ones. Rules: not supported by AWS, call the module for each Region |

### Argument coverage

Every argument of the three resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_dashboard` | `dashboard_name` | Built from the name and the key |
| | `dashboard_body` | `dashboards[*].widgets` and `.start`, or `.body_json` |
| `aws_cloudwatch_contributor_insight_rule` | `rule_name`, `tags` | Built from the name, the key and `tags` |
| | `rule_definition` | The fields of `insight_rules` |
| | `rule_state` | `insight_rules[*].enabled` |
| `aws_cloudwatch_contributor_managed_insight_rule` | `resource_arn` | `managed_insight_rules[*].resource_arn` |
| | `template_name` | `managed_insight_rules[*].templates` |
| | `state` | `managed_insight_rules[*].enabled` |
| | `tags` | Built from the name, the key and `tags` |
| All | `region` | Not an input: the provider's Region |

### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Tags of a dashboard | Console or `aws cloudwatch tag-resource`. `tags` reaches only the rules |
| Sharing a dashboard with people who have no AWS account | Console, "Share dashboard" |
| A rule that reads log lines after the `transformer` of the log group | `aws cloudwatch put-insight-rule --apply-on-transformed-logs` |

### What Terraform does not show

- A graph or report without data, because a dimension, field or log group is misspelled. AWS accepts any name: open it once.
- A mistake inside `body_json` or a log query. AWS may accept it, and the widget then shows an error.
- Old log lines. A rule reads only what arrives after it is created.

## Security & Compliance Guardrails

- **Everyone who can read dashboards sees the text.** Do not put passwords in `text`, `log_query` or `body_json`. They
  are also in
  the Terraform state.
- **The report of a rule shows the values of `keys`** to everyone who can read Contributor Insights. Do not rank by
  names, e-mail
  addresses or tokens.
- A dashboard gives nobody access. Who opens it needs their own rights for the metrics, logs and alarms in it.
- A rule reads log groups without a role or policy of yours.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported: dashboards and rules have no KMS setting. The log groups keep their own key. |
| Deletion protection | CloudWatch has no such switch. |
| Backup | Not needed: the code recreates everything. The report of a new rule starts empty. |
| High availability | A dashboard belongs to the account and opens in every Region. Rules are Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | None of its own: use `observability/cloudwatch/alarm`. The complete example has an alarm on a rule, and shows alarms on a dashboard. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each dashboard and rule. Nothing grows. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 the
provider marked none of the resources or arguments as deprecated.

[AWS charges](https://aws.amazon.com/cloudwatch/pricing/) for each dashboard above a free number, for the data that log queries read
each time a widget loads, for each rule on your logs above the free one, for each log line that matches a rule, and for each managed rule.
The default quota is 100 rules in a Region.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Everything from start to end: a KMS key, an SNS topic, two encrypted log groups, two alarms, three dashboards with every
kind of
widget, four insight rules and two managed ones. All names and IDs are placeholders. The Lambda function, the load
balancer and
the VPC endpoint service exist already. `partner_calls` and the graph of account `444455556666` need the link of
`cross-account-observability`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. Letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Third part of every name. Letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags for the rules, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `dashboards` | Key to `{ widgets = [], body_json, start }`. Exactly one of `widgets` (at most 500) and `body_json`. See [Choosing inputs](#choosing-inputs). | `map(object({...}))` | `{}` | No |
| `insight_rules` | Rules on your logs by key. See [Choosing inputs](#choosing-inputs). | `map(object({...}))` | `{}` | No |
| `managed_insight_rules` | Key to `{ resource_arn, templates, enabled = true }`. | `map(object({...}))` | `{}` | No |

`start` is the time range when the dashboard opens, such as `-PT3H` or `-P7D`. It works only with `widgets`.

Fields of `widgets`: `title`, `width = 12`, `height = 6`, `region`, `view`, `text`, `metrics = []`, `stat = "Average"`,
`period = 300`, `stacked = false`, `y_min`, `y_max`, `lines = []` with `{ value, label }`, `log_groups = []`, `log_query`,
`alarm_arns = []`.

Fields of `metrics`: `namespace`, `name`, `dimensions = {}`, `expression`, `id`, `label`, `stat`, `period`, `axis = "left"`,
`visible = true`, `region`, `account_id`.

Fields of `insight_rules`: `log_groups = []` or `log_group_arns = []`, `keys`, `sum_of`, `filters = []`, `log_format =
"JSON"`,
`clf_fields = {}`, `enabled = true`.

Keys start with a lowercase letter and have only lowercase letters, digits, `_` and `-`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `dashboard_arns` | ARN of each dashboard, by key. | No |
| `dashboard_names` | Name of each dashboard, by key, as the console shows it. | No |
| `insight_rule_arns` | ARN of each rule: by key for `insight_rules`, by `<key>/<template>` for `managed_insight_rules`. | No |
| `insight_rule_names` | Name of each rule, with the same keys. For `INSIGHT_RULE_METRIC`. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Fields of `dashboards` | In place. Changes made in the console are overwritten |
| Fields of `insight_rules`, `enabled` | In place |
| `application`, `environment`, `name`, a key | Replaces the dashboard or rule. Links to the dashboard stop working, and the report of the rule can be lost |
| `tags` of a managed rule, its resource or template | Replaces the managed rule |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "The dashboard body is invalid" | `body_json` has a field that AWS does not know | Paste it in the console, which marks the line |
| A graph is empty | A dimension or the Region is wrong. A metric needs **all** its dimensions | Compare with the metric in the console |
| A dashboard changes back and forth | Two calls use the same name, often in two Regions | Use another `name`, or one call |
| The report of a rule is empty | The field names do not match, the log line is not JSON, or nothing has arrived yet | Compare `keys` with a log line |
| Some lines are not counted | A field in `keys` is missing, or the number in `sum_of` is above 1,000,000,000 | Filter with `is_present`, or use a smaller unit |
| Plan: "is ... characters as JSON" | Too many log groups in one rule | Use a name that ends in `*` |

### Sandbox test

`tests/sandbox` creates a log group, two dashboards (one with text, graphs, a gauge and a log query, one from
`body_json`) and
three rules: one that counts, one that adds up, and one for web server logs. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It may cost a few cents, leaves nothing behind and works in any Region.
- It does not test alarm widgets, `managed_insight_rules`, which need a VPC endpoint service, or `log_group_arns`, which
  need a
  monitoring account.

## AWS References

- Dashboards: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Dashboards.html>
- Dashboard body: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/APIReference/CloudWatch-Dashboard-Body-Structure.html>
- Contributor Insights: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/ContributorInsights.html>
- Rule syntax: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/ContributorInsights-RuleSyntax.html>
- Alarms and graphs of rules:
  <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/ContributorInsights-GraphReportData.html>
- VPC endpoint services: <https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-cloudwatch-metrics.html>
