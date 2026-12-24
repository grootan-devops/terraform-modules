# AWS SQS Module

Creates one queue and its own dead-letter queue, and decides who may send and receive. The same module makes a dead-letter queue on
its own, for EventBridge, SNS, Lambda or several other queues.

With only the required inputs you get a standard queue with long polling that keeps messages for 4 days, and the queue `<name>-dlq`
that keeps failed messages for 14 days. Both use your KMS key and refuse calls without TLS. No other account has access.

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| queue[aws_sqs_queue.this]
  senders[SNS, S3, EventBridge, roles] -->|send| queue
  access["producers, consumers, policy_statements"] --> policy[aws_sqs_queue_policy.this] --> queue
  queue -->|max_receive_count failed| dlq["aws_sqs_queue.dlq[0]"]
  queue -->|dead_letter_queue.existing| own[A dead-letter queue of yours]
  others[Other queues] -->|redrive_sources| queue
  queue -->|consumer_policy_json, producer_policy_json| role[security/iam/role]
  queue -->|ready_arn| services[S3 notification, SNS subscription]
  queue -->|arn| rules[integration/eventbridge/rules]
  queue --> alarms[module.alarms] --> sns[Your SNS topic]
  dlq --> alarms
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_sqs_queue.this` | Always | `application`, `environment`, `name`, `fifo` and the settings of the queue |
| `aws_sqs_queue_policy.this` | Always | `producers`, `consumers`, `policy_statements`. It always refuses calls without TLS |
| `aws_sqs_queue_redrive_allow_policy.this` | Always | `redrive_sources` |
| `aws_sqs_queue.dlq[0]`, with its policy and redrive allow policy | By default | `dead_letter_queue` |
| `aws_sqs_queue_redrive_policy.this[0]` | With a dead-letter queue | `dead_letter_queue` |
| `module.alarms` | With `create = true` | `alarms` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| A queue for a worker | Only the required inputs |
| Messages in a fixed order, each only once | `fifo = true` |
| One customer must not block the others | Nothing here, see [Fair queues](#fair-queues) |
| An SNS topic, S3 bucket or EventBridge rule that sends | `producers` with its ARN. As the target give `ready_arn` to SNS and S3, and `arn` to EventBridge |
| A role of this account that sends or receives | `producer_policy_json` or `consumer_policy_json` on the role. No input is needed |
| A role or account outside | `producers` or `consumers` |
| Lambda, Scheduler, Pipes, Step Functions or API Gateway that sends | They send with a role: `producer_policy_json` on it |
| Your organization, another AWS service, or a Deny | `policy_statements` |
| A dead-letter queue for something else | See [A dead-letter queue on its own](#a-dead-letter-queue-on-its-own) |

#### Dead-letter queue

A message that was received `max_receive_count` times and not deleted moves to the dead-letter queue.

| You want | `dead_letter_queue` |
| --- | --- |
| An own one, `<name>-dlq` | Leave it out. `max_receive_count` is 5 and `message_retention_seconds` 14 days |
| One that you already have | `{ existing = { arn = module.failed.ready_arn } }`, and this queue in its `redrive_sources` |
| None. A message is then tried until its retention ends | `{ create = false }` |

- The own one has the same type, key, size limit and visibility timeout as the queue.
- **Move messages back** after you fixed the error: "Start DLQ redrive" in the console, or

  ```bash
  aws sqs start-message-move-task --source-arn <dead_letter_arn>
  ```

- **The age counts from the first send** in a standard queue. A message that waited 4 days stays only 10 more days here. In a FIFO queue
  the time starts again.
- Do not use one with FIFO when the exact order matters more than the next message.

#### A dead-letter queue on its own

Call the module with `dead_letter_queue = { create = false }` and `message_retention_seconds = 1209600`. Then say who may use it:

| For | Set | Give to the other side |
| --- | --- | --- |
| An EventBridge rule or event bus | `producers` with the ARN of the rule or bus | `dead_letter_queue = { arn = module.failed.arn }`. Not `ready_arn`, see [Which ARN](#which-arn) |
| An SNS subscription | `producers` with the ARN of the topic | `ready_arn` as the dead-letter queue of the subscription |
| A Lambda function, a schedule or a pipe | Nothing | `producer_policy_json` on its role, and `arn` |
| Up to 10 queues | `redrive_sources` with their ARNs | `dead_letter_queue = { existing = { arn = ... } }` |
| All queues of the account and Region | `redrive_sources = { all = "*" }` | The same |

- Set the alarm `backlog = 1`, so that the first message is reported.
- Only messages of other **queues** can be moved back with a redrive. For Lambda and SNS read them with a script.
- EventBridge, SNS subscriptions to standard topics, Lambda and Scheduler want a standard queue here, not FIFO.
- Without `redrive_sources` no queue may use this queue as its dead-letter queue. AWS itself allows all queues of the account.

#### FIFO

| You want | Set |
| --- | --- |
| Order inside each message group, up to 300 calls a second | `fifo = true` |
| No deduplication ID from the sender | `content_based_deduplication = true` |
| Look for duplicates only inside a group | `deduplication_scope = "messageGroup"` |
| High throughput | `deduplication_scope = "messageGroup"` and `fifo_throughput_limit = "perMessageGroupId"` |

- Every message needs a `MessageGroupId`. High throughput needs many groups.
- S3 cannot send to a FIFO queue. The plan stops. Use an EventBridge rule.

#### Fair queues

When one customer sends very many messages to a standard queue, SQS can give the messages of the others first. There is no setting:
the sender adds a `MessageGroupId`, such as the customer ID, to each message. It costs no throughput and does not order messages.
CloudWatch then has metrics such as `ApproximateNumberOfNoisyGroups`.

#### Time settings

| Input | Rule |
| --- | --- |
| `visibility_timeout_seconds` | Longer than the work on one message, or it is done twice. Lambda: 6 times the timeout of the function, plus its batch window |
| `dead_letter_queue.max_receive_count` | At least 5 with Lambda |
| `receive_wait_time_seconds` | Keep 20. The read timeout of the client must be longer |
| `message_retention_seconds` | Longer than your longest outage, and shorter than in the dead-letter queue |

#### Who can use the queue

| Who | On the queue | On your KMS key |
| --- | --- | --- |
| Role of this account that receives | `consumer_policy_json` | In the same policy |
| Role of this account that sends | `producer_policy_json` | In the same policy |
| Another account | `consumers` or `producers`, **and** an IAM policy in that account | `kms:Decrypt`, and to send also `kms:GenerateDataKey`, in the key policy **and** in its IAM policy |
| SNS, S3, EventBridge | `producers` | The statement below |

- `producers` finds the service in the ARN and allows it only with `aws:SourceArn`, for S3 also with the account of the queue. A bucket of
  another account, or a topic in a Region that must be turned on first, needs `policy_statements`: the service is then
  `sns.<region>.amazonaws.com`.
- Names of topics, rules and buses can have `*`, such as `rule/shop-prod-*`.
- **An entry takes no rights away.** Every admin of this account with SQS rights in an IAM policy can still use the queue. To stop
  that, write a Deny in `policy_statements`. A wrong Deny can lock you out.
- Only this account can delete the queue, change it or start a redrive. AWS does not share these actions.
- The policy belongs to this module. What you add by hand is removed.

#### Key policy

With `customer_key` an AWS service that sends needs the key too. In `security/kms`:

```hcl
service_principals = {
  sns = {
    service         = "sns.amazonaws.com"
    actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
    source_accounts = ["111122223333"]
  }
}
```

The same for `s3.amazonaws.com` and `events.amazonaws.com`. Without it the messages are lost, or go to the dead-letter queue of the
sender. Use one key for a queue and its dead-letter queue: who reads failed messages needs `kms:Decrypt` on the key of the source.
A topic that uses the same key needs a statement of its own for `events.amazonaws.com`, only with the encryption context
`aws:sns:topicArn`: AWS does not support `aws:SourceAccount` and `aws:SourceArn` between EventBridge and an encrypted topic.

With `aws_key` nobody needs a right on a key, **but EventBridge cannot send**, also not to a dead-letter queue: AWS does not support it.
The plan stops when `producers` has a rule or bus.

#### Which ARN

| Output | Use it for |
| --- | --- |
| `ready_arn` | **S3 notifications**, because S3 checks the queue policy. Also SNS subscriptions, and `existing` of another queue |
| `arn` | **EventBridge rules**, as target and as dead-letter queue. Also IAM policies, `redrive_sources` and Lambda event sources |

`ready_arn` waits for the queue policy, `arn` does not. In `integration/eventbridge/rules` the rule and its targets are one input: the
policy waits for the rule, and with `ready_arn` the rule waits for the policy. The plan then stops with `Error: Cycle`. With `arn`
it works: EventBridge does not look at the policy when the target is made, and tries again when an event comes too early.

S3 checks the queue when the notification is made. With `arn` this can fail once with `Unable to validate the following destination
configurations`. With `ready_arn` the policy is there first.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `producers`, `consumers` or `policy_statements`, see [Who can use the queue](#who-can-use-the-queue) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Create a queue in each Region and send to both, for example from one SNS topic |

The queue, its dead-letter queue and the key are always in one account and Region.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_sqs_queue` | `name` | `application`, `environment`, `name` |
| | `fifo_queue` | `fifo` |
| | `content_based_deduplication`, `deduplication_scope`, `fifo_throughput_limit` | Same name |
| | `visibility_timeout_seconds`, `message_retention_seconds`, `delay_seconds`, `max_message_size`, `receive_wait_time_seconds` | Same name |
| | `kms_master_key_id`, `kms_data_key_reuse_period_seconds` | `kms_key_arn`, same name |
| | `sqs_managed_sse_enabled` | `encryption = "aws_key"` |
| | `tags` | `tags` plus the governance tags |
| | `policy`, `redrive_policy`, `redrive_allow_policy`, `name_prefix`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_sqs_queue_policy` | `policy` | `producers`, `consumers`, `policy_statements` |
| `aws_sqs_queue_redrive_policy` | `redrive_policy` | `dead_letter_queue` |
| `aws_sqs_queue_redrive_allow_policy` | `redrive_allow_policy` | `redrive_sources` |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `policy`, `redrive_policy`, `redrive_allow_policy` on the queue | The provider recommends the separate resources, which this module uses |
| `name_prefix` | Names are fixed |
| `timeouts` | The 3 minutes of the provider are enough |
| A queue without encryption (`sqs_managed_sse_enabled = false`) | `aws_key` has no KMS cost and needs no rights, so nothing is gained |
| The key `alias/aws/sqs` | AWS services cannot send to it, and nobody can change its key policy. Use `aws_key` or your key |
| Subscriptions, S3 notifications, Lambda event sources | They belong to the module of the other side |

#### What Terraform does not show

- The messages and their number. Look in the console or in CloudWatch.
- A running redrive: `aws sqs list-message-move-tasks --source-arn <dead_letter_arn>`.

### Security & Compliance Guardrails

- **Never public.** `*` needs the exact ID of your organization or account, or a path in your organization.
  SQS also refuses calls without a login on an encrypted queue.
- **Only TLS.** Both queues refuse every call without it.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **Only the body is encrypted.** Never write a secret in the name, tags or message attributes.
- **An AWS service is allowed only with a source,** also in `policy_statements`: a value that starts with `*`, or a test with `Not`,
  is refused.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by SQS. A deleted queue and its messages are gone |
| Backup and recovery | Not supported by SQS or AWS Backup. Failed messages stay 14 days in the dead-letter queue and can be moved back |
| KMS encryption | Your key by default, for both queues. `aws_key` as a choice |
| Encryption in transit | Only TLS, by the policy of both queues |
| Logs | SQS has none. CloudTrail records changes, and each message call only as a paid data event |
| Alarms and alerts | `alarms`, off by default. SQS sends no events to EventBridge about the state of a queue |
| IAM | No role. Both policy outputs name only this queue and its key |
| Public access | Never |
| High availability | More than one zone, managed by AWS |
| Secrets | None |
| Cost | No price for an idle queue. You pay for calls and for KMS. Long polling and a longer `kms_data_key_reuse_period_seconds` lower it. See [prices](https://aws.amazon.com/sqs/pricing/) |

#### Alarms

Off by default. `create = true` makes them, `disabled` skips single ones. Each looks at the highest value of 5 minutes.

| Key | Fires when | Default |
| --- | --- | --- |
| `dead_letter_messages` | Messages are in the dead-letter queue of this module | 1 |
| `oldest_message_age` | The oldest message is this old, in seconds. After the retention it is lost | Half of `message_retention_seconds` |
| `backlog` | This many messages wait | Yours, or no alarm |

- A dead-letter queue in `existing` has its alarm in the call that creates it: `thresholds = { backlog = 1 }`.
- A message that fails again and again does not count in `oldest_message_age`. That is what `dead_letter_messages` is for.
- CloudWatch must be allowed by the topic and its key. The complete example shows both.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 SQS was in none of the
AWS lists of retired services, and no argument in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
```

