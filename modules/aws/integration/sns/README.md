# AWS SNS Topic Module

Creates one SNS topic, standard or FIFO, decides who may send to it, and sends each message to queues, functions, Firehose streams,
HTTPS addresses, email and phones. It is also the topic for the alarms and alerts of the other modules.

With only the required inputs you get a standard topic, encrypted with your KMS key, that refuses calls without TLS. Only IAM roles and
users of your account can send to it.

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| topic[aws_sns_topic.this]
  app[Role of an app] -->|publisher_policy_json| topic
  aws["Alarms, S3, Backup, RDS ..."] -->|publishers| policy[aws_sns_topic_policy.this]
  other["EventBridge, other accounts, organization"] -->|policy_statements| policy --> topic
  topic --> sub["aws_sns_topic_subscription.this[label]"]
  sub --> sqs[integration/sqs]
  permission["aws_lambda_permission.this[label]"] --> lambda[Lambda function]
  sub --> lambda
  sub -->|firehose_role| firehose[Firehose stream]
  sub --> people[HTTPS, email, SMS]
  sub -->|dead_letter_queue_arn| dlq[Queue for failed messages]
  topic -->|delivery_logs| logs[Two log groups]
  topic -->|alarms| alarm[observability/cloudwatch/alarm]
  topic -->|arn, ready_arn| module[sns_topic_arn of other modules]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_sns_topic.this` | Always | `application`, `environment`, `name`, `encryption`, `kms_key_arn`, `display_name`, `maximum_message_size`, `tracing`, `fifo`, `https_delivery`, `delivery_logs` |
| `aws_sns_topic_policy.this` | Always | `publishers`, `policy_statements` |
| `aws_sns_topic_subscription.this["<label>"]` | One for each entry | `subscriptions` |
| `aws_lambda_permission.this["<label>"]` | One for each function | Lets this topic call the function |
| `module.firehose_role[0]` | With a Firehose subscription and no own role | `firehose_role` |
| `module.delivery_log_role[0]` | With `delivery_logs.create` and no own role | `delivery_logs` |
| `terraform_data.location` | Always. It remembers the Region and account for the names of roles and log groups, so that `depends_on` on the module never makes them again. The plan stops when the provider changes to another Region or account. Nothing in AWS | - |
| `module.delivery_log_groups["success"]`, `["failure"]` | With `delivery_logs.create` | `delivery_logs`, `encryption` |
| `module.alarms` | With `alarms.create` | `alarms` |

The topic is `<application>-<environment>-<name>`, with `.fifo` at the end of a FIFO topic.

A subscription waits for the topic policy, the permission on the function and the role for Firehose (`depends_on`), because AWS checks
them at once. The topic waits for the log groups and their role.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A topic for alarms | `publishers = { alarms = "arn:aws:cloudwatch:<region>:<account>:alarm:*" }` |
| A topic for EventBridge alerts | `policy_statements`, see [Who can send](#who-can-send) |
| An app that sends | `publisher_policy_json` on its role |
| An email to the team | `subscriptions = { team = { protocol = "email", endpoint = "team@example.com" } }` |
| Messages in order, without copies | `fifo = { enabled = true }`, only to queues |
| Only some messages for a subscriber | `filter_policy` in its subscription |
| The message as it was sent, without the frame of SNS | `raw_message_delivery = true` |
| To keep messages that cannot be delivered | `dead_letter_queue_arn` in the subscription. Use it for everything that matters |
| Another service that tests the topic at once, such as S3 notifications | `ready_arn` in place of `arn` |

#### Who can send

| Sender | On the topic | On your KMS key |
| --- | --- | --- |
| Role or user of this account | `publisher_policy_json` | In `publisher_policy_json` |
| CloudWatch alarms, S3, Backup, CloudTrail, RDS, SES, Budgets | `publishers` | A statement for the service, see [Key policy](#key-policy) |
| EventBridge and other services | `policy_statements` with `service_principals` and a condition | The same |
| Another account | `policy_statements` with `aws_principals`, **and** an IAM policy there | `kms:Decrypt` and `kms:GenerateDataKey` in the key policy, **and** in its IAM policy |
| Your organization | `policy_statements` with `*` and `aws:PrincipalOrgID` | The same condition in the key policy |

- **No service can send without an entry**, not even an alarm of the same account. The policy of the module replaces the one that AWS
  gives a new topic.
- `publishers` finds the service in the ARN, and limits it to this ARN and its account. Two exceptions, as AWS documents them:
  CloudTrail only to the ARN, and **Backup without a condition**. The bucket must be in this account. For a bucket of another account
  write a statement.
- `*` is allowed in the ARN, such as `alarm:shop-prod-*`.
- S3, Backup and SES cannot send to a FIFO topic.
- `*` as the principal needs your organization or account as a condition: `StringEquals` on `aws:PrincipalOrgID` or
  `aws:PrincipalAccount`, or `ForAnyValue:StringLike` on `aws:PrincipalOrgPaths` with `o-<your ID>/...`. The topic is never public.
- A service needs a condition on its source. `StringNotEquals`, `...IfExists` and values that start with `*` do not count.

EventBridge, as the alerts of the other modules need it:

```hcl
policy_statements = {
  EventBridge = {
    actions            = ["SNS:Publish"]
    service_principals = ["events.amazonaws.com"]
    conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
  }
}
```

#### The key of AWS does not work for AWS services

**With `encryption = "aws_key"` no message of a CloudWatch alarm, EventBridge, S3 or another AWS service arrives.** The topic then uses
`alias/aws/sns`. Only AWS can change the policy of that key, and it does not let other services in. AWS says: use a customer managed
key. So the plan stops when `publishers`, or `service_principals` in `policy_statements`, are used with `aws_key`.

`aws_key` is right for a topic that only your own apps in this account use.

#### Key policy

Add these to the key with `service_principals` or `key_policy_statements` of `security/kms`, as in the
[complete example](#complete-production-example). All need `kms:Decrypt` and `kms:GenerateDataKey`.

| Who | Principal | Condition |
| --- | --- | --- |
| CloudWatch alarms | `cloudwatch.amazonaws.com` | `aws:SourceAccount` |
| S3, RDS, SES, Budgets, CloudTrail, Backup | Such as `s3.amazonaws.com`, `events.rds.amazonaws.com` | `aws:SourceAccount`, if the page of the service names it |
| **EventBridge** | `events.amazonaws.com` | **Only `kms:EncryptionContext:aws:sns:topicArn`.** With `aws:SourceAccount` or `aws:SourceArn` no message arrives |
| SNS, for a replay from the archive | `sns.amazonaws.com` | `aws:SourceAccount` (not confirmed) |
| SNS, on the key of each **queue**, also of the dead-letter queue | `sns.amazonaws.com` | `aws:SourceArn` with the ARN of the topic, or `aws:SourceAccount`. The SQS page names SNS for both |
| CloudWatch Logs, with `delivery_logs` | `logs.<region>.amazonaws.com` | `kms:EncryptionContext:aws:logs:arn`, and more actions, see the example |

A queue with the key of SQS (`alias/aws/sqs`) cannot be a dead-letter queue. A function needs no right on the key: SNS decrypts first.

#### Subscriptions

| `protocol` | Address | What the other side needs |
| --- | --- | --- |
| `lambda` (default) | `endpoint_arn` | Nothing: the module gives SNS the right to call the function |
| `sqs` | `endpoint_arn` | The queue must allow the topic: `producers = { topic = module.<topic>.arn }` in `integration/sqs`, and pass its `ready_arn` here |
| `firehose` | `endpoint_arn` | Nothing: the module creates the role. The stream must be in this Region |
| `https` | `endpoint` | The website must confirm once, see below |
| `email`, `email-json` | `endpoint` | The person must click the link in the first email |
| `sms` | `endpoint`, such as `+14155550100` | A spending limit and a way out of the SMS sandbox, see `account-settings/sns` |

- **Write `protocol = "sqs"` for a queue.** Without it the module expects a function. The protocol is not read from the ARN, because the
  plan does not know the ARN of a queue from the same run.
- **HTTPS:** SNS sends a `SubscriptionConfirmation` message, and the website must open the link in it. With `auto_confirm = true`
  Terraform waits for that, up to `confirm_timeout_in_minutes`. The website should also check the signature of each message. The module
  always uses version 2 (SHA256).
- `http` without TLS is not offered.
- **An address with a secret in it, such as the URL of PagerDuty or a chat tool, would be in the Terraform state.** Use a Lambda
  function that reads the secret, or subscribe by hand:
  `aws sns subscribe --topic-arn <arn> --protocol https --notification-endpoint <url>`.
- Email addresses and phone numbers are in the state too.
- A subscription that nobody confirmed cannot be deleted by Terraform. AWS deletes it after 48 hours, or with the topic.

**Filter.** `filter_policy` is JSON. By default it looks at the attributes of the message, with `filter_policy_scope = "MessageBody"` at
the text, which must be JSON. At most 5 keys, and at most 150 combinations of values. A new filter needs up to 15 minutes.

```hcl
filter_policy       = jsonencode({ order = { status = ["paid", "cancelled"] } })
filter_policy_scope = "MessageBody"
```

**Failed messages.** SNS tries a queue or function again for 23 days, email and SMS for 6 hours, HTTPS as `https_delivery` says. It never
tries again when the address is gone or a right is missing. After that the message is lost, or goes to `dead_letter_queue_arn`: a queue of
this account and Region, FIFO for a FIFO topic, whose policy and key allow SNS.

**`https_delivery`** sets the tries, for the whole topic or in one subscription:

| Field | Default | Meaning |
| --- | --- | --- |
| `retries` | `3` | All tries after the first one, 0 to 100 |
| `no_delay_retries`, `min_delay_retries`, `max_delay_retries` | `0` | How many of them come at once, with the short delay, and at the end with the long delay. The rest grows between both |
| `min_delay_seconds`, `max_delay_seconds` | `20` | 1 to 3600. All delays together at most 3600 |
| `backoff` | `linear` | Or `arithmetic`, `geometric`, `exponential` |
| `max_per_second` | None | Most messages a second for each subscription, on average |
| `content_type` | `text/plain; charset=UTF-8` | `application/json` or `text/plain`. With `raw_message_delivery` in a subscription also others |
| `allow_overrides` | `true` | Only for the topic. `false`: the setting of a subscription does not count |

#### FIFO topics

- Messages of one group stay in order, and a copy within 5 minutes is dropped.
- Only queues can subscribe. A standard queue works too, but without the order. For a function, put a queue between them.
- `throughput_scope = "MessageGroup"` allows more messages a second. **AWS cannot change it back to `Topic`.**
- `archive_retention_days` keeps every message for 1 to 365 days, for a price. A subscription gets old messages again with
  `replay = { from, to }`, times in UTC. With `to`, the subscription **stops** there and gets no new messages until you remove `replay`.
- **An archive blocks the delete of the topic.** Remove `archive_retention_days` first and apply: AWS then deletes the archive.

#### Tracing

`tracing = "Active"` sends data to X-Ray when the sender traces its message. SNS needs a policy in X-Ray for that. It belongs to the
whole account and Region, so this module does not create it. The [complete example](#complete-production-example) has it
(`aws_xray_resource_policy.sns`). One is enough for all topics.

The API reference of AWS says that FIFO topics cannot do this, the developer guide says since 2023 they can. The module allows it.

#### Delivery logs

Off by default. With `create = true` SNS writes one entry for each failed delivery, and with `success_sample_rate` also for a part of the
others.

- SNS has fixed names: `sns/<region>/<account>/<topic>` and the same with `/Failure`. The module creates both first, so that they have
  your key and an end date.
- `types`: `lambda`, `sqs`, `firehose`, `https`. AWS has no such log for email. SMS are in `account-settings/sns`.
- The role may write only to these two log groups. AWS does not say if SNS sends the source account when it uses the role, so its trust has
  no such condition.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `policy_statements`: `SNS:Publish` to send, `SNS:Subscribe` to receive. The other account subscribes itself, see below |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. A queue or function in another Region can subscribe, see below |

**A queue or function of another account** must be subscribed by that account, or somebody must confirm it by hand. So the module refuses
it in `subscriptions`. Allow `SNS:Subscribe`, and create the subscription with the provider of the other account **in the Region of the
topic**:

```hcl
resource "aws_sns_topic_subscription" "partner" {
  provider = aws.partner

  topic_arn = module.orders.ready_arn
  protocol  = "sqs"
  endpoint  = "arn:aws:sqs:us-east-1:444455556666:partner-orders"
}
```

The policy of the queue there must allow the topic, as with `producers` of `integration/sqs`. A function there also needs an
`aws_lambda_permission`.

**A queue or function in another Region** of this account goes into `subscriptions` like any other. The permission of the function is
created in its Region. When one of the two Regions must be turned on in the account first (opt-in, such as `ap-east-1`), SNS has another
name there:

| Topic in | Function or queue in | Name of SNS |
| --- | --- | --- |
| Normal Region | Normal Region | `sns.amazonaws.com` |
| Normal Region | Opt-in Region | `sns.<region of the function or queue>.amazonaws.com` |
| Opt-in Region | Normal Region | `sns.<region of the topic>.amazonaws.com` |
| Opt-in Region | Another opt-in Region | `sns.<region of the function or queue>.amazonaws.com` |

Set it as `sns_principal` for a function. For a queue, write it into the policy of the queue.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_sns_topic` | `name`, `tags` | `application`, `environment`, `name`, `tags` |
| | `display_name`, `maximum_message_size` | Same name |
| | `kms_master_key_id` | `encryption`, `kms_key_arn` |
| | `signature_version` | Always `2`, the newest |
| | `tracing_config`, `delivery_policy` | `tracing`, `https_delivery` |
| | `fifo_topic`, `content_based_deduplication`, `fifo_throughput_scope`, `archive_policy` | `fifo` |
| | `lambda_*`, `sqs_*`, `firehose_*`, `http_*` for feedback | `delivery_logs` |
| | `application_*` for feedback, `policy`, `name_prefix` | Not used, see [Not covered](#not-covered) |
| `aws_sns_topic_policy` | `arn`, `policy` | `publishers`, `policy_statements` |
| `aws_sns_topic_subscription` | `protocol`, `endpoint`, `raw_message_delivery`, `filter_policy`, `filter_policy_scope` | `subscriptions` |
| | `redrive_policy`, `replay_policy`, `delivery_policy` | `dead_letter_queue_arn`, `replay`, `https_delivery` in `subscriptions` |
| | `endpoint_auto_confirms`, `confirmation_timeout_in_minutes` | `auto_confirm`, `confirm_timeout_in_minutes` in `subscriptions` |
| | `subscription_role_arn` | The created role, or `firehose_role` |
| All | `region` | Not an input: the Region of the provider. For the permission of a function, its Region |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_sns_topic_data_protection_policy` | Closed to new customers since April 30, 2026. AWS recommends a Lambda function with Bedrock Guardrails |
| `aws_sns_platform_application`, protocol `application`, `application_*` | Messages to apps on phones. The provider keeps the private key of the app in the Terraform state, and has no write-only argument. See below |
| Protocol `http` | Not encrypted |
| `policy` on the topic, `name_prefix` | The separate policy resource shows changes better, and names are fixed |
| No encryption | Possible in AWS, but the module always encrypts |

**Messages to apps on phones:** create the platform application by hand, so that the credential stays out of the state:

```bash
aws sns create-platform-application --name shop --platform GCM --attributes file://credential.json
rm credential.json
```

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Confirmation of an email or HTTPS address | The person or website opens the link | |
| Only the owner may unsubscribe (`AuthenticateOnUnsubscribe`) | `aws sns confirm-subscription --authenticate-on-unsubscribe true`, with the token of the first message | For email addresses that must not leave by one click |

#### What Terraform does not show

- If an email or HTTPS address is confirmed. Look in the console.
- A new `content_type` in `https_delivery` of a **subscription**, if nothing else changes in it: the provider ignores this field when it
  compares. Change `max_per_second` too, or recreate the subscription.

### Security & Compliance Guardrails

- **Calls without TLS are refused**, for every action that a topic policy can have. HTTPS addresses only, never HTTP.
- **Never public.** `*` needs a condition on your organization or accounts, and each AWS service one on its source.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **Skipped scanner rule:** `AWS-0136` wants a key of yours on every topic. `customer_key` is the default, and `aws_key` is a choice that
  you see in the code.
- Attributes, names and tags of messages and topics are not encrypted. Write no secrets there.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. Only a FIFO topic with an archive cannot be deleted |
| Backup and recovery | AWS Backup does not support it. The settings are in the code. Messages: a dead-letter queue, or `fifo.archive_retention_days` and `replay` |
| KMS encryption | Your key by default, `aws_key` as a choice. AWS allows no encryption, the module does not |
| Encryption in transit | Calls without TLS are refused. The TLS version is up to AWS |
| Logs | `delivery_logs`, off by default, 3 days, with the key of the topic |
| Alarms and alerts | `alarms`, off by default. SNS sends no events to EventBridge about deliveries |
| IAM | A role for Firehose and one for the logs, only when needed. Both take more policies and a boundary, or your own role |
| Public access | Never |
| High availability | More than one zone, managed by AWS. No copy in another Region |
| Secrets | None. Do not use an address with a secret in it, see [Subscriptions](#subscriptions) |
| Cost | Nothing while idle, except the KMS key. AWS charges messages, SMS, the archive, traces and logs. See [prices](https://aws.amazon.com/sns/pricing/) |

`firehose:ListDeliveryStreams` in the Firehose role is in the policy that AWS recommends. It is limited to your streams, like the rest.

#### Alarms

Off by default. The names are `<application>-<environment>-<name>-sns-<key>`. Each one counts for 5 minutes.

| Key | Default | Fires when |
| --- | --- | --- |
| `notifications_failed` | 1 | SNS gave up on a message. For HTTPS each failed try counts |
| `redriven_to_dlq` | 1 | A message went to a dead-letter queue |
| `redrive_failed` | 1 | A message is lost, because the dead-letter queue did not take it |
| `invalid_attributes` | 1 | A filter dropped a message with broken attributes |
| `invalid_message_body` | 1 | A filter dropped a message whose text is not JSON |
| `messages_published` | None, set a threshold | More messages than normal |

Send them to **another** topic. The plan stops when `sns_topic_arn` is this topic.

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
module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
```

### Complete Production Example

1. `orders` uses every input that a standard topic can have: alarms, a bucket, EventBridge and the organization send to it. A queue, two
   functions, a Firehose stream and a website receive. A partner account subscribes its own queue.
2. `operations` gets the alarms and sends them by email and SMS. `payments` is a FIFO topic with an archive. `internal` uses the key of AWS.
3. The queues, the bucket, the key, the role of the website and the X-Ray policy come from the same run.

**Before you apply it:** the functions, the two Firehose streams, the queue of the partner, the IAM policies `shop-*` and the role
`shop-sns-to-firehose` must exist, and `ap-east-1` must be turned on. The website must confirm within 5 minutes. All IDs are placeholders.

These cannot be combined: `fifo` with other receivers than queues, `kms_key_arn` with `aws_key`, and `role` with more policies or a boundary.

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
  alias  = "partner"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arns = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-*"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "messages"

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

    bucket = {
      service         = "s3.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    events = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arns] }]
    }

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

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application          = "shop"
  environment          = "prod"
  name                 = "orders"
  tags                 = { Team = "orders" }
  encryption           = "customer_key"
  kms_key_arn          = module.kms.arn
  display_name         = "Shop orders"
  maximum_message_size = 262144
  tracing              = "Active"

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
    bucket = module.uploads.arn
  }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    PartnerSubscribes = {
      actions        = ["SNS:Subscribe"]
      aws_principals = ["arn:aws:iam::444455556666:root"]
      conditions     = [{ test = "StringEquals", variable = "sns:Protocol", values = ["sqs"] }]
    }

    OrganizationPublishes = {
      actions        = ["SNS:Publish"]
      aws_principals = ["*"]
      conditions     = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
    }
  }

  https_delivery = {
    retries           = 50
    no_delay_retries  = 3
    min_delay_retries = 2
    max_delay_retries = 35
    min_delay_seconds = 1
    max_delay_seconds = 60
    backoff           = "exponential"
    max_per_second    = 10
    content_type      = "application/json"
    allow_overrides   = true
  }

  subscriptions = {
    shipping = {
      protocol              = "sqs"
      endpoint_arn          = module.shipping.ready_arn
      dead_letter_queue_arn = module.undelivered.ready_arn
      raw_message_delivery  = true
      filter_policy         = jsonencode({ order = { status = ["paid", "cancelled"] } })
      filter_policy_scope   = "MessageBody"
    }

    chat = {
      endpoint_arn          = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-chat"
      dead_letter_queue_arn = module.undelivered.ready_arn
      filter_policy         = jsonencode({ priority = ["high"] })
    }

    reports-hongkong = {
      protocol      = "lambda"
      endpoint_arn  = "arn:aws:lambda:ap-east-1:111122223333:function:shop-prod-reports:live"
      sns_principal = "sns.ap-east-1.amazonaws.com"
    }

    archive = {
      protocol             = "firehose"
      endpoint_arn         = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-prod-orders"
      raw_message_delivery = true
    }

    warehouse = {
      protocol                   = "https"
      endpoint                   = "https://warehouse.example.com/orders"
      dead_letter_queue_arn      = module.undelivered.ready_arn
      raw_message_delivery       = true
      auto_confirm               = true
      confirm_timeout_in_minutes = 5

      https_delivery = {
        retries           = 10
        min_delay_seconds = 5
        max_delay_seconds = 120
        backoff           = "geometric"
        max_per_second    = 5
        content_type      = "application/xml"
      }
    }
  }

  firehose_role = {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-firehose-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
  }

  delivery_logs = {
    create                   = true
    types                    = ["firehose", "https", "lambda", "sqs"]
    success_sample_rate      = 10
    retention_in_days        = 3
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-logs-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.operations.arn
    disabled      = ["invalid_attributes"]
    thresholds    = { notifications_failed = 5, messages_published = 10000 }
  }
}

