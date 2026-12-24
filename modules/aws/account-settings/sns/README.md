# AWS SNS Account Settings Module

Settings for text messages (SMS) that exist once per AWS account and Region. **Call it once per account and Region.**

With only the required inputs, SNS spends at most 1 US dollar a month on SMS, uses the cheap message type, and writes no logs.

**The first apply overwrites what the account has now. Destroy sets everything back to the defaults of AWS**, not to the old values.
A sender ID, report bucket or log role that somebody set by hand stops the apply, see
[Settings that were there before](#settings-that-were-there-before).

Topics have no account-wide settings. They are in [`integration/sns`](../../integration/sns).

### Architecture & Managed Resources

```mermaid
flowchart LR
  limit["monthly_spend_limit, default_sms_type, default_sender_id"] --> sms[aws_sns_sms_preferences.this]
  bucket[storage/s3/standard] -->|usage_report_bucket_name| sms
  role["module.delivery_log_role[0]"] --> sms
  kms[security/kms] -->|kms_key_arn| logs[Two log groups]
  sms -->|delivery_logs| logs
  app[App, or topic with an SMS subscription] --> sms
  sms -->|alarms| alarm[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_sns_sms_preferences.this` | Always | All inputs |
| `terraform_data.optional_settings` | Always | Nothing in AWS. It replaces the settings when an optional one is turned on or off |
| `module.delivery_log_role[0]` | With `delivery_logs.create` and no own role | `delivery_logs` |
| `terraform_data.location` | Always. It remembers the Region and account for the names of roles and log groups, so that `depends_on` on the module never makes them again. The plan stops when the provider changes to another Region or account. Nothing in AWS | - |
| `module.delivery_log_groups["success"]`, `["failure"]` | With `delivery_logs.create` | `delivery_logs`, `encryption`, `kms_key_arn` |
| `module.alarms` | With `alarms.create` | `alarms` |

The settings themselves take no name and no tags. `application`, `environment` and `name` are for the role, the log groups and the alarms.
The settings wait for the log groups and the role (`depends_on`).

#### SNS or AWS End User Messaging?

SNS can still send SMS, and AWS has announced no end for it. But since some time SNS only passes the messages on: **AWS End User
Messaging delivers them and bills them.** For everything around SMS you use that service, and not SNS:

| Need | Where |
| --- | --- |
| A code or an alarm to a phone, or SMS to a topic | SNS, with this module |
| Phone numbers, sender IDs and their registration | End User Messaging. SNS then uses them too |
| Which countries may get SMS | A protect configuration in End User Messaging, as the default of the account. **Recommended:** it stops fraud with expensive countries |
| Pools of numbers, own rights for each number, tests with a simulator, MMS, RCS, voice | Send with End User Messaging directly, not with SNS |

AWS does not say that one must move. For a **new** app that sends many SMS to customers, look at End User Messaging first: it has all
functions, SNS only the simple ones. No module of this repository covers it yet.

#### Before the first SMS

1. A new account is in the **SMS sandbox**: it can send only to 10 numbers that you confirmed. Leave it in the console of SNS, for each Region.
2. The quota of a new account is **1 US dollar a month**. Ask AWS Support for more ("SNS Text Messaging"), wait for the answer, and only
   then raise `monthly_spend_limit`.
3. Many countries want a registered number or sender ID first, such as the USA. Do it in End User Messaging.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Login codes and alarms | `default_sms_type = "Transactional"` |
| A name in place of a number | `default_sender_id`. Not in the USA, Canada and China |
| To find out why an SMS did not arrive | `delivery_logs = { create = true }` |
| A list of all SMS and their prices | `usage_report_bucket_name` |
| A message before the money is used up | `alarms = { create = true, sns_topic_arn = ... }` |

- **AWS stops a few minutes after the limit.** The SMS in between are paid too.
- An app can choose another type or sender for one message. The limit is always for all.
- `monthly_spend_limit` starts at 1. The provider does not send 0 for a new setting. To forbid SMS, deny `sns:Publish` in IAM or in an
  SCP, with `NotResource = "arn:aws:sns:*:*:*"`, because an SMS to a number has no topic ARN (not confirmed, try it first).

#### Turning a setting on or off

The provider cannot send "empty" in a change. So when you add or remove `default_sender_id`, `usage_report_bucket_name` or
`delivery_logs.create`, the module resets **all** SMS settings for a moment and sets them again. The plan shows this as a replacement.
**In that moment the limit is the quota of the account.** Another value of a setting that stays on is changed in place.

#### Settings that were there before

Without `default_sender_id`, `usage_report_bucket_name` or `delivery_logs`, a value that somebody set by hand stays in AWS, and each
plan would show it for ever. The apply stops with a message in place of that. Clear these values once, then apply again:

```bash
aws sns set-sms-attributes --attributes '{"DefaultSenderID":"","UsageReportS3Bucket":"","DeliveryStatusIAMRole":"","DeliveryStatusSuccessSamplingRate":""}'
```

This is what the provider sends at a destroy. If the message comes right after you turned a setting off, AWS was only slow: apply again.

#### Usage reports

SNS writes a file each day to `SMSUsageReports/<region>/` in the bucket, **with all phone numbers**. The policy of the bucket must allow
it, as in the [complete example](#complete-production-example). AWS recommends a bucket of the same account. The example uses the key of
S3 for the bucket: what SNS needs on a KMS key of yours is not in the AWS docs.

#### Delivery logs

- SNS has fixed names: `sns/<region>/<account>/DirectPublishToPhoneNumber`, and the same with `/Failure`. The module creates both first,
  so that they have your key and an end date.
- **The logs have phone numbers and prices.** That is a reason for the short time of 3 days.
- The key must allow `logs.<region>.amazonaws.com`, as in the [complete example](#complete-production-example).
- The role may write to all log groups `sns/<region>/<account>/*`: for an SMS that goes through a topic, AWS does not name the group (not
  confirmed). If SNS makes one itself, it has no end date. Set 3 days by hand.
- An entry can take up to 72 hours.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: each account has its own settings and its own limit |
| Create it in another Region | One call for each Region that sends SMS: `providers = { aws = aws.<alias> }`. Not every Region can |
| Copy it to other Regions | Not supported by AWS: every Region has its own settings |

#### Argument coverage

Every argument of `aws_sns_sms_preferences` in `hashicorp/aws` v6.75.0, and the input that sets it.

| Argument | Input |
| --- | --- |
| `monthly_spend_limit`, `default_sms_type`, `default_sender_id` | Same name |
| `usage_report_s3_bucket` | `usage_report_bucket_name` |
| `delivery_status_iam_role_arn` | The created role, or `delivery_logs.role.arn` |
| `delivery_status_success_sampling_rate` | `delivery_logs.success_sample_rate` |
| `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Phone numbers, opt-out lists and configuration sets (`aws_pinpointsmsvoicev2_*`) | They belong to End User Messaging, another service |
| Settings of topics | [`integration/sns`](../../integration/sns) |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Leave the SMS sandbox | Console of SNS, "Text messaging (SMS)" | Needed before real users get SMS |
| A higher quota | A case at AWS Support | |
| Numbers that opted out | `aws sns list-phone-numbers-opted-out` and `aws sns opt-in-phone-number` | |
| Countries that may get SMS | A protect configuration in the console of End User Messaging, as the default of the account | Allow only the countries that you need |

### Security & Compliance Guardrails

- **The limit is always sent**, so that nobody can send SMS for more than you planned. Fraud with SMS costs a lot of money fast.
- **The key is checked before the logs are created:** enabled, yours, symmetric, and in the same account and Region.
- An SMS is not encrypted on its way to the phone. Send no secrets, and codes only with a short life.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings |
| Backup and recovery | Nothing to back up: the code is the copy |
| KMS encryption | The logs, with your key or `aws_key`. The settings themselves have no key |
| Encryption in transit | All calls to AWS use HTTPS. The phone network is up to the carrier |
| Logs | `delivery_logs`, off by default, 3 days |
| Alarms and alerts | `alarms`, off by default |
| IAM | A role for the logs, only when needed. It takes more policies and a boundary, or your own role |
| Public access | Not possible |
| High availability | Regional settings, managed by AWS |
| Secrets | None |
| Cost | The settings are free. Each SMS costs money, up to `monthly_spend_limit`. See [prices](https://aws.amazon.com/sns/sms-pricing/) |

#### Alarms

Off by default. The names are `<application>-<environment>-<name>-sns-sms-<key>`.

| Key | Default | Fires when |
| --- | --- | --- |
| `spend` | 80 percent of `monthly_spend_limit` | SMS of this month cost that many US dollars or more |
| `success_rate` | None, set a threshold from 0 to 1, such as `0.9` | A smaller share of the SMS arrives |

Both use the metric without a dimension. The AWS pages differ about that for `SMSSuccessRate` (not confirmed).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "sms_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms"
}
```

### Complete Production Example

Every input, with the key, the topic for the alarms and the bucket for the reports, and a second call for another account and Region.

**Before you apply it:** the quota must be at least 50 US dollars, and the two IAM policies `platform-*` and the role `sns-sms-logs` of the
other account must exist. All IDs are placeholders. `role` cannot be combined with more policies or a boundary, nor `kms_key_arn` with
`aws_key`.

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
  region = local.region
}

provider "aws" {
  alias  = "workload"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms"

  service_principals = {
    sns = {
      service         = "sns.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    delivery-logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "usage_reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms-reports"
  encryption  = "aws_key"

  policy_statements = {
    SnsWritesReports = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/SMSUsageReports/*"]
      principals        = [{ type = "Service", identifiers = ["sns.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    SnsReadsBucket = {
      actions           = ["s3:GetBucketLocation", "s3:ListBucket"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["sns.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "sms_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms"
  tags        = { Team = "platform" }

  monthly_spend_limit      = 50
  default_sms_type         = "Transactional"
  default_sender_id        = "MyShop"
  usage_report_bucket_name = module.usage_reports.ready.name

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  delivery_logs = {
    create                   = true
    success_sample_rate      = 10
    retention_in_days        = 3
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/platform-logs-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = []
    thresholds    = { spend = 40, success_rate = 0.9 }
  }
}

module "sms_settings_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/sns?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "sms"
  encryption  = "aws_key"

  delivery_logs = {
    create = true
    role   = { arn = "arn:aws:iam::444455556666:role/sns-sms-logs" }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name of the role and the alarms. Letters, digits, `-` and `_` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 200 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags of the role, log groups and alarms, at most 46. The governance tags always win | `map(string)` | `{}` | No |
| `monthly_spend_limit` | Most US dollars a month, a whole number from 1 | `number` | `1` | No |
| `default_sms_type` | `Promotional` (cheap) or `Transactional` (reliable) | `string` | `"Promotional"` | No |
| `default_sender_id` | Name of the sender, 1 to 11 letters and digits, at least one letter | `string` | `null` | No |
| `usage_report_bucket_name` | Name of the bucket for the daily report. `null`: no report | `string` | `null` | No |
| `delivery_logs` | `{ create = false, success_sample_rate = 0, retention_in_days = 3, role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`. A rate of 0 logs only failures | `object({...})` | `{}` | No |
| `encryption` | Key of the logs: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed for the logs with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. Empty when alarms are off | No |

There is no `id` and no `arn`: AWS gives these settings none.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| First apply | **Overwrites the current settings of the account and Region** |
| Another value | Changed in place |
| `default_sender_id`, `usage_report_bucket_name` or `delivery_logs.create` turned on or off | **All settings are reset for a moment**, see [Turning a setting on or off](#turning-a-setting-on-or-off) |
| `monthly_spend_limit` or `default_sms_type` removed | Changed in place to the default of this module |
| `delivery_logs` off | The two log groups are deleted with their entries |
| Destroy | The provider sends empty values, and AWS uses its own defaults. **The limit is then the quota of the account** |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `InvalidParameter` for the limit | `monthly_spend_limit` is above the quota | Ask AWS Support first |
| `InvalidParameter` for the bucket | The policy of the bucket does not allow SNS | [Usage reports](#usage-reports) |
| No SMS arrives, and no error | The limit is used up, the account is in the sandbox, or the country wants a registration | `delivery_logs` and [Before the first SMS](#before-the-first-sms) |
| `AWS still has ...` in the apply | Somebody set a value by hand | [Settings that were there before](#settings-that-were-there-before) |
| Settings change back and forth | Two stacks call this module for one account and Region | Keep one call |

#### Quotas

1 US dollar a month in a new account, and 20 SMS a second of each type. Both can be raised. See
[the limits](https://docs.aws.amazon.com/general/latest/gr/sns.html).

#### Sandbox test

`tests/sandbox` changes the SMS settings of the account and Region `us-east-1` that you are logged in to. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account that sends no SMS.** At the end the settings are the defaults of AWS. Put back by hand what was there before.
- It sends no SMS, and does not test the report.

## AWS References

- Settings: https://docs.aws.amazon.com/sns/latest/dg/sms_preferences.html
- API: https://docs.aws.amazon.com/sns/latest/api/API_SetSMSAttributes.html
- SNS and End User Messaging: https://docs.aws.amazon.com/sns/latest/dg/sns-mobile-phone-number-as-subscriber.html
- End User Messaging: https://docs.aws.amazon.com/sms-voice/latest/userguide/what-is-service.html
- Limit and quota: https://docs.aws.amazon.com/sns/latest/dg/channels-sms-awssupport-spend-threshold.html
- Sandbox: https://docs.aws.amazon.com/sns/latest/dg/sns-sms-sandbox.html
- Reports: https://docs.aws.amazon.com/sns/latest/dg/sms_stats_usage.html
- Logs: https://docs.aws.amazon.com/sns/latest/dg/sms_stats_cloudwatch.html