### Complete Production Example

1. `orders` uses almost every input. An SNS topic, an S3 bucket, an EventBridge rule and a partner account send to it.
2. `worker_role` receives orders and sends payments. Both rights come from the outputs.
3. `undelivered` is a dead-letter queue on its own, for the rule and the SNS subscription.
4. `payments` is a FIFO queue with high throughput. `emails` and `receipts` share the dead-letter queue `mail_failed`.
5. `thumbnails` uses the key of AWS.

The roles `checkout` in the partner account and `on-call` must exist before the first apply. All IDs are placeholders. These cannot be
combined: `kms_key_arn` or EventBridge with `aws_key`, FIFO settings or S3 with the wrong type of queue, and an own dead-letter queue with
`existing`.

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

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  organization_id = "o-a1b2c3d4e5"
  region          = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "messages"

  service_principals = {
    for service in ["cloudwatch", "events", "s3", "sns"] : service => {
      service         = "${service}.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    partner-sends = {
      principals = { AWS = ["arn:aws:iam::${local.partner_account}:role/checkout"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "order_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
}

module "invoices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "invoices"
  kms_key_arn = module.kms.arn

  notifications = {
    queues = { new-invoice = { arn = module.orders.ready_arn, prefix = "new/" } }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  tags        = { Team = "orders" }

  encryption                        = "customer_key"
  kms_key_arn                       = module.kms.arn
  kms_data_key_reuse_period_seconds = 3600

  visibility_timeout_seconds = 180
  message_retention_seconds  = 604800
  delay_seconds              = 5
  max_message_size           = 262144
  receive_wait_time_seconds  = 20

  dead_letter_queue = {
    create                    = true
    max_receive_count         = 5
    message_retention_seconds = 1209600
  }

  producers = {
    order-topic = module.order_topic.arn
    invoices    = module.invoices.arn
    new-orders  = module.order_rules.arns["new-order"]
    partner     = "arn:aws:iam::${local.partner_account}:role/checkout"
  }

  consumers = {
    worker = module.worker_role.arn
  }

  policy_statements = {
    OrganizationReadsSettings = {
      actions        = ["sqs:GetQueueAttributes", "sqs:GetQueueUrl"]
      aws_principals = ["*"]
      conditions     = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] }]
    }
    NobodyDeletesAllMessages = {
      effect         = "Deny"
      actions        = ["sqs:PurgeQueue"]
      aws_principals = ["*"]
      conditions     = [{ test = "ArnNotLike", variable = "aws:PrincipalArn", values = ["arn:aws:iam::${local.account_id}:role/on-call"] }]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = []
    thresholds    = { dead_letter_messages = 1, oldest_message_age = 3600, backlog = 1000 }
  }
}

resource "aws_sns_topic_subscription" "orders" {
  topic_arn = module.order_topic.arn
  protocol  = "sqs"
  endpoint  = module.orders.ready_arn

  redrive_policy = jsonencode({ deadLetterTargetArn = module.undelivered.ready_arn })
}

module "order_rules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  rules = {
    new-order = {
      pattern = jsonencode({ source = ["shop.checkout"], "detail-type" = ["Order Created"] })

      targets = {
        orders = {
          type              = "sqs"
          arn               = module.orders.arn
          dead_letter_queue = { arn = module.undelivered.arn }
        }
      }
    }
  }
}