module "operations" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "operations"
  kms_key_arn  = module.kms.arn
  display_name = "Shop alarms"
  publishers   = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }

  subscriptions = {
    team        = { protocol = "email", endpoint = "operations@example.com" }
    ticket-tool = { protocol = "email-json", endpoint = "tickets@example.com" }
    on-call     = { protocol = "sms", endpoint = "+14155550100" }
  }
}

module "payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "payments"
  kms_key_arn = module.kms.arn

  fifo = {
    enabled                     = true
    content_based_deduplication = true
    throughput_scope            = "MessageGroup"
    archive_retention_days      = 7
  }

  subscriptions = {
    ledger = {
      protocol             = "sqs"
      endpoint_arn         = module.ledger.ready_arn
      raw_message_delivery = true
      replay               = { from = "2026-10-01T10:00:00.000Z" }
    }
  }
}

module "internal" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "internal"
  encryption  = "aws_key"

  subscriptions = {
    audit = {
      protocol     = "firehose"
      endpoint_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-prod-audit"
    }
  }

  firehose_role = {
    role = { arn = "arn:aws:iam::111122223333:role/shop-sns-to-firehose" }
  }
}

module "shipping" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shipping"
  kms_key_arn = module.kms.arn
  producers   = { orders = module.orders.arn }
}

