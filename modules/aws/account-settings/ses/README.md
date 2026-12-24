# AWS SES Account Settings Module

Amazon SES settings that exist once for each AWS account and Region. **Call it once for each account and Region.**

With only the required inputs, addresses that bounce or complain get no more mail, and the paid Virtual Deliverability Manager is off.

**The first apply overwrites what the account has now.** Identities and configuration sets are in
[`integration/ses/sending`](../../integration/ses/sending).

### Architecture & Managed Resources

```mermaid
flowchart LR
  reasons[suppressed_reasons] --> list["aws_sesv2_account_suppression_attributes.this[0]"]
  vdm[virtual_deliverability_manager] --> manager["aws_sesv2_account_vdm_attributes.this[0]"]
  metrics[Bounce and complaint rate of the account] --> alarms[observability/cloudwatch/alarm] --> sns[Your SNS topic]
  list -.->|default for| sets[Configuration sets of integration/ses/sending]
  manager -.->|default for| sets
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_sesv2_account_suppression_attributes.this[0]` | Unless the input is `null` | `suppressed_reasons` |
| `aws_sesv2_account_vdm_attributes.this[0]` | Unless the input is `null` | `virtual_deliverability_manager` |
| Alarms from `observability/cloudwatch/alarm` | With `alarms.create` | `alarms` |

`application`, `environment`, `name` and `tags` are only for the alarms: the settings take no names and no tags.

#### The two settings

| Input | Default | Meaning |
| --- | --- | --- |
| `suppressed_reasons` | `["BOUNCE", "COMPLAINT"]`, as AWS does for accounts since November 2019 | SES puts such an address on the list of the account and sends no more mail to it. A configuration set can choose for itself |
| `virtual_deliverability_manager` | Off | A dashboard and advice about your delivery. `engagement_metrics` counts opens and clicks, which changes your mails. `optimized_shared_delivery` chooses the best shared IP address |

- `[]` turns the suppression list off. Do this only if you clean your addresses yourself.
- `null` means: this module does not manage the setting.

#### Plans

SES has a pricing plan for each account and Region. **Terraform cannot choose it:** neither the provider nor CloudFormation has it.

