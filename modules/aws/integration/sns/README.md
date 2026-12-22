# AWS SNS Topic Module

Creates one Amazon SNS topic, standard or FIFO, encrypted with the caller's customer managed KMS
key. The module writes the topic policy itself (TLS-only deny, one statement per service
publisher, optional extra Allow statements), subscribes SQS queues and Lambda functions in the
same account and Region, attaches a redrive policy to each subscription that has a dead-letter
queue, and can add a message data protection policy and CloudWatch alarms. It is the fan-out
point that `integration/sqs` `producers` and every module's `alarms.sns_topic_arn` consume.

### Architecture & Managed Resources

```text
publishers (S3, CloudWatch alarms, Backup, policy_statements principals)
        |  SNS:Publish over TLS, allowed by aws_sns_topic_policy.this
        v
aws_sns_topic.this  (kms_key_arn, standard or .fifo)
        |-- aws_sns_topic_subscription.this[key] --> SQS queue  (redrive --> SQS DLQ)
        |-- aws_sns_topic_subscription.this[key] --> Lambda function (optional DLQ)
        |-- aws_sns_topic_data_protection_policy.this["this"]  (opt-in)
        '-- module.alarms (observability/cloudwatch/alarm) --> alarms.sns_topic_arn
```

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_sns_topic.this` | Owned | Always |
| `aws_sns_topic_policy.this` | Owned | Always (the TLS-only deny is mandatory) |
| `aws_sns_topic_subscription.this` | Owned, `for_each` over `subscriptions` | One per `subscriptions` entry |
| `aws_sns_topic_data_protection_policy.this` | Owned | `data_protection.create = true` (off by default) |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | `alarms.create = true` (off by default) |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current` | Read | Always (inline key check and the account and Region checks) |
| KMS key, key policy, SQS queues, DLQs, queue policies, Lambda functions and permissions, alarm topic | Referenced (ARNs in) | Owned by `security/kms`, `integration/sqs`, `integration/dlq`, `compute/lambda` and the caller |

The module does not create a key, alias, key policy, grant, IAM role, DLQ, queue policy, Lambda
permission or log group. It does not subscribe email, SMS, HTTP(S), Firehose or mobile-push
endpoints, and it does not make cross-account or cross-Region subscriptions. It has no `region`
input, no `provider` block and no top-level `create` switch.

Delivery order inside one apply: topic, then subscriptions, policy, data protection policy and
alarms. Another module's alarms that publish to this topic create no resource-level cycle.

**Names.** The topic is named `<application>-<environment>-<name>`. A FIFO topic gets the `.fifo`
suffix that AWS requires (`<application>-<environment>-<name>.fifo`). The name is not truncated:
a rendered name over 256 characters, or 251 for FIFO, fails at plan. Alarms are named
`<application>-<environment>-<name>-<key>` by the alarm child, and CloudWatch allows 255
characters, so with `alarms.create = true` the rendered name is at most 234 characters while
`notifications_failed` (the longest key) is on. A longer name fails at plan on `alarms`.

**Tags.** `Application`, `Environment`, `Name` and `ManagedBy = Terraform` on the topic and on
every alarm. On the topic, `Name` is the topic name, with `.fifo` on a FIFO topic. This is the one
exception to the rule that `Name` is the rendered name as given (standard 12): the tag matches the
real topic name in the console and the ARN, which AWS requires to end in `.fifo`. On each alarm,
the alarm child sets `Name` to that alarm's name (`<application>-<environment>-<name>-<key>`).
Caller `tags` merge first and cannot override them. Subscriptions, the topic policy and the data
protection policy have no `tags` argument.

**Switches.** `fifo.enabled`, `data_protection.create` and `alarms.create`, all `false` by default.
Defaults are the same in every environment; `environment` is a label only.

**Recovery, HA and logging.**

- **No backup.** AWS Backup does not support SNS. The topic is configuration held in Terraform
  state; recovery is a re-apply. FIFO topics have native archive and replay
  (`fifo.archive_retention_days`).