module "worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "order-worker"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    receive-orders = { json = module.orders.consumer_policy_json }
    send-payments  = { json = module.payments.producer_policy_json }
  }
}

module "undelivered" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "undelivered"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }

  producers = {
    new-orders  = module.order_rules.arns["new-order"]
    order-topic = module.order_topic.arn
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["oldest_message_age"]
    thresholds    = { backlog = 1 }
  }
}

module "payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application                 = "shop"
  environment                 = "prod"
  name                        = "payments"
  kms_key_arn                 = module.kms.arn
  fifo                        = true
  content_based_deduplication = true
  deduplication_scope         = "messageGroup"
  fifo_throughput_limit       = "perMessageGroupId"
  dead_letter_queue           = { max_receive_count = 3 }
}

module "emails" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "emails"
  kms_key_arn       = module.kms.arn
  dead_letter_queue = { existing = { arn = module.mail_failed.ready_arn } }
}

module "receipts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "receipts"
  kms_key_arn       = module.kms.arn
  dead_letter_queue = { existing = { arn = module.mail_failed.ready_arn } }
}

module "mail_failed" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "mail-failed"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }
  redrive_sources           = { emails = module.emails.arn, receipts = module.receipts.arn }
}

module "thumbnails" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "thumbnails"
  encryption  = "aws_key"
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name. **A change replaces the queues** | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. **A change replaces the queues** | `string` | **Required** | Yes |
| `name` | Last part of the name. The whole name has at most 71 characters. **A change replaces the queues** | `string` | **Required** | Yes |
| `tags` | More tags, at most 46 | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `kms_data_key_reuse_period_seconds` | How long SQS uses one data key, 60 to 86400. `null` is 300. Only with `customer_key` | `number` | `null` | No |
| `fifo` | FIFO queue. **A change replaces the queues** | `bool` | `false` | No |
| `content_based_deduplication` | Find duplicates by the text of the message. Only with `fifo` | `bool` | `false` | No |
| `deduplication_scope` | `queue` or `messageGroup`. `null` is `queue`. Only with `fifo` | `string` | `null` | No |
| `fifo_throughput_limit` | `perQueue` or `perMessageGroupId`. `null` is `perQueue`. Only with `fifo` | `string` | `null` | No |
| `visibility_timeout_seconds` | How long a received message is hidden, 0 to 43200 | `number` | `30` | No |
| `message_retention_seconds` | How long a message is kept, 60 to 1209600 | `number` | `345600` | No |
| `delay_seconds` | Wait before a new message can be received, 0 to 900 | `number` | `0` | No |
| `max_message_size` | Largest message in bytes, 1024 to 1048576 | `number` | `1048576` | No |
| `receive_wait_time_seconds` | Long polling, 0 to 20 | `number` | `20` | No |
| `dead_letter_queue` | `{ create = true, existing = { arn }, max_receive_count = 5, message_retention_seconds = 1209600 }`, see [Dead-letter queue](#dead-letter-queue) | `object({...})` | `{}` | No |
| `redrive_sources` | Label to the ARN of a queue that may use this one as its dead-letter queue, or one entry with `*` | `map(string)` | `{}` | No |
| `producers` | Label to the ARN of a topic, bucket, rule, event bus, role, user or account (`:root`) that may send | `map(string)` | `{}` | No |
| `consumers` | Label to the ARN of a role, user or account (`:root`) that may receive | `map(string)` | `{}` | No |
| `policy_statements` | Label to `{ effect = "Allow", actions, service_principals, aws_principals, conditions = [{ test, variable, values }] }` | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled, thresholds }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The URL again: AWS uses it as the ID | No |
| `arn` | ARN of the queue, for `integration/eventbridge/rules`, IAM policies, `redrive_sources` and `event_sources` of `compute/lambda` | No |
| `ready_arn` | The same ARN, when the queue policy is set. For `notifications` of `storage/s3/standard` and SNS subscriptions, not for `integration/eventbridge/rules` | No |
| `url` | URL of the queue, for the settings of an app | No |
| `dead_letter_arn` | ARN of the own dead-letter queue, or null. For the policy of a role that reads failed messages | No |
| `dead_letter_url` | URL of the own dead-letter queue, or null | No |
| `consumer_policy_json` | Receives and deletes messages. For `inline_policies` of `security/iam/role` | No |
| `producer_policy_json` | Sends messages. For `inline_policies` of `security/iam/role` | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `fifo` | **New, empty queues.** The old messages are lost. Stop the senders and empty the queue first |
| `dead_letter_queue` to `existing` or `create = false` | **The own dead-letter queue and its messages are deleted.** Move them back first |
| A shorter `message_retention_seconds` | Older messages are deleted, within 15 minutes |
| `kms_key_arn`, `encryption` | In place. Old messages keep the old key: keep it until they are gone |
| Every other setting | In place. AWS needs up to 60 seconds |
| A queue removed from `redrive_sources` | Change its `dead_letter_queue` first |