- **A new account starts on the paid plan Essentials.** AWS does this since July 21, 2026 for new accounts, and for each account and Region
  that used no SES since June 1, 2025. Other accounts stay on à la carte, which means no plan and a price for what you use. Sources:
  [pricing plans](https://docs.aws.amazon.com/ses/latest/dg/pricing-plans.html) and the notes on the
  [price page](https://aws.amazon.com/ses/pricing/).
- To have no plan, run this once for each account and Region, or use **Pricing plan** in the SES console:

  ```bash
  aws sesv2 get-account --query PricingAttributes
  aws sesv2 put-account-pricing-attributes --plan NONE
  ```

- `--plan` takes `NONE`, `ESSENTIALS`, `PRO` and `ENTERPRISE`. A higher plan starts at once. The first change from the Essentials plan that AWS
  chose for you is also at once. Every other step down starts with the next month of billing.
- A plan turns nothing on. Terraform does not see it and does not change it.

| What | Input | No plan (à la carte) | Essentials | Pro | Enterprise |
| --- | --- | --- | --- | --- | --- |
| Suppression list | `suppressed_reasons` | Yes | Yes | Yes | Yes |
| Virtual Deliverability Manager | `virtual_deliverability_manager` | Extra price for each mail | Yes | Yes | Yes |
| Alarms | `alarms` | Price of CloudWatch | The same | The same | The same |

No input fails on a lower plan. To go back, set `enabled = false` or remove the input: the dashboard then gets no new data.

#### Destroy and removing a setting

| Setting | On destroy, or with `null` after a value |
| --- | --- |
| `suppressed_reasons` | **Stays in AWS as it is.** The addresses on the list stay too |
| `virtual_deliverability_manager` | **Turned off**, also if it was on before this module |

To give the second one to another tool, set `null` and run `terraform state rm` for it before the next apply.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Does not apply: each account has its own settings |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS: every Region has its own settings |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_sesv2_account_suppression_attributes` | `suppressed_reasons` | `suppressed_reasons` |
| `aws_sesv2_account_vdm_attributes` | `vdm_enabled` | `virtual_deliverability_manager.enabled` |
| | `dashboard_attributes`, `guardian_attributes` | `engagement_metrics`, `optimized_shared_delivery` in `virtual_deliverability_manager` |
| Both | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Alarms for one configuration set | They are in `integration/ses/sending` |
| `aws_ses_active_receipt_rule_set` | SES API v1. See the [comparison](../../integration/ses/sending#ses-api-v1-or-v2) |

#### What this module cannot set

The Terraform provider has no argument for these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Pricing plan | See [Plans](#plans) | Check it in each new account |
| Leave the sandbox | See [`integration/ses/sending`](../../integration/ses/sending#leave-the-sandbox) | Needed before real mail |
| Pause all sending | `aws sesv2 put-account-sending-attributes --no-sending-enabled` | Only in an emergency |
| Warm-up of own IP addresses | `aws sesv2 put-account-dedicated-ip-warmup-attributes` | Leave it on |
| `ActionMode` of Virtual Deliverability Manager | `aws sesv2 put-account-vdm-attributes` | |

#### What Terraform does not show

- The pricing plan, the sandbox and the sending limits: `aws sesv2 get-account`.
- The addresses on the suppression list: `aws sesv2 list-suppressed-destinations`.

### Security & Compliance Guardrails

- **Suppression is on by default.** It protects the account from being paused by AWS.
- **The paid feature is sent to AWS as off**, not left to a default of AWS.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings. See [Destroy](#destroy-and-removing-a-setting) |
| Backup and recovery | Nothing to back up: the code is the copy |
| KMS encryption | The settings hold no data of yours, and AWS has no choice of a key |
| Encryption in transit | The API has only HTTPS |
| Logs | No log group. CloudTrail records each change |
| Alarms and alerts | `alarms` for the bounce and complaint rate of the account, off by default. SES sends no event when AWS pauses an account |
| IAM | Creates no role |
| Public access | None |
| High availability | Regional settings, managed by AWS |
| Secrets | None |
| Cost | The suppression list is free. Virtual Deliverability Manager is off by default |

#### Alarms

Off by default. The metrics are free, and exist after the first mail in the Region.

| Key | Fires when | Default |
| --- | --- | --- |
| `bounce_rate` | This share or more of all mails bounced | `0.02` (2 %) |
| `complaint_rate` | This share or more were reported as spam | `0.001` (0.1 %) |

These are the highest rates that [AWS recommends](https://docs.aws.amazon.com/ses/latest/dg/reputationdashboard-cloudwatch-alarm.html).
Above them AWS may stop all sending of the account.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and SES was on none of the AWS lists for maintenance, sunset or shutdown.

## Usage Examples

### Minimal Working Example

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "ses_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ses?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "email"
}
```

### Complete Production Example

Every input, with a topic for the alarms, and a second call for Ireland. The account ID is a placeholder. Virtual Deliverability Manager
is paid, see [Plans](#plans).

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "email-alerts"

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

  application = "platform"
  environment = "prod"
  name        = "email-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    CloudWatchAlarms = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ses_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ses?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "email"
  tags               = { Team = "platform" }
  suppressed_reasons = ["BOUNCE", "COMPLAINT"]

  virtual_deliverability_manager = {
    enabled                   = true
    engagement_metrics        = false
    optimized_shared_delivery = true
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = []
    thresholds    = { bounce_rate = 0.015, complaint_rate = 0.0005 }
  }
}

module "ses_account_settings_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ses?ref=<version>"
  providers = { aws = aws.ireland }

  application = "platform"
  environment = "prod"
  name        = "email"
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the alarm names. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the alarm names. All three together have at most 90 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags of the alarms, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `suppressed_reasons` | `BOUNCE`, `COMPLAINT` or both. `[]` turns the list off, `null` leaves it alone | `set(string)` | `["BOUNCE", "COMPLAINT"]` | No |
| `virtual_deliverability_manager` | `{ enabled = false, engagement_metrics = false, optimized_shared_delivery = false }`. **Paid.** `null` leaves it alone | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

These settings have no ARN, and their ID is the account ID, so there is no `id` and no `arn`.

| Name | Description | Sensitive |
| --- | --- | --- |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| First apply | **Overwrites both settings of the account** |
| Any input | In place |
| Removing the module | See [Destroy](#destroy-and-removing-a-setting) |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| A setting changes back and forth | Two stacks call this module for one account and Region | Keep one call |
| An alarm stays in "Insufficient data" | No mail was sent in this Region yet | Nothing |
| `deliverability_manager` of `integration/ses/sending` has no effect | The feature is off here | `virtual_deliverability_manager = { enabled = true }` |

#### Quotas

One set of settings for each account and Region. SES takes one call a second for each of them. See
[the quotas](https://docs.aws.amazon.com/ses/latest/dg/quotas.html).

#### Sandbox test

`tests/sandbox` changes the account and Region that you are logged in to. How to run it: [module standard, file
07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account that sends no mail.** It turns the suppression list off for a short time and on again.
- At the end the suppression list is on for both reasons, and Virtual Deliverability Manager is off. Put back by hand what the account
  had before.

## AWS References

- Suppression list: https://docs.aws.amazon.com/ses/latest/dg/sending-email-suppression-list.html
- Virtual Deliverability Manager: https://docs.aws.amazon.com/ses/latest/dg/vdm.html
- Pricing plans: https://docs.aws.amazon.com/ses/latest/dg/pricing-plans.html
- Pricing plan in the API: https://docs.aws.amazon.com/ses/latest/APIReference-V2/API_PutAccountPricingAttributes.html
- Bounce and complaint rate: https://docs.aws.amazon.com/ses/latest/dg/reputation-dashboard-dg.html
