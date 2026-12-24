# AWS Security Hub Module

Turns on AWS Security Hub, which shows the findings of GuardDuty, Inspector and Macie in one place and can change them as
they arrive. With only the required inputs it turns Security Hub on in this account and Region, on the free plan.

Security Hub does not look for problems by itself on the free plan. Turn on the services that do, such as
`security/inspector`, or the list stays empty.

Security Hub CSPM, the service that checks settings against standards such as CIS, is
[excluded on purpose](#not-covered).

### Architecture & Managed Resources

```mermaid
flowchart LR
  enabledin[enabled, plan] --> hub["aws_cloudcontrolapi_resource.hub (AWS::SecurityHub::HubV2)"]
  scan[network_scanning] --> feature[aws_securityhub_feature_v2.network_scanning]
  aggin[aggregation] --> agg[aws_securityhub_aggregator_v2.this]
  rulesin[automation_rules] --> rule["aws_securityhub_automation_rule_v2.this[label]"]
  hub --> feature
  hub --> agg
  agg --> rule
  inspector[security/inspector] -->|findings| hub
  alertsin[alerts] --> alert["aws_cloudwatch_event_rule.alert[label]"]
  hub -->|findings| alert
  alert -->|"aws_cloudwatch_event_target.alert[label]"| topic[Your SNS topic]
  hub -->|every finding| export["module.log_export[0]"] --> logs["module.log_group[0]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudcontrolapi_resource.hub[0]`, which is an `AWS::SecurityHub::HubV2` | By default | `enabled`, `plan` |
| `aws_securityhub_feature_v2.network_scanning[0]` | When asked | `network_scanning` |
| `aws_securityhub_aggregator_v2.this[0]` | When asked | `aggregation` |
| `aws_securityhub_automation_rule_v2.this["<label>"]` | One per entry | `automation_rules` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and `aws_cloudwatch_event_target.alert["<label>"]` | One per entry | `alerts` |
| `module.log_group[0]` (`observability/cloudwatch/log-group`) and `module.log_export[0]` (`observability/cloudwatch/export`) | When asked | `finding_logs` |

A rule is named `<application>-<environment>-<name>-<label>`, an alert `<application>-<environment>-<name>-security-hub-<label>`.

Security Hub itself is not created with `aws_securityhub_account_v2`, because that resource cannot choose a plan, and
AWS then takes the paid one. The Cloud Control resource of the same provider can.

#### Plans

`plan` is `free` unless you change it. What AWS includes:

| Feature | Input | `free` | `essentials` |
| --- | --- | --- | --- |
| Console, findings of all accounts and Regions | `aggregation` | Yes | Yes |
| Rules, EventBridge | `automation_rules` | Yes | Yes |
| Network scanning | `network_scanning` | Fails at plan | Yes |
| Exposure findings, attack paths, list of resources, unused access | None: they come with the plan | No | Yes |
| Security Hub CSPM and Inspector | None here | Billed by each service | In the price of the plan |

- `essentials` is billed for each resource, after a free trial of 30 days. See the
  [prices](https://aws.amazon.com/security-hub/pricing/). **It uses Security Hub CSPM and Inspector**, and AWS can turn
  them on.
- **Going up:** set `plan = "essentials"`, then add `network_scanning`. It changes in place.
- **Going back:** remove both in the same change. AWS turns off network scanning. Everything that is free keeps working.
- **With an organization policy** the policy sets the plan. Use `enabled = false`, and set `plan` here to the same plan,
  so that the check above fits.
- AWS also sells threat analytics (through GuardDuty) and the Extended plan (partner products). This module sets
  neither.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Security Hub in this account | Nothing more: that is the default |
| Security Hub in every account of the organization | A `SECURITYHUB_POLICY` in the `organization` module, see [below](#turn-it-on-in-every-account) |
| Findings of all Regions in one place | `aggregation = { mode = "ALL_REGIONS" }` |
| To hide findings (suppress them) | `automation_rules` with `update = { status_id = 3 }` |
| To change the severity or status of findings as they arrive | `automation_rules` |
| Exposure findings, attack paths or network scanning | `plan = "essentials"`, which is paid |
| Findings by email or in a chat | `alerts`, see [below](#get-a-message) |
| Every finding kept and searchable | `finding_logs = { create = true }`. AWS charges for each GB |

Rules need `aggregation`, also when you use only one Region, because AWS accepts them only in the aggregation Region.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | A `SECURITYHUB_POLICY` for the whole organization, or one call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | One security account sees the findings of all accounts. Name it outside this module, see [below](#what-this-module-cannot-set) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `aggregation` brings the findings of other Regions here. Security Hub must be on in those Regions too |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `AWS::SecurityHub::HubV2` | `SecurityHubPlan` | `plan` |
| | `Tags` | `tags` plus the governance tags, as for the resources below |
| | `NetworkScanning` | Not used: `aws_securityhub_feature_v2` does it |
| `aws_securityhub_feature_v2` | `feature_name`, `feature_status` | `network_scanning` |
| `aws_securityhub_aggregator_v2` | `region_linking_mode`, `linked_regions` | `aggregation.mode`, `.regions` |
| `aws_securityhub_automation_rule_v2` | `rule_name` | Built from the name and the label |
| | `description`, `rule_order`, `rule_status` | `automation_rules[*].description`, `.order`, `.enabled` |
| | `criteria` | `automation_rules[*].criteria_json` |
| | `action` | `automation_rules[*].update` |
| `aws_cloudwatch_event_rule` | `name`, `description`, `tags` | Built from the name, the label and `tags` |
| | `event_pattern` | `alerts[*].severities`, `.account_ids`, `.products` |
| | `state` | `alerts[*].enabled` |
| | `event_bus_name` | Not an input: AWS sends these events only to `default` |
| | `name_prefix`, `schedule_expression`, `role_arn`, `force_destroy` | Not an input: not needed for a message |
| `aws_cloudwatch_event_target` | `arn` | `alerts[*].sns_topic_arn` |
| | `input_transformer` | Not an input: a short message with severity, title, account and Region |
| | All others | Not an input: not used by an SNS topic |
| All | `region`, `timeouts` | Not an input: the provider's Region and the defaults |

#### Not covered

| Resource | Why |
| --- | --- |
| Security Hub CSPM: `aws_securityhub_account`, standards, controls, insights, custom actions, products, members, organization and central configuration | Excluded from this repository, see [excluded active services](../../README.md#security-identity--compliance). For checks of settings use AWS Config rules |
| `aws_securityhub_organization_admin_account` | It names the administrator of CSPM, and **AWS then turns CSPM on in that account** |
| `aws_securityhub_account_v2` | Cannot choose the plan, and AWS then takes the paid one ([source](https://docs.aws.amazon.com/securityhub/1.0/APIReference/API_EnableSecurityHubV2.html)) |
| `aws_securityhub_connector_v2`, for Jira Cloud, ServiceNow and Microsoft Azure, and rules that open tickets | Not needed today |

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| The security account that sees all others, without CSPM | In the management account: Security Hub console, General, or `aws securityhub enable-organization-admin-account --admin-account-id <ID> --feature SecurityHubV2` | The same account as for Inspector and Detective. It cannot be the management account |
| Extended plan with partner products | Console | |
| Rules that set the criticality of a resource | Console or `aws securityhub create-automation-rule-v2` | |

#### What Terraform does not show

- Accounts and settings that an organization policy controls are not in the plan.
- **A plan that somebody changed by hand.** Cloud Control does not compare it. Look at "Usage" in the console.

### Security & Compliance Guardrails

- **The free plan is always named**, so AWS never picks the paid one by itself.
- **A rule can hide findings from everybody.** Write the reason in `description` and `update.comment`.
- Provider `default_tags` do not reach Security Hub itself, because Cloud Control has no tags argument. Use `tags`.
- Nothing here is secret.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | AWS encrypts findings with its own key. The log group of `finding_logs` uses your key by default. |
| Deletion protection | Security Hub has no such switch. See [Lifecycle](#lifecycle-and-recreation). |
| Backup | Not supported. Applying again creates the settings; old findings do not come back. |
| High availability | Security Hub is Regional and managed by AWS. |
| Logging | `finding_logs`, off by default, for 3 days. CloudTrail records the calls. |
| Alarms | Security Hub publishes no CloudWatch metric. Use `alerts`, off by default. See [Get a message](#get-a-message). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | The free plan by default. `finding_logs` keep 3 days. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and Security Hub was on none of the AWS maintenance, sunset
or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "hub"
}
```

### Complete Production Example

On the free plan: findings of two Regions in one place, a rule that hides noise, and messages to an SNS topic with its key.
All IDs are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "alerts"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/security-hub/security-prod-hub/findings"] },
      ]
    }
  }

  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:security-prod-findings" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "findings"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "hub"
  tags        = { Team = "security" }

  enabled     = true
  plan        = "free"
  aggregation = { mode = "SPECIFIED_REGIONS", regions = ["eu-west-1"] }

  automation_rules = {
    guardduty-low = {
      description = "Hides low GuardDuty findings."
      order       = 1
      enabled     = true
      update      = { status_id = 3, comment = "Low findings are accepted." }
      criteria_json = jsonencode({
        CompositeOperator = "AND"
        CompositeFilters = [{
          Operator = "AND"
          StringFilters = [
            { FieldName = "metadata.product.name", Filter = { Comparison = "EQUALS", Value = "GuardDuty" } },
            { FieldName = "severity", Filter = { Comparison = "EQUALS", Value = "Low" } },
          ]
        }]
      })
    }
  }

  alerts = {
    critical = {
      sns_topic_arn = module.alerts.arn
    }

    payments = {
      sns_topic_arn = module.alerts.arn
      severities    = ["High", "Critical"]
      account_ids   = ["444455556666"]
      products      = ["GuardDuty"]
      enabled       = true
    }
  }

  finding_logs = { create = true, retention_in_days = 30 }
  encryption   = "customer_key"
  kms_key_arn  = module.kms.arn
}

output "arn" {
  description = "ARN of Security Hub."
  value       = module.security_hub.arn
}

output "alert_rule_arns" {
  description = "ARN of the EventBridge rule of each alert."
  value       = module.security_hub.alert_rule_arns
}
```

- **Nobody gets the messages yet:** add `subscriptions` to the topic.
- `network_scanning` is not in it, because it needs the paid plan.

#### With the paid plan

**AWS bills this one for each resource**, after 30 days for free. The code is in `examples/essentials`:

```hcl
provider "aws" {
  region = "us-east-1"
}

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "hub"

  plan             = "essentials"
  network_scanning = true
}
```

#### Turn it on in every account

Add this to your `organization` module call. New accounts get it by themselves:

```hcl
trusted_services = ["securityhub.amazonaws.com"]

policies = {
  security-hub = {
    type = "SECURITYHUB_POLICY"
    root = true
    json = jsonencode({
      securityhub = {
        enable_in_regions  = { "@@assign" = ["us-east-1", "eu-west-1"] }
        disable_in_regions = { "@@assign" = [] }
        hub_configurations = {
          default = { pricing_plan = { "@@assign" = "securityhub" } }
        }
      }
    })
  }
}
```

**`hub_configurations` decides the price.** `securityhub` is the free plan. Without this block AWS uses
`securityhub_essentials`, which it bills for each resource. If your accounts use Essentials already, write
`securityhub_essentials`, because the policy above would turn it off.

#### Get a message

Each entry of `alerts` is an EventBridge rule that sends findings to an SNS topic. It is off until you add one.

| You want | Set in an entry of `alerts` |
| --- | --- |
| Critical findings | Only `sns_topic_arn` |
| Other severities | `severities`: `Unknown`, `Informational`, `Low`, `Medium`, `High`, `Critical`, `Fatal` or `Other` |
| Only some accounts | `account_ids` |
| Only some services, such as GuardDuty | `products` |
| A pause | `enabled = false` |
| No messages at all | Remove `alerts` |

- **You can get a message again.** Security Hub sends an event each time an open finding changes. To stop it, set the finding
  to another status than New, or hide it with `automation_rules`. Hidden findings send nothing.
- Add `alerts` only in the aggregation Region. It gets the findings of all Regions, so a second one would tell you twice.
- The alerts work with `enabled = false` too, when an organization policy turned Security Hub on.
- The topic must be in the same Region, and not FIFO. Its policy and its key must allow `events.amazonaws.com`. **In the key
  use only `aws:sns:topicArn` as the condition:** AWS does not support `aws:SourceAccount` and `aws:SourceArn` there, and no
  message would arrive. The example has both.
- To keep **every** finding, use `finding_logs`. To send them to S3 or Firehose instead, use `observability/cloudwatch/export` with
  `log_type = "SECURITY_FINDING_LOGS"` and a `resource_arn` that ends in `hubv2/*`.
- For a queue or a Lambda function, use `integration/eventbridge/rules` with `source = aws.securityhub` and
  `detail-type = Findings Imported V2` on the `default` bus.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `enabled` | Turns Security Hub on in this account and Region. | `bool` | `true` | No |
| `plan` | `free`, or `essentials`, which is paid. See [Plans](#plans). | `string` | `"free"` | No |
| `network_scanning` | Checks what the internet can reach. Needs `essentials`. `null` leaves it alone. | `bool` | `null` | No |
| `aggregation` | `{ mode, regions = [] }`. `mode` is `ALL_REGIONS`, or `SPECIFIED_REGIONS` or `ALL_REGIONS_EXCEPT_SPECIFIED` with `regions`. | `object({...})` | `null` | No |
| `automation_rules` | Label to `{ description, order, enabled = true, criteria_json, update }`. `order` is 1 to 1000, lowest first. `update` is `{ severity_id, status_id, comment }`, at least one. | `map(object({...}))` | `{}` | No |
| `finding_logs` | `{ create = false, retention_in_days = 3 }`. **Costs money** for each GB. | `object({...})` | `{}` | No |
| `encryption` | Key of the log group: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed exactly when `finding_logs.create` is true and `encryption` is `customer_key`. | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, severities = ["Critical"], account_ids = [], products = [], enabled = true }`. See [Get a message](#get-a-message). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `arn` | ARN of Security Hub, or null when `enabled` is false. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
| `log_group_name` | Log group with the findings, or null. | No |

There is no `id` output: Security Hub has only an ARN.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `enabled = false`, or destroying the module | Turns Security Hub off. Findings, and settings made by hand, are lost. |
| `plan` | In place. Going back to `free` turns off what only `essentials` has. |
| `application`, `environment`, `name` | Changes the names of the rules, and the tags |
| `network_scanning` back to `null` | No effect: AWS keeps the last value |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| An error that Security Hub is on already | Somebody turned it on by hand, or a policy did. The Cloud Control resource **cannot be imported** | Set `enabled = false`: `aggregation` and `automation_rules` still work. Or turn it off in the console and apply. That deletes its findings, and does not work if a policy turned it on |
| `ConflictException` about the plan | An organization policy sets another plan | Use `enabled = false`, or change the policy |
| Access denied for `cloudformation:` | Cloud Control needs more permissions | Allow the role that runs Terraform `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType` |
| An error for `network_scanning` | An organization policy controls it | Leave the input out |
| No message arrives | The topic or its key does not allow EventBridge, or nobody subscribed | See [Get a message](#get-a-message), and the metric `FailedInvocations` of the rule |

### Sandbox test

`tests/sandbox` turns on Security Hub, then adds aggregation, a rule and an alert. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account where Security Hub is off.** The test turns it off at the end.
- It costs almost nothing, because it uses the free plan. Its KMS key stays in "Pending deletion" for 7 days.
- It does not test the paid plan or an organization.

## AWS References

- Security Hub: https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub-v2-enable.html
- Security Hub policies:
  https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_security_hub_syntax.html
- Filters for `criteria_json`: https://docs.aws.amazon.com/securityhub/1.0/APIReference/API_OcsfFindingFilters.html