module "undelivered" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "undelivered-orders"
  kms_key_arn = module.kms.arn
  producers   = { orders = module.orders.arn }
}

module "ledger" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ledger"
  fifo        = true
  kms_key_arn = module.kms.arn
  producers   = { payments = module.payments.arn }
}

module "uploads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "uploads"
  kms_key_arn = module.kms.arn

  notifications = {
    topics = { orders = { arn = module.orders.ready_arn, prefix = "orders/" } }
  }
}

module "website_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "website"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    send-orders = { json = module.orders.publisher_policy_json }
  }
}

resource "aws_xray_resource_policy" "sns" {
  policy_name = "shop-prod-sns"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "SnsSendsTraces"
      Effect    = "Allow"
      Principal = { Service = "sns.amazonaws.com" }
      Action    = ["xray:PutTraceSegments", "xray:GetSamplingRules", "xray:GetSamplingTargets"]
      Resource  = "*"
      Condition = {
        StringEquals = { "aws:SourceAccount" = local.account_id }
        StringLike   = { "aws:SourceArn" = local.topic_arns }
      }
    }]
  })
}

resource "aws_sns_topic_subscription" "partner" {
  provider = aws.partner

  topic_arn = module.orders.ready_arn
  protocol  = "sqs"
  endpoint  = "arn:aws:sqs:us-east-1:444455556666:partner-orders"
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Letters, digits, `-` and `_`. **A change replaces the topic** | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. **A change replaces the topic** | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 200 characters. **A change replaces the topic** | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. With `aws_key` no AWS service can send | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `display_name` | Sender in emails, and the start of each SMS. At most 100 characters | `string` | `null` | No |
| `maximum_message_size` | Bytes, 1024 to 1048576. Above 262144 only `sqs`, `lambda` and `firehose`, at most 100 subscriptions | `number` | `262144` | No |
| `tracing` | `PassThrough` or `Active`, see [Tracing](#tracing) | `string` | `"PassThrough"` | No |
| `fifo` | `{ enabled = false, content_based_deduplication = false, throughput_scope = "Topic", archive_retention_days }`, see [FIFO topics](#fifo-topics). **A change of `enabled` replaces the topic** | `object({...})` | `{}` | No |
| `https_delivery` | Tries and speed for all HTTPS addresses, see [Subscriptions](#subscriptions). `null`: as AWS does it | `object({...})` | `null` | No |
| `publishers` | Label (lowercase letters and digits) to the ARN of a bucket, alarm, Backup vault, trail, RDS resource, SES identity or budget | `map(string)` | `{}` | No |
| `policy_statements` | Sid to `{ actions, service_principals = [], aws_principals = [], conditions = [{ test, variable, values }] }`. Only Allow | `map(object({...}))` | `{}` | No |
| `subscriptions` | Label to `{ protocol = "lambda", endpoint_arn, endpoint, dead_letter_queue_arn, raw_message_delivery = false, filter_policy, filter_policy_scope, auto_confirm = false, confirm_timeout_in_minutes = 1, sns_principal = "sns.amazonaws.com", replay = { from, to }, https_delivery }`, see [Subscriptions](#subscriptions) | `map(object({...}))` | `{}` | No |
| `firehose_role` | `{ role = { arn }, managed_policy_arns = [], permissions_boundary_arn }` | `object({...})` | `{}` | No |
| `delivery_logs` | `{ create = false, types = ["firehose", "https", "lambda", "sqs"], success_sample_rate = 0, retention_in_days = 3, role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`, see [Delivery logs](#delivery-logs) | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The ARN again: AWS uses it as the ID | No |
| `arn` | ARN of the topic, for `sns_topic_arn` of other modules and `producers` of `integration/sqs`. Does not wait for the policy | No |
| `ready_arn` | The same ARN, when the policy is in place. For `notifications` of `storage/s3/standard`, and for subscriptions of other accounts | No |
| `name` | Name of the topic, the dimension `TopicName` of its metrics | No |
| `kms_key_arn` | ARN of your key. Null with `aws_key` | No |
| `publisher_policy_json` | Sends to this topic. For `inline_policies` of `security/iam/role` | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. Empty when alarms are off | No |

**`arn` or `ready_arn`?** A bucket sends a test message when you add the topic to it. With `arn` the first apply can fail, because the
policy is not there yet. With `ready_arn` it waits. Use `arn` everywhere else, above all for `producers` of a queue that this topic sends
to.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `fifo.enabled` | **A new topic with a new ARN, and all subscriptions again.** Emails must be confirmed again |
| `protocol`, `endpoint_arn`, `endpoint`, or the label of a subscription | A new subscription. Messages in between are not sent |
| `kms_key_arn`, `encryption` | In place, for new messages. Keep the old key while an archive needs it |
| `fifo.throughput_scope` to `MessageGroup` | In place, and never back |
| `fifo.archive_retention_days` removed | **AWS deletes all messages in the archive** |
| `delivery_logs` off | The log groups are deleted with their entries |
| Topic destroyed | The policy goes first, then the subscriptions end and messages on their way are lost |

#### Move from an older version

The topic stays when the name stays the same.

- `topic` is gone: use `maximum_message_size` and `tracing`. The signature is always version 2.
- A queue needs `protocol = "sqs"`. A dead-letter queue is not forced any more.
- The module now creates the permission for each function. Remove your own `aws_lambda_permission`.
- `subscription_arns` is gone. Alarm names now have `-sns-` in them, so AWS creates the alarms again.
- The roles for Firehose and logs, `publisher_policy_json` and `ready_arn` are new.

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| An alarm fires but no message comes | No entry in `publishers`, or the key has no statement for `cloudwatch.amazonaws.com` | [Who can send](#who-can-send). The history of the alarm shows the error |
| EventBridge counts `FailedInvocations` | The key policy has `aws:SourceAccount` for `events.amazonaws.com` | [Key policy](#key-policy) |
| `Unable to validate the following destination configurations` from S3 | The bucket was faster than the policy | Use `ready_arn` |
| A queue gets nothing | Its policy or its key does not allow SNS | `producers` of `integration/sqs`, and the key policy |
| `Cycle` in the plan with a queue | `producers` got `ready_arn` | Use `arn` there |
| `subscriptions need endpoint_arn for lambda`, for a queue of the same run only in the apply | A queue without `protocol = "sqs"` | Write the protocol |
| The delete of a FIFO topic fails | It has an archive | Remove `archive_retention_days`, apply, then delete |
| An apply waits and fails at an HTTPS address | It did not confirm in time | Repair the website, or a longer `confirm_timeout_in_minutes` |
| `role cannot be assumed` right after the create | IAM needs some seconds | Apply again |

#### Quotas

100,000 standard and 1,000 FIFO topics for each account. 12,500,000 subscriptions for each standard topic, 100 for each FIFO topic, and 5
Firehose streams for each topic. 200 filters for each topic. 10 emails a second for each address, which AWS does not raise. See
[the limits](https://docs.aws.amazon.com/general/latest/gr/sns.html).

#### Sandbox test

`tests/sandbox` creates a topic with the key of AWS, then one with a KMS key, every kind of statement, a queue and logs, and a FIFO topic
with an archive. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`.
- The KMS key stays in "Pending deletion" for 7 days. SNS can create the two log groups again after the test, if a message was on its way.
- It sends no message. It does not test Lambda, Firehose, HTTPS, SMS, another account or Region.

## AWS References

- SNS: https://docs.aws.amazon.com/sns/latest/dg/welcome.html
- Keys and AWS services: https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html
- Policies: https://docs.aws.amazon.com/sns/latest/dg/sns-access-policy-use-cases.html
- Another account: https://docs.aws.amazon.com/sns/latest/dg/sns-send-message-to-sqs-cross-account.html
- Another Region: https://docs.aws.amazon.com/sns/latest/dg/sns-cross-region-delivery.html
- Tries and `https_delivery`: https://docs.aws.amazon.com/sns/latest/dg/sns-message-delivery-retries.html
- Dead-letter queues: https://docs.aws.amazon.com/sns/latest/dg/sns-dead-letter-queues.html
- Filters: https://docs.aws.amazon.com/sns/latest/dg/subscription-filter-policy-constraints.html
- FIFO: https://docs.aws.amazon.com/sns/latest/dg/sns-fifo-topics.html
- Archive and replay: https://docs.aws.amazon.com/sns/latest/dg/fifo-message-archiving-replay.html
- Logs: https://docs.aws.amazon.com/sns/latest/dg/sns-topic-attributes.html
- X-Ray: https://docs.aws.amazon.com/xray/latest/devguide/xray-services-sns.html
- Metrics: https://docs.aws.amazon.com/sns/latest/dg/sns-monitoring-using-cloudwatch.html
- End of data protection: https://docs.aws.amazon.com/sns/latest/dg/sns-message-data-protection-availability-change.html