#### Move from 3.1.0

The queue stays when its name stays the same and is not longer than 71 characters.

| Before | Now |
| --- | --- |
| `queue_arn`, `queue_url` | `arn` or `ready_arn`, `url` |
| `fifo_queue` | `fifo` |
| `create_dlq`, `max_receive_count` | `dead_letter_queue = { create, max_receive_count }`. The default count was 3 and is now 5 |
| `policy`, `allow_eventbridge` | `producers`, `consumers`, `policy_statements` |
| `redrive_policy`, `redrive_allow_policy` | `dead_letter_queue.existing`, `redrive_sources` |
| `max_message_size` 256 KiB, `receive_wait_time_seconds` 0 | The defaults are now 1 MiB and 20 seconds |

- The names are the same, `.fifo` is now added for you, and the dead-letter queue is still `<name>-dlq`.
- Remove `.fifo` from `name` in the same change.
- **Read the plan: it must not destroy or replace `aws_sqs_queue`.** The redrive allow policy is replaced, so plan once more after the
  apply, and apply again if it shows a change.

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `Unable to validate the following destination configurations` | The notification uses `arn`, or S3 has no right on the key | Use `ready_arn`, and see [Key policy](#key-policy) |
| `Error: Cycle` with a rule | The target or dead-letter queue of the rule uses `ready_arn` | Use `arn`, see [Which ARN](#which-arn) |
| Nothing arrives from SNS, S3 or EventBridge | The key does not allow the service | [Key policy](#key-policy) |
| `Invalid value for the parameter Policy` | A role or user in the policy does not exist | Create it first |
| `KMS.AccessDeniedException` for an app | It has no right on the key | Use the policy outputs |
| A message is done twice | The work takes longer than the visibility timeout | Raise `visibility_timeout_seconds`. Standard queues can also deliver twice by design |
| `QueueDeletedRecently` | A queue with this name was deleted less than 60 seconds ago | The provider waits. If it still fails, apply again |
| The redrive policy is refused | The dead-letter queue does not list this queue | Add it to its `redrive_sources`, and use its `ready_arn` |

#### Quotas

The plan checks the limits of the queue policy: 8,192 characters, 20 statements, 50 principals and 10 conditions. The number of queues
and messages is not limited. About 120,000 messages can be in work at once. A FIFO queue takes 300 calls a second for each action, or 2,400
to 70,000 with high throughput, by Region. See [messages](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-messages.html),
[policies](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-policies.html) and
[queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-queues.html).

AWS does not say how it counts a condition with several values. This module counts each condition key once. Not confirmed.

#### Sandbox test

`tests/sandbox` creates a queue with the key of AWS and changes it to a KMS key, with a policy for every kind of producer. S3 then checks the
queue for a notification. It also makes a second queue that uses the first as its dead-letter queue, and a FIFO queue with high
throughput. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It works in every Region of the `aws` partition. The KMS key stays in "Pending deletion" for 7 days.
- A second run within 60 seconds waits, because AWS blocks the names of deleted queues.
- It does not test another account, an organization, or if messages of SNS and EventBridge arrive.

## AWS References

- SQS: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/welcome.html
- Dead-letter queues: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html
- Redrive: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-configure-dead-letter-queue-redrive.html
- Fair queues: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-fair-queues.html
- High throughput: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/high-throughput-fifo.html
- Encryption: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-server-side-encryption.html
- KMS rights: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-key-management.html
- Policies: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-least-privilege-policy.html
- Metrics: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-available-cloudwatch-metrics.html
- Settings and their limits: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/APIReference/API_CreateQueue.html
- S3: https://docs.aws.amazon.com/AmazonS3/latest/userguide/grant-destinations-permissions-to-s3.html
- EventBridge: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-rule-dlq.html
- EventBridge and keys: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-targets.html
- SNS in other Regions: https://docs.aws.amazon.com/sns/latest/dg/sns-cross-region-delivery.html
- Lambda: https://docs.aws.amazon.com/lambda/latest/dg/services-sqs-configure.html