- **No `ha` input.** Topics are regional and AZ redundancy is built in
  ([SNS resilience](https://docs.aws.amazon.com/sns/latest/dg/disaster-recovery-resiliency.html)).
- **No logging and no log group.** Delivery-status logging needs IAM roles, and SNS creates its
  own `sns/<region>/<account>/<topic>` log groups, whose retention and encryption the module
  could not control. It is not configured.
- **No role**, so there is no `permissions_boundary_arn`.

### Security & Compliance Guardrails

**Encryption at rest.** `kms_key_arn` is required and encrypts the topic (`kms_master_key_id`).
There is no fallback to the AWS managed `alias/aws/sns` key. SNS accepts a key ID, key ARN, alias
or alias ARN; this module accepts only a key ARN or key ID. The inline key check in `data.tf`
fails the plan unless the key is enabled, customer managed, `key_spec = SYMMETRIC_DEFAULT` (SNS
supports only symmetric keys), `key_usage = ENCRYPT_DECRYPT`, and in the caller's account. SNS
also accepts keys from another account; this module is stricter. No provider data source returns a
key policy, so the module cannot check that the key policy grants SNS what it needs.

**Key policy statements the caller adds** (through `security/kms` `service_principals` and
`key_user_arns`). `Resource: "*"` in a key policy means "this key".

| # | Principal | Actions | Conditions | When |
| --- | --- | --- | --- | --- |
| K1 | `sns.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey*` | `StringEquals kms:EncryptionContext:aws:sns:topicArn` = this topic's ARN (with `.fifo` for FIFO); `StringEquals aws:SourceAccount` = your account | Always |
| K2 | `cloudwatch.amazonaws.com` | `kms:GenerateDataKey*`, `kms:Decrypt` | `StringEquals aws:SourceAccount`; `ArnLike aws:SourceArn` = the alarm ARN or `arn:aws:cloudwatch:<region>:<account>:alarm:*` | A `cloudwatch` publisher exists, or other modules' alarms publish here |
| K3 | `s3.amazonaws.com` | `kms:GenerateDataKey*`, `kms:Decrypt` | `StringEquals aws:SourceAccount`; `ArnLike aws:SourceArn` = the bucket ARN | An `s3` publisher exists |
| K4 | `backup.amazonaws.com` | `kms:GenerateDataKey*`, `kms:Decrypt` | None documented by AWS | A `backup` publisher exists |
| K5 | In-account application roles that publish | `kms:GenerateDataKey*`, `kms:Decrypt` | None (pass as `key_user_arns`) | Roles publish to the topic |
| K6 | `sns.amazonaws.com` on each subscribed queue's key and DLQ key | `kms:Decrypt`, `kms:GenerateDataKey*` | Scoped per the queue module's README | Encrypted queues subscribe |
| K7 | Each other service granted through `policy_statements`, for example `cloudtrail.amazonaws.com` or `config.amazonaws.com` | `kms:GenerateDataKey*`, `kms:Decrypt` | As that service documents | That service publishes to the topic |

Lambda subscribers need no grant on the topic key: SNS decrypts before delivery.

KMS cost estimate from
[SNS key management](https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html):
`R = B / D * (2 * P)` requests, where `B` is the billing period in seconds, `D` the data key
reuse period (300 seconds) and `P` the number of publishing principals.

**Encryption in transit.** The first topic policy statement is always `DenyInsecureTransport`:
`Deny`, `Principal "*"`, `SNS:Publish` on this topic when `aws:SecureTransport` is `false`. SSE
topics already require HTTPS and SigV4; this is defence in depth. Extra statements are Allow only,
so the deny cannot be replaced.

**Topic policy.** The module writes the whole policy in `aws_sns_topic_policy.this` and never sets
`aws_sns_topic.policy`. A new topic is private to its owner account, so no owner statement is
written. Publisher statements, one per `publishers` entry, Sid `Publisher<Key>`:

| Type (from the ARN) | Principal | Statement | Topic type | Source |
| --- | --- | --- | --- | --- |
| `s3` bucket ARN | `s3.amazonaws.com` | `SNS:Publish`, `ArnEquals aws:SourceArn` = bucket, `StringEquals aws:SourceAccount` = caller account | Standard only. The bucket must be in this Region | [S3 destinations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/grant-destinations-permissions-to-s3.html) |
| `cloudwatch` alarm ARN | `cloudwatch.amazonaws.com` | `SNS:Publish`, `ArnLike aws:SourceArn` = alarm ARN, `StringEquals aws:SourceAccount`. An alarm ARN with non-ASCII characters gets only `aws:SourceAccount` | Standard and FIFO | [Alarm notifications](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Notify_Users_Alarm_Changes.html) |
| `backup` vault ARN | `backup.amazonaws.com` | `SNS:Publish`, no condition, as AWS documents it | Standard only, same account | [Backup notifications](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-notifications.html) |

**Publishers that relied on the default policy.** SNS gives a new topic a default access policy
whose owner statement lets the owner account use the topic. `aws_sns_topic_policy.this` replaces
the whole policy, so that statement is gone, and only the statements the module writes remain.
A service that publishes and is not a `publishers` type therefore needs its own statement in
`policy_statements`, plus K7 on the key. CloudTrail and AWS Config are the common cases; their
pages give the topic policy statements
([CloudTrail SNS topic policy](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/cloudtrail-permissions-for-sns-notifications.html),
[AWS Config SNS topic policy](https://docs.aws.amazon.com/config/latest/developerguide/sns-topic-policy.html)):

```hcl
policy_statements = {
  CloudTrailPublish = {
    actions            = ["SNS:Publish"]
    service_principals = ["cloudtrail.amazonaws.com"]
    conditions = [
      {
        test     = "StringEquals"
        variable = "aws:SourceArn"
        values   = ["arn:aws:cloudtrail:us-east-1:111122223333:trail/orders-prod-trail"]
      },
    ]
  }
  ConfigPublish = {
    actions            = ["SNS:Publish"]
    service_principals = ["config.amazonaws.com"]
    conditions = [
      {
        test     = "StringEquals"
        variable = "aws:SourceAccount"
        values   = ["111122223333"]
      },
    ]
  }
}
```

Without these statements CloudTrail rejects the topic when the trail is created or updated.
Config tries its IAM role first and then its service principal; without `ConfigPublish` the
service-principal attempt is denied. Whether a role in
this account keeps publishing through its identity policy alone is checked in the sandbox
(`tests/sandbox/integration.tftest.hcl`, run `service_publishers`).

`policy_statements` adds Allow statements keyed by Sid (letters and digits). `DenyInsecureTransport`
and Sids starting with `Publisher` are reserved. Actions must be SNS actions without wildcards.
`aws_principals` must be full IAM ARNs: a bare account ID is rewritten by AWS to a root ARN and
causes a perpetual diff. `*` is rejected in actions and principals. Resource is always this topic.

**Wildcards, named.** No statement has a wildcard action or resource. The only `*` values are:

1. `Principal "*"` in the `DenyInsecureTransport` deny statement.
2. A trailing `alarm:*` in a CloudWatch publisher's `aws:SourceArn`, when the caller passes it
   (recommended: it lets every alarm in the account and Region publish, scoped by
   `aws:SourceAccount`).
3. `Principal ["*"]`, the default of `data_protection.statements[*].principals`. This is data
   protection policy syntax for "every principal", not an IAM grant.
4. `Resource: "*"` in the caller's key policy statements K2 to K4 (meaning "this key").

**Subscriber grants** (owned by the subscriber's module; listed so the caller can wire them):

- **SQS queue policy:** `sns.amazonaws.com` `sqs:SendMessage`, `ArnEquals aws:SourceArn` = topic
  ARN (`integration/sqs` `producers`).
- **SQS queue key:** `sns.amazonaws.com` `kms:Decrypt` and `kms:GenerateDataKey*` (K6).
- **Subscription DLQ:** the DLQ policy allows `sns.amazonaws.com` `SQS:SendMessage` with
  `aws:SourceArn` = topic ARN; the DLQ uses a customer managed key that grants
  `sns.amazonaws.com`; the DLQ is in the subscription's account and Region. AWS recommends 14-day
  retention. `integration/dlq` writes this through its `producers` input.
- **Lambda function:** a resource-based permission for `sns.amazonaws.com`,
  `lambda:InvokeFunction`, source ARN = topic ARN (`compute/lambda`).

SNS does not retry client-side errors such as a missing grant, so a missing grant loses messages
to the DLQ or drops them. The `notifications_failed`, `redriven_to_dlq` and `redrive_failed` alarms
catch this.

**Secrets.** The module has no secret input. Do not put secrets in filter policies, policy
statements or data protection documents; they are stored in state and in AWS in plain text.

**Public exposure.** None by default. A topic is reachable only by its owner account, the
generated publisher statements and the caller's `policy_statements`.

Security best practices: <https://docs.aws.amazon.com/sns/latest/dg/sns-security-best-practices.html>

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (the test files need `>= 1.11`: they use `override_during` and the run-block `state_key`, both added in Terraform 1.11) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against Terraform 1.17.3 and `hashicorp/aws` 6.75.0 (argument names and types checked
with `terraform providers schema -json`).

| Child module | Purpose |
| --- | --- |
| `observability/cloudwatch/alarm` | The topic's CloudWatch alarms |

## Usage Examples

### Minimal Working Example

```hcl
module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

```hcl
module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn

  tags = {
    Team = "payments"
  }

  topic = {
    tracing_config = "Active"
  }

  subscriptions = {
    fulfilment = {
      endpoint_arn          = module.fulfilment_queue.arn
      dead_letter_queue_arn = module.fulfilment_dlq.arn
      raw_message_delivery  = true
      filter_policy = jsonencode({
        eventType = ["order_placed", "order_cancelled"]
      })
      filter_policy_scope = "MessageBody"
    }
    audit = {
      endpoint_arn = module.audit_function.arn
    }
  }

  publishers = {
    uploads = module.uploads_bucket.arn
    alarms  = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
    backups = module.backup.vault_arn
  }

  policy_statements = {
    AllowReportingRole = {
      actions        = ["SNS:GetTopicAttributes", "SNS:ListSubscriptionsByTopic"]
      aws_principals = ["arn:aws:iam::111122223333:role/orders-prod-reporting"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.operations_topic.arn
    thresholds = {
      notifications_failed = 5
    }
  }
}
```

A FIFO topic for FIFO queues (S3, Backup and Lambda cannot be used with FIFO):

```hcl
module "orders_fifo" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = module.kms.arn

  fifo = {
    enabled                     = true
    content_based_deduplication = true
    archive_retention_days      = 7
  }

  subscriptions = {
    ledger = {
      endpoint_arn          = module.ledger_queue.arn # a .fifo queue
      dead_letter_queue_arn = module.ledger_dlq.arn   # a .fifo DLQ
    }
  }
}
```

The runnable versions are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of the topic name and the `Application` tag. `^[0-9A-Za-z_-]+$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Topic name part. Topic name is `<application>-<environment>-<name>`, plus `.fifo` for FIFO. `^[0-9A-Za-z_-]+$`; rendered name at most 256 characters (251 for FIFO). | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed symmetric key that encrypts the topic. Aliases are not accepted. Not nullable. | `string` | **Required** | Yes |
| `tags` | Caller tags merged under the mandatory tags. At most 46. Keys must not start with `aws:` in any casing (reserved by AWS). | `map(string)` | `{}` | No |
| `topic` | `maximum_message_size` (1024 to 1048576, default 262144), `signature_version` (1 or 2, default 2), `tracing_config` (`PassThrough` default, or `Active` on a standard topic). | `object({...})` | `{}` | No |
| `fifo` | `enabled` (default `false`, recreates the topic when changed), `content_based_deduplication` (default `false`), `throughput_scope` (`Topic` or `MessageGroup`; `Topic` is set when null), `archive_retention_days` (1 to 365). The last three only with `enabled = true`. | `object({...})` | `{}` | No |
| `publishers` | Map of key (`^[a-z][a-z0-9]{0,63}$`) to an S3 bucket, CloudWatch alarm or Backup vault ARN. One Allow `SNS:Publish` statement each. | `map(string)` | `{}` | No |
| `subscriptions` | Map of key (`^[a-z][a-z0-9_]{0,63}$`) to `endpoint_arn` (SQS queue or Lambda function ARN), `dead_letter_queue_arn` (SQS ARN; required for SQS), `raw_message_delivery` (SQS only, default `false`), `filter_policy` (JSON), `filter_policy_scope` (`MessageAttributes` or `MessageBody`, needs `filter_policy`). | `map(object({...}))` | `{}` | No |
| `policy_statements` | Map of Sid to extra Allow statements: `actions` (SNS actions, no `*`), `service_principals`, `aws_principals` (full IAM ARNs), `conditions` (`test`, `variable`, `values`). | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn` (`null` or an SNS topic ARN), `disabled` (alarm keys to skip), `thresholds` (alarm key to threshold, each greater than 0). | `object({...})` | `{}` | No |
| `data_protection` | Opt-in message data protection policy: `create` (default `false`), `name` (default the rendered name), `description`, `statements` (`sid`, `direction`, `principals`, `data_identifiers`, `operation`, `audit`, `deidentify`). | `object({...})` | `{}` | No |

`data_protection.statements[*]` fields: `direction` is `Inbound` or `Outbound`; `principals`
defaults to `["*"]`; `operation` is `Audit`, `Deny` or `Deidentify`. `audit` (required for and only
with `Audit`) has `sample_rate` (0 to 99) and `findings_destination` and `no_findings_destination`,
each with optional `log_group` (must start with `/aws/vendedlogs/`), `delivery_stream` and
`bucket`. `deidentify` (required for and only with `Deidentify`) has either one `mask_character` or
`redact = true`. The module renders `Version "2021-06-01"`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Topic ARN (the provider `id` of a topic is its ARN). | No |
| `arn` | Topic ARN. Consumed by `integration/sqs` `producers`, every module's `alarms.sns_topic_arn`, `storage/backup`, CloudTrail, Config, Valkey and MemoryDB. | No |
| `name` | Topic name, with `.fifo` for a FIFO topic. | No |
| `kms_key_arn` | ARN of the caller's key, read back by the key check. Never null. | No |
| `alarm_arns` | Alarm key to ARN. `{}` when alarms are off. | No |
| `subscription_arns` | Subscription key to ARN. `{}` when there are none. | No |

No output is null and none is sensitive. No whole resource is exported.

## Alarms

Off by default. With `alarms.create = true` the module passes these definitions to
`observability/cloudwatch/alarm`. All use namespace `AWS/SNS`, dimension `TopicName` = the topic
name, statistic `Sum`, `GreaterThanOrEqualToThreshold`, period 300 seconds, one evaluation period
and `treat_missing_data = notBreaching`. SNS publishes topic metrics only while the topic is
active, up to six hours after the last API call.

| Key | Metric | Default threshold | What to do |
| --- | --- | --- | --- |
| `notifications_failed` | `NumberOfNotificationsFailed` | 1 | SNS stopped retrying delivery to an SQS or Lambda endpoint. Check the queue policy, the key grants and the Lambda permission, then the DLQ. |
| `redriven_to_dlq` | `NumberOfNotificationsRedrivenToDlq` | 1 | Messages are landing in a subscription DLQ. Fix the endpoint, then redrive. |
| `redrive_failed` | `NumberOfNotificationsFailedToRedriveToDlq` | 1 | The DLQ is unreachable or denies SNS, so messages are lost. Check the DLQ policy and key. |

`alarms.disabled` skips keys; `alarms.thresholds` overrides thresholds by key, and each threshold
must be greater than 0. Unknown keys and an `sns_topic_arn` that is not an SNS topic ARN fail at
plan. Two `check` warnings: alarms on with `sns_topic_arn = null` (the alarms have no action), and
`sns_topic_arn` equal to this topic's own ARN (an alarm loop). Renaming a key recreates the alarm.

## Plan-time Validation

| Rule | Rejected input |
| --- | --- |
| Names | `application` or `name` outside `^[0-9A-Za-z_-]+$` (a period is invalid); rendered name over 256 characters, or 251 for FIFO |
| Labels and tags | `environment` other than `dev`, `staging`, `prod`; more than 46 `tags`; a `tags` key starting with `aws:` in any casing |
| KMS | Alias or malformed `kms_key_arn`; key disabled, AWS managed, not `SYMMETRIC_DEFAULT`, not `ENCRYPT_DECRYPT`, or in another account (inline key check) |
| Topic | `maximum_message_size` outside 1024 to 1048576; `signature_version` other than 1 or 2; `tracing_config` other than `PassThrough` or `Active`; `Active` on a FIFO topic; size above 262144 with more than 100 subscriptions |
| FIFO | FIFO-only settings on a standard topic; `archive_retention_days` outside 1 to 365; `throughput_scope` other than `Topic` or `MessageGroup` |
| Publishers | Invalid key; ARN that is not an S3 bucket, CloudWatch alarm or Backup vault (error names the key); S3 or Backup publisher on a FIFO topic |
| Subscriptions | Invalid key; endpoint not an SQS or Lambda ARN; DLQ not an SQS ARN; an SQS queue name over 80 characters including `.fifo` (errors name the key); SQS subscription without a DLQ; `.fifo` queue on a standard topic; Lambda on a FIFO topic; DLQ type differing from its queue's, or a `.fifo` DLQ for Lambda; `raw_message_delivery` on Lambda; `filter_policy_scope` without `filter_policy` or outside its values; invalid filter policy JSON |
| Account and Region (precondition) | Subscriber, DLQ, CloudWatch or Backup publisher ARN in another partition, account or Region |
| Policy statements | Sid not alphanumeric, or reserved; empty actions, non-SNS actions or `*`; no principal; `aws_principals` that are not full IAM ARNs; invalid service principals |
| Alarms | `sns_topic_arn` that is not null or an SNS topic ARN; a threshold of 0 or less; unknown keys in `disabled` or `thresholds`; with `create = true`, an alarm name `<application>-<environment>-<name>-<key>` over 255 characters |
| Data protection | `create = true` without statements; invalid `direction`, `operation`, empty `sid`, `data_identifiers` or `principals`; more than one `Audit`; `audit` or `deidentify` block not matching the operation, or both or neither of `mask_character` and `redact`; `sample_rate` outside 0 to 99; log group not under `/aws/vendedlogs/`; rendered policy over 30720 characters (precondition) |

## Ownership, Lifecycle and Caveats

- **Recreation.** `name`, `application`, `environment` and `fifo.enabled` are part of the topic name
  or ForceNew, so changing one recreates the topic and changes its ARN. Roll the key policy K1
  condition, queue `producers`, S3 notifications and alarm actions that name the old ARN first.
  Subscription `endpoint` and protocol are ForceNew; subscriptions are keyed by stable caller keys.
- **Destroying a FIFO topic with an archive.** An active archive policy blocks deletion. Set
  `fifo.archive_retention_days = null`, apply, then destroy.
- **`throughput_scope = "MessageGroup"` is one-way.** AWS does not let it go back to `Topic`.
- **Topic policy replacement.** The policy is replaced whole on every change; one bad
  `policy_statements` entry can lock out publishers. Destroying the module resets the topic policy
  to the AWS default before the topic is deleted.
- **Data protection availability.** AWS closed message data protection to new customers on
  2026-04-30; existing users keep it. Behaviour on apply in a new account and FIFO support are not
  documented. The AWS alternative is a Lambda and Bedrock Guardrails design.
- **`signature_version` default is 2** (SHA256). The AWS default is 1.
- **Cross-account and cross-Region** subscriptions are out of scope and fail at plan.

## Quotas

From [SNS quotas](https://docs.aws.amazon.com/general/latest/gr/sns.html) and the `CreateTopic`
API: topic names up to 256 characters including `.fifo`; messages up to 262144 bytes by default and
1048576 with `maximum_message_size` (only up to 100 subscriptions); data protection policy up to
30720 characters; archive retention 1 to 365 days.

Not checked at plan, because they are adjustable quotas (standard 08 section 8.9; AWS raises them
on a quota increase request):

- 100 subscriptions per FIFO topic. A FIFO topic over 100 subscriptions fails at apply until the
  quota is raised.
- 200 filter policies per topic (subscriptions with a `filter_policy`). A topic over 200 fails at
  apply until the quota is raised.
- The account-level topic and publish-rate quotas.

## Deployer Permissions

`sns:CreateTopic`, `sns:TagResource`, `sns:SetTopicAttributes`, `sns:GetTopicAttributes`,
`sns:DeleteTopic`, `sns:Subscribe`, `sns:SetSubscriptionAttributes`,
`sns:GetSubscriptionAttributes`, `sns:Unsubscribe`, `sns:ListSubscriptionsByTopic` (the provider
tolerates its absence), `sns:PutDataProtectionPolicy`, `sns:GetDataProtectionPolicy`,
`kms:DescribeKey` for the key check, and the CloudWatch alarm permissions listed in
`observability/cloudwatch/alarm`. Data protection audit destinations need extra `logs:`,
`firehose:` or `s3:` actions. Whether `SetTopicAttributes` with a KMS key needs KMS actions on the
deployer is checked in the sandbox test.

## Open Questions

Facts not confirmed in AWS documentation, checked by `tests/sandbox/integration.tftest.hcl` or by
hand in the sandbox: a standard topic delivering to a FIFO queue (rejected here); Backup topic
policy conditions; the condition keys SNS sets when calling KMS (K1); `KmsMasterKeyId` stored
unchanged when given an ARN; X-Ray `Active` tracing on FIFO topics (rejected here); the DLQ type
rule for FIFO subscriptions; whether `TopicName` includes `.fifo`; whether a qualified Lambda ARN
is accepted as an endpoint (accepted here).

## Sources

- Provider `hashicorp/aws` v6.75.0: `website/docs/r/sns_topic`, `sns_topic_policy`,
  `sns_topic_subscription`, `sns_topic_data_protection_policy`; `internal/service/sns/topic.go`,
  `topic_subscription.go`, `topic_policy.go`.
- SNS developer guide: [server-side encryption](https://docs.aws.amazon.com/sns/latest/dg/sns-server-side-encryption.html),
  [key management](https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html),
  [encrypted topic with SQS subscriptions](https://docs.aws.amazon.com/sns/latest/dg/sns-enable-encryption-for-topic-sqs-queue-subscriptions.html),
  [access policy use cases](https://docs.aws.amazon.com/sns/latest/dg/sns-access-policy-use-cases.html),
  [dead-letter queues](https://docs.aws.amazon.com/sns/latest/dg/sns-dead-letter-queues.html),
  [FIFO topics](https://docs.aws.amazon.com/sns/latest/dg/sns-fifo-topics.html),
  [message archiving](https://docs.aws.amazon.com/sns/latest/dg/message-archiving-and-replay-topic-owner.html),
  [monitoring](https://docs.aws.amazon.com/sns/latest/dg/sns-monitoring-using-cloudwatch.html),
  [data protection policies](https://docs.aws.amazon.com/sns/latest/dg/sns-message-data-protection-policies.html).
- SNS API: [CreateTopic](https://docs.aws.amazon.com/sns/latest/api/API_CreateTopic.html),
  [Subscribe](https://docs.aws.amazon.com/sns/latest/api/API_Subscribe.html).
- Lambda: [using Lambda with SNS](https://docs.aws.amazon.com/lambda/latest/dg/with-sns.html).
- Module spec: `docs/superpowers/specs/aws/integration-sns.md`.
