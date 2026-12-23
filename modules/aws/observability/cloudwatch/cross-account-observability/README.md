# AWS CloudWatch Cross-Account Observability Module

Shows the metrics, logs and traces of many accounts in one **monitoring account**, so that nobody has to switch accounts to
find a problem. It uses the CloudWatch Observability Access Manager (OAM).

- The monitoring account has a **sink**. It says who may share, and what.
- Every other account has a **link** to that sink. It says what this account shares.

With only the required inputs it creates nothing. The data stays in its own account: nothing is copied.

### Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph source[Account that shares]
    data[Metrics, logs, traces] --> link["aws_oam_link.this[label]"]
  end
  subgraph monitoring[Monitoring account]
    sink["aws_oam_sink.this[0]"]
    policy["aws_oam_sink_policy.this[0]"] -->|allowed_sources, share| sink
    sink --> view[Dashboards, alarms, Logs Insights]
  end
  linksin[links] --> link
  sinkin[sink] --> sink
  sink -->|sink_arn| linksin
  link --> sink
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_oam_sink.this[0]` | When asked | `sink` |
| `aws_oam_sink_policy.this[0]` | With the sink | `sink.allowed_sources`, `sink.share` |
| `aws_oam_link.this["<label>"]` | One per entry | `links` |

The sink is named `<application>-<environment>-<name>`.

#### Choosing inputs

In the **monitoring account** set `sink`. AWS recommends an account of its own for this.

| Who may share | `sink.allowed_sources` |
| --- | --- |
| Some accounts | `["444455556666", "777788889999"]` |
| The whole organization, also new accounts | `["o-a1b2c3d4e5"]` |
| One OU and the OUs below it, also new accounts | `["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/"]`. The `/` at the end is needed |

In **every other account** set `links`.

| You need | Set in an entry of `links` |
| --- | --- |
| To share metrics and logs | Only `sink_arn` |
| To share more | `share`, see the table below |
| Only some log groups | `log_group_filter = "LogGroupName LIKE '/orders/%'"` |
| Only some metrics | `metric_filter = "Namespace IN ('AWS/SQS', 'Orders')"` |
| Another name in the monitoring account | `account_label`. `$AccountName`, `$AccountEmail` and `$AccountEmailNoDomain` work too |
| Two monitoring accounts, such as operations and security | Two entries, at most 5 |

What you can put in `share`, on both sides:

| Value | Shares |
| --- | --- |
| `metrics` | CloudWatch metrics |
| `logs` | Log groups |
| `traces` | X-Ray traces |
| `application_signals` | Services and service level objectives |
| `application_insights` | Applications of Application Insights |
| `internet_monitors` | Internet monitors of `network-monitoring` |

- **The sink must allow everything that a link shares**, or AWS refuses the whole link. Add it to the sink first.
- A filter takes `=`, `!=`, `IN`, `NOT IN`, `LIKE` and `NOT LIKE`, joined by at most five `AND` or `OR`. `LIKE` finds
  only the
  start of a name, so `%` comes at the end.
- **A link does not come by itself.** `allowed_sources` with an organization only allows it. Call the module in each
  account, or
  let AWS CloudFormation StackSets create the link in new accounts.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | That is what the module does: `sink` in the account that looks, `links` in the accounts that share |
| Create it in another Region | One call for each Region, for the sink and the links: `providers = { aws = aws.<alias> }`. AWS allows one sink for each account and Region |
| Copy it to other Regions | Not supported by AWS: a link works inside one Region. Dashboards can still show several Regions |

#### Argument coverage

Every argument of the three resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_oam_sink` | `name` | Built from the name |
| `aws_oam_sink_policy` | `sink_identifier` | The sink of the module |
| | `policy` | `sink.allowed_sources` and `sink.share` |
| `aws_oam_link` | `sink_identifier` | `links[*].sink_arn` |
| | `resource_types` | `links[*].share` |
| | `label_template` | `links[*].account_label` |
| | `link_configuration` | `links[*].log_group_filter` and `.metric_filter` |
| All with tags | `tags` | `tags` |
| All | `region`, `timeouts` | Not an input: the Region of the provider and the defaults |

