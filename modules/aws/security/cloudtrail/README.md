# AWS CloudTrail Module

One trail that records who did what in the account, in all Regions. The files go to your bucket, encrypted with your key.

With only the required inputs it records every change and read of settings in every Region. AWS does not charge for the first copy of these events; you pay for storage and the key.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account, or once for the whole organization with `organization = true` |
| Price while idle | None for the first trail. You pay for storage and extra events |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `bucket_name` | `storage/s3/standard` `ready` | The bucket for the files. `ready` waits for its policy. Best in an own account for logs |
| `files_topic_arn` | `integration/sns` `ready_arn` | A message for each new file, for tools. The topic must allow the trail, see [Key policy](#key-policy) |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the files. Its policy must allow CloudTrail |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a login as root or a stopped trail |

## Used by

No other module takes an output of this one yet.

## Values by environment

It records every environment of the account and knows no dev or prod. Turn on `data_events` only for buckets, tables and functions with sensitive data: they are paid.

## Architecture & Managed Resources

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
| `aws_cloudwatch_event_rule.relay`, `aws_cloudwatch_event_target.relay`, `module.relay_role[0]` | One for each other Region, with `alerts` | `alert_regions` |
| `terraform_data.region` | On. Nothing in AWS: it keeps the name of the role | - |

One trail for each account is enough. **A second trail with the same management events is paid.**

### What is recorded

| Events | Input | Default | Cost |
| --- | --- | --- | --- |
| Settings: a new role, a changed bucket | `management_events` | All | First copy free |
| Data: a file read, a row written | `data_events` | None | For each event. **A busy bucket can cost a lot: name only the `arns` you need** |
| Calls through VPC endpoints | `network_events` | None | For each event |
| Unusual numbers of calls or errors | `insights` | None | By the number of events |

In `data_events`, `arns` and `except_arns` compare the start of an ARN, and `arn_endings` and `except_arn_endings` its end, such as `.csv`. **With both `arns` and `arn_endings`, one match is enough:** a file is recorded when
it is in the folder or has the ending. What an `except_` list names is never recorded. See [how CloudTrail compares](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/filtering-data-events.html).

To search the files use [`analytics/athena`](../../analytics/athena/README.md). **CloudTrail Lake (`aws_cloudtrail_event_data_store`) is not in this module:** AWS closed it for new customers on 2026-05-31.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`, or `organization = true` once for all accounts |
| Use it from another account | The bucket can be in another account, such as one for audits |
| Create it in another Region | Not needed: `all_regions` is on |
| Copy it to other Regions | `replication` of the bucket in `storage/s3/standard` |

For `organization = true` the bucket needs one more statement in `policy_statements` of `storage/s3/standard`: `cloudtrail.amazonaws.com` may `s3:PutObject` to `AWSLogs/<organization ID>/*`.

### Not covered

| Left out | Reason |
| --- | --- |
| `event_selector` | `data_events` and `management_events` use the advanced selectors. They know more kinds of resources and filters, and AWS takes only one of the two |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Insights for data events | Console or CLI | |
| Tags of resources in the events | Console or CLI | |

## Security & Compliance Guardrails

- **Proof of changes is always on** (`enable_log_file_validation`): AWS signs the files, and `aws cloudtrail validate-logs` finds a changed or deleted one.
- Put the bucket into another account, so that nobody here can delete the files.
- `trail_changed` tells you when somebody stops the trail, which attackers do first.

### Key policy

The key needs `cloudtrail.amazonaws.com` with `kms:GenerateDataKey`, `kms:Decrypt` and `kms:DescribeKey`, limited to the ARN of the trail. With `logs` it also needs `logs.<region>.amazonaws.com`. Both are in the complete example.

**`files_topic_arn`:** the topic needs `publishers = { trail = "arn:aws:cloudtrail:<region>:<account>:trail/<application>-<environment>-<name>" }`, and its key `cloudtrail.amazonaws.com` with `kms:GenerateDataKey` and
`kms:Decrypt`. Write this ARN by hand: the output `arn` of the trail would be a circle.

**Trail of an organization:** its ARN always has the ID of the **management** account, also when the delegated administrator makes it. Use this ARN in the policies of the key and the bucket.

### Baseline features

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

### Alerts

| Event | You get a message when |
| --- | --- |
| `trail_changed` (default) | Somebody stops, changes or deletes a trail |
| `root_used` (default) | Somebody signs in as root, or changes something as root |
| `login_without_mfa` | An IAM user or root signs in to the console without a second factor |
| `access_key_created` | Somebody makes an access key |
| `key_deletion` | A KMS key is turned off or will be deleted |

EventBridge sees only events of its own Region. AWS records **a sign-in as root in us-east-1, us-east-2 or us-west-2**, and calls of IAM in us-east-1. So the module makes a rule in these three Regions too, which
sends the events to this one: `alert_regions`. The topic stays in your Region.

- **Sign-ins of IAM users** are recorded in us-east-1, us-east-2, eu-north-1, ap-southeast-2, or in the Region of the sign-in address. For `login_without_mfa` add these to `alert_regions`.
- `key_deletion` counts only in this Region and those of `alert_regions`.
- Calls that only read, such as `List` and `Describe`, are not seen, also not from root.
- Does a policy of your organization close some Regions? Then name only the open ones, or the apply is refused.

### Sandbox test

`tests/sandbox` makes a key, a bucket and a trail for one Region that records changes, the writes to one folder without a part of it, and the writes to files with some endings. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_account_id=<account ID>`.
- It costs a little if the account has a trail already, because a second one with the same events is paid.
- The key stays in "Pending deletion" for 7 days.
- The endings are not limited to a bucket, so they are names that no real file has, such as `.trail-sbx-csv`.
- It writes no files, so it does not show which ones CloudTrail records.
- It does not test an organization, `logs`, `insights`, `network_events` and `alerts`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

- `trail`: one account. All settings, two kinds of data events, calls through the S3 endpoint, a copy in CloudWatch Logs, a message for each file and alerts.
- `organization_trail`: every account, made in the management account, into a bucket of the account for logs. It uses the key of AWS and your own role, and lets the account 222233334444 manage it.

Take one of them for the changes of settings: **a second trail with the same events is paid.**

These cannot be combined: `organization` and `all_regions = false`; `call_rate` and `record = "read"`; `role` and `managed_policy_arns` or `permissions_boundary_arn`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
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
| `data_events` | Label to `{ type, arns = [], arn_endings = [], except_arns = [], except_arn_endings = [], event_names = [], only }`. **Paid.** | `map(object({...}))` | `{}` | No |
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
| `alert_regions` | Regions whose events reach `alerts` too. By default us-east-1, us-east-2 and us-west-2. | `set(string)` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the trail. | No |
| `arn` | ARN of the trail. | No |
| `home_region` | Region in which it can be changed. | No |
| `log_group_name` | Null without `logs`. | No |
| `role_arn` | Null without `logs`. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
