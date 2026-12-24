# AWS CloudTrail Module

One trail that records who did what in the account, in all Regions. The files go to your bucket, encrypted with your key.

With only the required inputs it records every change and read of settings in every Region. AWS does not charge for the first copy of these events; you pay for storage and the key.

### Architecture & Managed Resources

```mermaid
flowchart LR
  calls[Calls to AWS] --> trail["aws_cloudtrail.this"]
  trail --> bucket[storage/s3/standard]
  key[security/kms] -->|kms_key_arn| trail
  trail -->|logs| group["module.logs"]
  role["module.role"] --> group
  calls --> rule["aws_cloudwatch_event_rule.alert[label]"] --> topic[integration/sns]
  bucket --> athena[analytics/athena]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudtrail.this` | Always | The inputs below |
| `module.logs` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Off | `logs.create` |
| `module.role` ([`security/iam/role`](../iam/role/README.md)) | With `logs` | Off with `role` |
| `aws_cloudtrail_organization_delegated_admin_account.this` | Off | `delegated_admin_account_id` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |
| `terraform_data.region` | On. Nothing in AWS: it keeps the name of the role | - |

One trail for each account is enough. **A second trail with the same management events is paid.**

#### What is recorded

| Events | Input | Default | Cost |
| --- | --- | --- | --- |
| Settings: a new role, a changed bucket | `management_events` | All | First copy free |
| Data: a file read, a row written | `data_events` | None | For each event. **A busy bucket can cost a lot: name only the `arns` you need** |
| Calls through VPC endpoints | `network_events` | None | For each event |
| Unusual numbers of calls or errors | `insights` | None | By the number of events |

To search the files use [`analytics/athena`](../../analytics/athena/README.md). **CloudTrail Lake (`aws_cloudtrail_event_data_store`) is not in this module:** AWS closed it for new customers on 2026-05-31.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`, or `organization = true` once for all accounts |
| Use it from another account | The bucket can be in another account, such as one for audits |
| Create it in another Region | Not needed: `all_regions` is on |
| Copy it to other Regions | `replication` of the bucket in `storage/s3/standard` |

For `organization = true` the bucket needs one more statement in `policy_statements` of `storage/s3/standard`: `cloudtrail.amazonaws.com` may `s3:PutObject` to `AWSLogs/<organization ID>/*`.

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Insights for data events | Console or CLI | |
| Tags of resources in the events | Console or CLI | |

### Security & Compliance Guardrails

- **Proof of changes is always on** (`enable_log_file_validation`): AWS signs the files, and `aws cloudtrail validate-logs` finds a changed or deleted one.
- Put the bucket into another account, so that nobody here can delete the files.
- `trail_changed` tells you when somebody stops the trail, which attackers do first.

#### Key policy

The key needs `cloudtrail.amazonaws.com` with `kms:GenerateDataKey`, `kms:Decrypt` and `kms:DescribeKey`, limited to the ARN of the trail. With `logs` it also needs `logs.<region>.amazonaws.com`. Both are in the complete example.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. The files in the bucket stay after a destroy. Use Object Lock of the bucket. |
| Backup | The bucket keeps the files. |
| Encryption | Your key by default. `encryption = "aws_key"` leaves it to the bucket. |
| Encryption in transit | CloudTrail uses only TLS. |
| Logging | This is the log. The copy in CloudWatch Logs is off, and kept for 3 days. |
| Alarms | No metric of its own. Use `alerts`, or metrics on the log group. |
| IAM | One role for CloudWatch Logs, or yours. |
| Public access | None. |
| High availability | Run by AWS, in every Region. |
| Secrets | None. Values of passwords and secrets are not in the events. |
| Cost | Storage, and each paid event: [prices](https://aws.amazon.com/cloudtrail/pricing/). |

#### Alerts

| Event | You get a message when |
| --- | --- |
| `trail_changed` (default) | Somebody stops, changes or deletes a trail |
| `root_used` (default) | Somebody works as root |
| `login_without_mfa` | An IAM user or root signs in to the console without a second factor |
| `access_key_created` | Somebody makes an access key |
| `key_deletion` | A KMS key is turned off or will be deleted |

EventBridge sees only calls in its own Region. **Calls of IAM and root arrive in us-east-1:** call the module there too, or send them on with `integration/eventbridge/rules`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "main"
  bucket_name = "shop-dev-trail-files"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}
```

### Complete Production Example

All settings, two kinds of data events, calls through the S3 endpoint, a copy in CloudWatch Logs and alerts.

These cannot be combined: `organization` and `all_regions = false`; `call_rate` and `record = "read"`; `role` and `managed_policy_arns` or `permissions_boundary_arn`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "trail"
  service_principals = {
    trail = {
      service     = "cloudtrail.amazonaws.com"
      actions     = ["kms:GenerateDataKey", "kms:Decrypt", "kms:DescribeKey"]
      source_arns = ["arn:aws:cloudtrail:eu-west-1:111122223333:trail/shop-prod-main"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-trail-alerts" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/cloudtrail/shop-prod-*"] }]
    }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "trail-files"
  kms_key_arn  = module.kms.arn
  log_delivery = ["cloudtrail"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "trail-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "main"
  bucket_name       = module.files.ready.name
  kms_key_arn       = module.kms.arn
  management_events = { exclude = ["rds_data"] }
  insights          = ["error_rate"]

  data_events = {
    customer-files = { type = "AWS::S3::Object", arns = ["arn:aws:s3:::shop-prod-customer-files/"] }
    order-changes  = { type = "AWS::DynamoDB::Table", arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], only = "write" }
  }

  network_events = {
    s3 = { service = "s3.amazonaws.com" }
  }

  logs   = { create = true, retention_in_days = 3 }
  alerts = { security = { sns_topic_arn = module.alerts.arn, events = ["trail_changed", "root_used", "login_without_mfa", "key_deletion"] } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `bucket_name` | Bucket for the files. | `string` | `**Required**` | Yes |
| `bucket_prefix` | Folder in the bucket. | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key, in the Region of the bucket. | `string` | `null` | With `customer_key` |
| `enabled` | `false` stops the recording. | `bool` | `true` | No |
| `all_regions` | Every Region, also new ones. | `bool` | `true` | No |
| `organization` | Every account of the organization. | `bool` | `false` | No |
| `management_events` | `{ record = "all", exclude = [] }`. | `object({...})` | `{}` | No |
| `data_events` | Label to `{ type, arns = [], except_arns = [], event_names = [], only }`. **Paid.** | `map(object({...}))` | `{}` | No |
| `network_events` | Label to `{ service, event_names = [] }`. **Paid.** | `map(object({...}))` | `{}` | No |
| `insights` | `call_rate`, `error_rate`. **Paid.** | `set(string)` | `[]` | No |
| `logs` | `{ create = false, retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `files_topic_arn` | SNS topic for each new file. | `string` | `null` | No |
| `record_own_deliveries` | Record the writes of the trail itself. | `bool` | `true` | No |
| `delegated_admin_account_id` | Member account that manages the trails of the organization. | `string` | `null` | No |
| `role` | `{ arn }` of your own role for CloudWatch Logs. | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Limits the role of the module. | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the trail. | No |
| `arn` | ARN of the trail. | No |
| `home_region` | Region in which it can be changed. | No |
| `log_group_name` | Null without `logs`. | No |
| `role_arn` | Null without `logs`. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