#### What Terraform does not show

- Which accounts are linked. Look in the monitoring account under CloudWatch, Settings, or use
  `aws oam list-attached-links --sink-identifier <ARN>`.
- Old metric names. A metric appears in the monitoring account after its first new value.

### Security & Compliance Guardrails

- **Nobody can link without permission.** `allowed_sources` takes accounts, an organization or an OU, never everybody.
- **Both sides limit what is shared.** `share` on the sink is the most, `share` on the link is what the account gives. The
  default on both is only metrics and logs.
- **Logs can hold personal data.** Everybody who may read logs in the monitoring account then reads them. Use
  `log_group_filter`, and `data_protection` of `log-group`.
- The monitoring account can only read. It cannot change anything in the other accounts.
- `Resource = "*"` in the policy means the sink that the policy is on. AWS writes it this way.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not applicable: a sink and a link store no data, so there is no KMS input. Logs keep the key of their own log group. |
| Deletion protection | AWS has no such switch. It refuses to delete a sink that still has links. |
| Backup | Not applicable: the code is the only copy that is needed. |
| High availability | Managed by AWS in the Region. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | None. OAM publishes no metric. Alarms on metrics of other accounts are in the [complete example](#complete-production-example). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | The sink policy names who may connect. |
| Public access | Only the accounts or organization that you name. |
| Secrets | None. |
| Cost | Free for metrics and logs. The first copy of traces is free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider.

Sharing metrics, logs and Application Signals costs nothing extra, and the first copy of the traces is free. Queries and
alarms
in the monitoring account have their normal [price](https://aws.amazon.com/cloudwatch/pricing/).

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "orders"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"

  sink = { allowed_sources = ["444455556666"] }
}

module "orders" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.orders }

  application = "orders"
  environment = "prod"
  name        = "monitoring"

  links = { monitoring = { sink_arn = module.monitoring.sink_arn } }
}
```

### Complete Production Example

Four accounts in one Region. All IDs are placeholders.

| Module | Account | Does |
| --- | --- | --- |
| `monitoring` | Platform, `111122223333` | Allows one OU and one more account to share everything |
| `security_monitoring` | Security, `222233334444` | Allows the whole organization to share logs |
| `orders` | `444455556666`, in the OU | Shares a part with the platform, and its audit logs with security |
| `payments` | `777788889999`, outside the OU | Shares all metrics and logs with the platform |
| `dashboard`, `alarms` | Platform | Use metrics of the other accounts, with `account_id` |

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "orders"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "payments"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::777788889999:role/terraform"
  }
}

provider "aws" {
  alias  = "security"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::222233334444:role/terraform"
  }
}

module "monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"
  tags        = { Team = "platform" }

  sink = {
    allowed_sources = [
      "o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/",
      "777788889999",
    ]
    share = ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"]
  }
}

module "security_monitoring" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.security }

  application = "security"
  environment = "prod"
  name        = "monitoring"

  sink = {
    allowed_sources = ["o-a1b2c3d4e5"]
    share           = ["logs"]
  }
}

module "orders" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.orders }

  application = "orders"
  environment = "prod"
  name        = "monitoring"
  tags        = { Team = "orders" }

  links = {
    platform = {
      sink_arn         = module.monitoring.sink_arn
      share            = ["metrics", "logs", "traces", "application_signals"]
      account_label    = "$AccountName"
      log_group_filter = "LogGroupName LIKE '/orders/%' OR LogGroupName LIKE '/aws/lambda/orders-%'"
      metric_filter    = "Namespace NOT IN ('AWS/Usage', 'AWS/Billing')"
    }

    security = {
      sink_arn         = module.security_monitoring.sink_arn
      share            = ["logs"]
      log_group_filter = "LogGroupName LIKE '/orders/audit%'"
    }
  }
}

module "payments" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.payments }

  application = "payments"
  environment = "prod"
  name        = "monitoring"

  links = {
    platform = {
      sink_arn      = module.monitoring.sink_arn
      account_label = "payments"
    }
  }
}

module "dashboard" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/dashboard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "accounts"

  dashboards = {
    queues = {
      widgets = [
        {
          title = "Messages waiting in every account"
          metrics = [
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "orders-prod-api" }, account_id = "444455556666", label = "Orders", stat = "Maximum" },
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "payments-prod-api" }, account_id = "777788889999", label = "Payments", stat = "Maximum" },
          ]
        },
      ]
    }
  }
}

module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "platform"
  environment   = "prod"
  name          = "accounts"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:platform-prod-alerts"

  alarms = {
    orders_function_errors = {
      description         = "The function of the orders account fails. Look at its logs in the monitoring account."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"

      metric_queries = {
        errors = {
          account_id  = "444455556666"
          namespace   = "AWS/Lambda"
          metric_name = "Errors"
          dimensions  = { FunctionName = "orders-prod-api" }
          stat        = "Sum"
          period      = 300
          return_data = true
        }
      }
    }
  }
}

output "sink_arn" {
  description = "Sink for more accounts of the organization."
  value       = module.monitoring.sink_arn
}

output "link_arns" {
  description = "Links of the orders account."
  value       = module.orders.link_arns
}
```

- The SNS topic must exist already. `integration/sns` creates it.
- Here one Terraform run reaches all accounts. With one state for each account, pass the `sink_arn` as a variable.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `sink` | Only in the monitoring account: `{ allowed_sources, share = ["metrics", "logs"] }`. | `object({...})` | `null` | No |
| `links` | Only in an account that shares: label to `{ sink_arn, share = ["metrics", "logs"], account_label = "$AccountName", log_group_filter = null, metric_filter = null }`. At most 5. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `sink_arn` | ARN of the sink, or null. Used by `links` in the other accounts. | No |
| `link_arns` | Label to the ARN of the link. | No |

`sink_arn` is ready only after the policy is on the sink.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` in the monitoring account | **Replaces the sink.** AWS refuses it while a link exists |
| `sink.allowed_sources` | In place, for new links and changes. Remove the link too, to stop an account that is already linked |
| `sink_arn`, `account_label` or a label of `links` | Replaces the link. The data is missing for a moment |
| Everything else | In place |

To remove everything, delete the links first, then the sink.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| A link is refused | The account is not in `allowed_sources`, or the link shares something that the sink does not allow | Change the sink first, then apply the link |
| Access denied for `logs:Link`, `cloudwatch:Link` and similar | The role that runs Terraform in the sharing account needs one such action for each kind of data | Allow `cloudwatch:Link`, `logs:Link`, `xray:Link`, `application-signals:Link`, `applicationinsights:Link` or `internetmonitor:Link` |
| A second sink is refused | AWS allows one for each account and Region | Import the old one, or delete it |
| The sink cannot be deleted | An account is still linked | Remove the links in those accounts |
| Somebody sees nothing in the monitoring account | Their role may not read OAM | Allow `oam:Get*` and `oam:List*`, and the normal CloudWatch read rights |

### Sandbox test

`tests/sandbox` creates a sink in one account and a link with both filters in a second one. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `sandbox_source_role_arn` to a role in the second account that you may assume, with
  `-var sandbox_source_role_arn=<ARN>`.
- **The first account must not have a sink in this Region**, because AWS allows only one.
- It costs nothing and leaves nothing behind. It does not test an organization or an OU.

## AWS References

- Cross-account observability:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Unified-Cross-Account.html
- Set it up, and the filters:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Unified-Cross-Account-Setup.html
- Sink policy: https://docs.aws.amazon.com/OAM/latest/APIReference/API_PutSinkPolicy.html
- Link: https://docs.aws.amazon.com/OAM/latest/APIReference/API_CreateLink.html
