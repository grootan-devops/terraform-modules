# AWS EventBridge Custom Event Bus Module

Creates one event bus, the subscribers that send its events to queues, functions and other targets, and the event sources that
bring in events of AWS services. It can share the bus with other accounts, or attach subscribers to a bus of another account.

With only the required inputs you get an empty bus, encrypted with your KMS key, that keeps every event for one day. Nobody outside
the account can use it.

> **This is the new bus (API `eventsv2`), not "Custom Event Bus - Classic".** AWS says that new applications should start with it.
> The two do not share rules, ARNs or CLI commands. See [Differences to Classic](#differences-to-classic).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[Your app] -->|PutEvents, PutRawEvents| bus["aws_eventbridgev2_event_bus.this[0]"]
  aws[Events of an AWS service] -->|event_sources| source["AWS::EventsV2::EventSource"] --> bus
  kms[security/kms] -->|kms_key_arn| bus
  share["shared_with, policy_statements"] --> policy["AWS::EventsV2::ResourcePolicy"] --> bus
  bus -->|filters| subscriber["AWS::EventsV2::Subscriber, one for each target"]
  role["module.delivery_role[0]"] --> subscriber
  subscriber -->|target_arn| target[Queue, topic, function, stream, API, bus or AWS API call]
  subscriber -->|dead_letter_queue| dead[Your SQS queue]
  subscriber -->|subscriber_logs| logs[observability/cloudwatch/log-group]
  bus -->|publisher_policy_json| publisher[security/iam/role]
  bus -->|arn| partner[existing_bus in another account]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_eventbridgev2_event_bus.this[0]` | Unless you use `existing_bus` | `application`, `environment`, `name`, `description`, `encryption`, `kms_key_arn`, `retention_in_days` |
| `aws_cloudcontrolapi_resource.resource_policy[0]`, an `AWS::EventsV2::ResourcePolicy` | With one of the two inputs | `shared_with`, `policy_statements` |
| `aws_cloudcontrolapi_resource.event_source["<label>"]`, an `AWS::EventsV2::EventSource` | One for each entry | `event_sources` |
| `aws_cloudcontrolapi_resource.subscriber["<label>"]`, an `AWS::EventsV2::Subscriber` | One for each entry | `subscribers` |
| `terraform_data.bus`, `terraform_data.subscriber["<label>"]` | Always, and one for each subscriber | Nothing in AWS. They make Terraform replace a subscriber when AWS cannot change it |
| `module.delivery_role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | With subscribers, unless you set `role` | `target_kms_key_arns`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.log_group[0]` ([`log-group`](../../../observability/cloudwatch/log-group/README.md)) and `module.log_export[0]` ([`export`](../../../observability/cloudwatch/export/README.md)) | With `subscriber_logs.create` | `subscriber_logs` |
| `module.alarms` ([`alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

The Terraform provider has a resource only for the bus. The other three go through Cloud Control, which uses the CloudFormation types.
All three can be created, read, changed and deleted there.

The subscribers wait for the whole role (`depends_on`), so that the first event already finds its rights.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Send events from an app of this account | `publisher_policy_json` on its role, and the whole `arn` in its settings |
| An event in several targets | One subscriber for each target |
| Events of AWS, such as a new file in S3 | `event_sources`. For S3, EventBridge must also be on in the bucket |
| Teams in other accounts | `shared_with`, and there this module with `existing_bus` |
| Events in the order they came | `fifo = true`, and `EventGroupId` in each event that you publish |
| Read old events again | A new subscriber with `replay` |
| A short stop of a consumer | `paused = true`. Events wait on the bus, but only as long as `retention_in_days` |
| Rules on events that AWS sends by itself, such as alerts | [`eventbridge/rules`](../rules/README.md). They run on the `default` bus of Classic |
| One queue or stream to one target, without a bus | [`eventbridge/pipe`](../pipe/README.md) |

**The dead-letter queue of an event source is not like that of a subscriber.** For `subscribers` the role sends the failed events. For
`event_sources` EventBridge itself sends them, so the queue must allow it. Without this, failed events are lost and nothing tells you:

| On | Allow `events.amazonaws.com` | With |
| --- | --- | --- |
| The queue, from `integration/sqs` | `sqs:SendMessage` | `producers = { sources = "arn:aws:events:<region>:<account>:rule/*" }`. AWS chooses the name of the rule, so it needs the `*` |
| Your key of the queue | `kms:Decrypt`, `kms:GenerateDataKey` | `aws:SourceAccount`, as `failed-uploads` in the [complete example](#complete-production-example) |

#### Differences to Classic

| | This bus | Classic (`aws_cloudwatch_event_bus`) |
| --- | --- | --- |
| **Retries, by default** | **5 attempts in 5 minutes.** Then the event goes to the dead-letter queue, or is lost | 185 attempts in 24 hours |
| **Lambda and Step Functions get** | **A JSON array with up to 10 events**, also for one event. With `batch_size = 1` a single event | One event for each call |
| Targets | One for each subscriber | Up to five for each rule |
| Keeps events | Always, 1 to 365 days | Only with an archive |
| Order | Yes, with `fifo` | No |
| Other accounts | They make their own subscribers | The owner writes rules, or sends events to their bus |
| `wildcard` in a filter | No | Yes |
| ARN | Ends in 25 characters of AWS. You cannot build it from the name | Name only |

- For the old behaviour set `retry = { max_attempts = 185, max_age_seconds = 86400 }` and `batch_size = 1`.
- Both can run side by side. A Classic rule can send to this bus in the same Region, and a subscriber can send to a Classic bus.
- The role of such a rule needs `events:PutEvents` and `events:PutRawEvents` on this bus, and `kms:Decrypt` on its key. In
  [`eventbridge/rules`](../rules/README.md) use the target type `event-bus`, with the key of this bus in its `kms_key_arn`.
- The CLI is `aws eventsv2`, but IAM actions start with `events:`. A policy with `eventsv2:` gives no rights.

#### Subscribers

| Field | Meaning |
| --- | --- |
| `target_arn` | The one target, always in the account of the subscriber |
| `filters` | `{ data, metadata, system_metadata }`, each a JSON event pattern. All must match. Without filters every event goes to the target |
| `transform` | `RAW` sends the event as it is, `WITH_METADATA` adds the metadata, and `{% ... %}` is one [JSONata](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-transform.html) expression |
| `batch_size`, `batch_window_seconds` | How many events go in one call, and how long to wait for them |
| `fifo` | Events of one group stay in order. **A failed call then stops all groups** until its retries end |
| `replay` | `{}` starts at the oldest event. `{ from, until }` are seconds since 1970, such as `date -u +%s`. Without `until` it goes on with new events |
| `retry` | `{ max_attempts, max_age_seconds }`: 0 to 185, and 60 to 86400 |
| `dead_letter_queue` | `{ arn }` of an SQS queue. It gets a record of each lost event: its ID and the error, not the event itself. For `fifo` use a FIFO queue |
| `paused` | Stops the delivery, and goes on later with the events that waited |

What each target takes:

| Target | Own fields | Right of the role | `batch_size`: default, at most |
| --- | --- | --- | --- |
| SQS queue | `message_attributes`; for FIFO `message_group_id`, `message_deduplication_id` | `sqs:SendMessage` | 10, 10 |
| SNS topic | The same | `sns:Publish` | 10, 10 |
| Lambda function | `wait_for_result`, `timeout_seconds` | `lambda:InvokeFunction` | 10, 100 |
| Step Functions | `wait_for_result` (only Express), `timeout_seconds` | `states:StartExecution`, or `states:StartSyncExecution` | 10, 100 |
| Kinesis stream | `partition_key`, needed | `kinesis:PutRecords` | 500, 500 |
| Firehose stream | None | `firehose:PutRecordBatch` | 500, 500 |
| API Gateway | `http`, `timeout_seconds` | `execute-api:Invoke` | 1, 1 |
| API destination | `http` | `events:InvokeApiDestination` | 1, 1 |
| Another bus like this | None | `events:PutEvents`, `events:PutRawEvents` | 100, 100 |
| Classic bus | None | `events:PutEvents` | 10, 10 |
| Any other AWS API, such as `arn:aws:events:::aws-sdk:ecs:runTask` | `api_call`, `timeout_seconds` | What you write in `api_call.permissions` | 1, 1 |

- With `PutEvents` your fields are under `detail`, in filters (`{ detail = {...} }`) and in expressions (`$events.Data.detail`). With
  `PutRawEvents` they are not. **A filter for the wrong shape gives no error. It matches nothing.**
- `wait_for_result = false` only hands the event over: an error in the function does not count as a failed delivery.
- To trust that an event is from AWS, filter on `aws:Source` in `system_metadata`. Every publisher can write `source` in `data`.
- In Terraform write a space after `{%`. `%{` starts a template in Terraform.
- Do not put secrets in `http.headers`. They are in the state. Use an API destination with its connection.
- The user guide allows up to 500 events for API calls, the CloudFormation type only 1. The module takes 1.

#### Share the bus

Two ways, and both also need IAM rights in the other account. AWS recommends RAM; `shared_with` needs no second module.

| | `shared_with` | AWS RAM with [`security/ram`](../../../security/ram/README.md) |
| --- | --- | --- |
| How | Writes the policy of the bus | `resource_arns = [module.<bus>.arn]` and a permission such as `AWSRAMEventBridgeEventBusV2SubscribeOnly` |
| Who | Accounts, or the whole organization | Accounts, organizational units, the organization |

- `publish` allows `PutEvents` and `PutRawEvents`, `subscribe` to create and change subscribers, `event_sources` the same for event
  sources. All three can read the settings of the bus.
- `policy_statements` adds a Deny or conditions, such as the [condition on a tenant](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-access-actions.html).
- **Taking a share away does not stop a subscriber that exists.** Stop it for good with
  `aws eventsv2 revoke-resource`. This cannot be undone.
- With `customer_key` the key policy must also allow the other account, see [Key policy](#key-policy).

#### Key policy

A key policy for `customer_key`, as in the [complete example](#complete-production-example):

| Who | Actions | Condition |
| --- | --- | --- |
| `events.amazonaws.com` | `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:ReEncryptFrom`, `kms:ReEncryptTo` | `aws:SourceAccount`, and `kms:EncryptionContext:aws:events:event-busv2:arn` like `arn:aws:events:<region>:<account>:event-busv2/<name>/*` |
| Publishers and owners of subscribers in other accounts | `kms:Decrypt` | `kms:ViaService` is `events.<region>.amazonaws.com`, and the same bus |
| Publishers of this account, and the role of a Classic rule that sends here | `kms:Decrypt` in their IAM policy: `publisher_policy_json`, or `kms_key_arn` of the target in `eventbridge/rules` | A key of `security/kms` needs no statement for them |
| The role that runs Terraform | The five actions and `kms:DescribeKey` | |
| `logs.<region>.amazonaws.com`, with `subscriber_logs` | See [`log-group`](../../../observability/cloudwatch/log-group/README.md) | |

- Without the first statement the bus ends in `CREATE_FAILED`.
- Encrypted targets: put their keys in `target_kms_key_arns`, so that the role may use them.
- If the key is off for longer than the retention, events are lost. If it is deleted, no event on the bus can be read again.
- One AWS page wants `kms:Decrypt` for publishers, another all five actions. `publisher_policy_json` has `kms:Decrypt`. Not confirmed.

#### Webhooks

An event source can also receive HTTPS calls from outside. **This module does not offer it.** AWS makes a secret in your account for it,
and the URL, which AWS treats like a password, would be in the Terraform state. Create it by hand:

```bash
aws eventsv2 create-event-source --name <name> --event-bus-arn <arn> --configuration file://webhook.json
```

What goes in the file and which role it needs: [Webhook Events](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-webhook-sources.html).
Delete it by hand before you destroy the bus.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `shared_with`. The other account calls this module with `existing_bus = { arn }`, or publishes with its own IAM rights |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region. **Not in every Region**, see below |
| Copy it to other Regions | AWS has no copy of a bus. A subscriber can send events to a bus of the same account in another Region |

On 2026-12-24 this bus did not exist in: Northern California, Cape Town, Taipei, Seoul, Osaka, Hyderabad, Jakarta, Melbourne, Canada
Central, Calgary, Zurich, Milan, Paris, Tel Aviv, UAE, Bahrain, Mexico, São Paulo, China and GovCloud. See
[the list](https://docs.aws.amazon.com/eventbridge/latest/userguide/feature-availability.html).

With `existing_bus`, `encryption` is only for the log group. The owner decides how the bus is encrypted, so take `aws_key` when you
need no key of your own.

#### Argument coverage

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_eventbridgev2_event_bus` | `name` | `application`, `environment`, `name` |
| | `description`, `tags` | Same name |
| | `encryption_configuration` | `encryption`, `kms_key_arn` |
| | `storage_configuration` | `retention_in_days` |
| | `timeouts` | Not used: 10 minutes |
| `AWS::EventsV2::Subscriber` | `Name`, `EventBusArn`, `Tags` | The name and the label, the bus, `tags` |
| | `InvokeConfiguration` | `target_arn`, `role`, and the fields of the target |
| | `FilterConfiguration`, `Transformer`, `BatchConfiguration`, `RetryPolicy`, `OnFailureConfiguration` | `filters`, `transform`, `batch_size`, `batch_window_seconds`, `retry`, `dead_letter_queue` |
| | `Type`, `State`, `StartingPosition`, `PointInTimeConfiguration` | `fifo`, `paused`, `replay` |
| | `LogConfiguration`, `Description` | `subscriber_logs`, `description` |
| | `ResumePosition` | Not used: a paused subscriber goes on where it stopped |
| `AWS::EventsV2::EventSource` | `Name`, `EventBusArn`, `Description`, `Tags` | The name and the label, the bus, `description`, `tags` |
| | `Configuration.AwsServiceEventsConfiguration` | `service`, `pattern`, `dead_letter_queue` |
| | `PartnerEventsConfiguration`, `WebhookEventsConfiguration` | Not used, see [Not covered](#not-covered) |
| `AWS::EventsV2::ResourcePolicy` | `PolicyDocument` | `shared_with`, `policy_statements` |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Webhook event sources | A secret in the account, and the URL in the state. See [Webhooks](#webhooks) |
| Events of SaaS partners | The partner must offer the source first, and AWS then makes a hidden Classic bus with its own key policy |
| Amazon MSK as a target | Rarely needed. It wants a policy on the cluster and a paid private connection |
| `DelaySeconds`, `Subject`, `MessageStructure`, `ExplicitHashKey`, `TenantId`, `DurableExecutionName`, trace headers, metadata for another bus | Rarely needed. Use `transform`, or an API call with `api_call` |
| Binary and number attributes of messages | `message_attributes` are text |

#### What this module cannot set

The Terraform provider has no resource for these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Stop a subscriber or event source of another account | `aws eventsv2 revoke-resource` | Cannot be undone. Add a Deny in `policy_statements`, so that it does not come back |
| Resume a paused subscriber without the events that waited | `aws eventsv2 update-subscriber --state RUNNING --resume-position LATEST` | Then set `paused = false` |

#### What Terraform does not show

- **Changes by hand to a subscriber, an event source or the policy.** Cloud Control does not compare them with your code, so the plan
  is empty. Look with `aws eventsv2 describe-subscriber`. The bus itself is compared.
- A subscriber that the owner of the bus revoked.
- That a target or role does not exist. AWS looks only at the first delivery.
- The managed rule on your default Classic bus that AWS makes for each event source.

### Security & Compliance Guardrails

- **Never public.** `*` needs a condition on your organization or on accounts, and AWS refuses a public policy too.
- **The role can only reach the targets, the dead-letter queues and the keys that you name.**
- AWS does not document `aws:SourceArn` for the role of a subscriber, so the trust policy has no such condition. Who may use the role is
  decided by `iam:PassRole`.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **Provider `default_tags` reach only the bus and the role.** Cloud Control has no argument for tags. Use `tags`.
- The names, `EventGroupId` and tags are not encrypted with your key. Never write a secret there.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. AWS does not delete a bus with subscribers of others, but Terraform first deletes its own |
| Backup and recovery | Events stay for `retention_in_days`, 1 day by default, and `replay` reads them again. AWS Backup does not support it |
| KMS encryption | Your key by default, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | EventBridge has only HTTPS |
| Logs | `subscriber_logs`, off by default, 3 days, with the key of the module. CloudTrail records changes of the settings |
| Alarms and alerts | `alarms`, off by default. Five have a default threshold, `backlog_age` needs yours |
| IAM | One role for the delivery, only for the targets. `role`, `managed_policy_arns` and `permissions_boundary_arn` change it |
| Public access | Never |
| High availability | A Regional service in several zones, managed by AWS |
| Secrets | None. Webhooks are left out because of their secret |
| Cost | You pay for events, deliveries, and stored events. No fixed price for an empty bus. See [prices](https://aws.amazon.com/eventbridge/pricing/) |

#### Alarms

Off by default. With `create = true` all exist except `<label>_backlog_age`.

| Key | Fires when | Default |
| --- | --- | --- |
| `publish_throttled` | AWS slows down publishers | More than 0 in 5 minutes |
| `publish_failed` | Single events in accepted calls were refused | More than 0 |
| `<label>_dropped` | Events are lost, because there is no dead-letter queue | More than 0 |
| `<label>_dead_letters` | Events went to the dead-letter queue | More than 0 |
| `<label>_dead_letters_failed` | Not even the dead-letter queue took them | More than 0 |
| `<label>_backlog_age` | The oldest event waits too long, in milliseconds | Only with a value in `thresholds` |

The AWS page uses the name as the dimension for the metrics of publishing, and the name with the ID for subscribers. The first one is
not confirmed: look at the two `publish_` alarms once after the first events.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. The settings of the subscribers, event
sources and policy in the unit tests match the CloudFormation schemas of 2026-12-23. On 2026-12-24 none of the arguments in use was
deprecated.

The role that runs Terraform needs `cloudformation:DescribeType`, `CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource` and
`GetResourceRequestStatus`, the `events:` actions, `iam:PassRole` for the delivery role, and with logs
`events:AllowVendedLogDeliveryForResource`.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_bus" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
}
```

### Complete Production Example

1. `orders_bus` uses every input except `existing_bus` and `role`. Six subscribers show a queue, a FIFO queue, a function, a stream, an
   API destination and an ECS task.
2. `publisher_role` is for the app that sends events.
3. `partner_subscribers` runs in the other account, on the same bus, with its own role.

The FIFO queues, the function, the stream, the API destination, the ECS task, the roles and the two policies must exist. The bucket must
send its events to EventBridge. All IDs are placeholders. Only `billing` writes a log.

These cannot be combined: `existing_bus` with the settings of the bus, `role` with `managed_policy_arns`, `permissions_boundary_arn`,
`target_kms_key_arns` or `api_call.permissions`, and `kms_key_arn` with `encryption = "aws_key"`.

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
  region = local.region

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-bus-alarms"
  bus_context     = "arn:aws:events:${local.region}:${local.account_id}:event-busv2/shop-prod-orders/*"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"

  key_policy_statements = {
    event-bus = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = [local.bus_context] },
      ]
    }

    partner-uses-bus = {
      principals = { AWS = ["arn:aws:iam::${local.partner_account}:root"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["events.${local.region}.amazonaws.com"] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = [local.bus_context] },
      ]
    }

    failed-uploads = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    logs = {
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

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "bus-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "billing_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "billing"
  kms_key_arn = module.kms.arn
}

module "undelivered_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "undelivered-events"
  kms_key_arn = module.kms.arn
  producers   = { uploads = "arn:aws:events:${local.region}:${local.account_id}:rule/*" }
}

module "orders_bus" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "orders"
  description       = "Events of orders, for all teams."
  tags              = { Team = "orders" }
  encryption        = "customer_key"
  kms_key_arn       = module.kms.arn
  retention_in_days = 7

  shared_with = {
    partner      = { principal = local.partner_account, access = ["subscribe"] }
    organization = { principal = "o-a1b2c3d4e5", access = ["publish"] }
  }

  policy_statements = {
    PartnerMustNameTenant = {
      effect     = "Deny"
      actions    = ["events:CreateSubscriber", "events:UpdateSubscriber"]
      principals = ["arn:aws:iam::${local.partner_account}:root"]
      conditions = [{ test = "Null", variable = "events:Metadata/tenant", values = ["true"] }]
    }
  }

  event_sources = {
    uploads = {
      service           = "aws.s3"
      description       = "New invoices in the bucket."
      pattern           = jsonencode({ detail-type = ["Object Created"], detail = { bucket = { name = ["shop-prod-invoices"] } } })
      dead_letter_queue = { arn = module.undelivered_queue.ready_arn }
    }
  }

  subscribers = {
    billing = {
      target_arn           = module.billing_queue.arn
      description          = "Orders over 500 for the billing team."
      dead_letter_queue    = { arn = module.undelivered_queue.arn }
      transform            = "{% { \"order\": $events.Data.detail.orderId, \"total\": $events.Data.detail.total } %}"
      message_attributes   = { source = "{% $events.SystemMetadata.\"aws:Source\" %}" }
      batch_size           = 10
      batch_window_seconds = 5
      retry                = { max_attempts = 185, max_age_seconds = 86400 }

      filters = {
        data            = jsonencode({ detail = { total = [{ numeric = [">", 500] }] } })
        system_metadata = jsonencode({ "aws:Source" = ["com.example.orders"] })
      }
    }

    ledger = {
      target_arn               = "arn:aws:sqs:${local.region}:${local.account_id}:shop-prod-ledger.fifo"
      dead_letter_queue        = { arn = "arn:aws:sqs:${local.region}:${local.account_id}:shop-prod-ledger-failed.fifo" }
      fifo                     = true
      message_group_id         = "{% $events.SystemMetadata.EventGroupId %}"
      message_deduplication_id = "{% $events.SystemMetadata.\"aws:EventId\" %}"
      replay                   = {}
    }

    invoices = {
      target_arn        = "arn:aws:lambda:${local.region}:${local.account_id}:function:read-invoice:live"
      dead_letter_queue = { arn = module.undelivered_queue.arn }
      wait_for_result   = true
      timeout_seconds   = 30
      batch_size        = 1
      filters           = { system_metadata = jsonencode({ "aws:Source" = ["aws.s3"] }) }
    }

    analytics = {
      target_arn    = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-prod-analytics"
      partition_key = "{% $events.SystemMetadata.\"aws:EventId\" %}"
      transform     = "WITH_METADATA"
      paused        = true
    }

    carrier = {
      target_arn        = "arn:aws:events:${local.region}:${local.account_id}:api-destination/carrier/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      dead_letter_queue = { arn = module.undelivered_queue.arn }

      http = {
        path_values = ["shipments"]
        headers     = { X-Source = "shop" }
        query       = { mode = "async" }
      }
    }

    report = {
      target_arn        = "arn:aws:events:::aws-sdk:ecs:runTask"
      dead_letter_queue = { arn = module.undelivered_queue.arn }

      api_call = {
        input = jsonencode({
          Cluster              = "shop-prod"
          TaskDefinition       = "shop-prod-report"
          LaunchType           = "FARGATE"
          NetworkConfiguration = { AwsvpcConfiguration = { Subnets = ["subnet-0a1b2c3d4e5f60718"] } }
        })

        permissions = {
          run = {
            actions   = ["ecs:RunTask"]
            resources = ["arn:aws:ecs:${local.region}:${local.account_id}:task-definition/shop-prod-report:*"]
          }

          pass-role = {
            actions   = ["iam:PassRole"]
            resources = ["arn:aws:iam::${local.account_id}:role/shop-prod-report-task"]
          }
        }
      }
    }
  }

  target_kms_key_arns      = { queues = module.kms.arn }
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/read-schemas"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  subscriber_logs = {
    create            = true
    level             = "INFO"
    include_payload   = "ON_ERROR_ONLY"
    disabled          = ["analytics", "carrier", "invoices", "ledger", "report"]
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["analytics_dropped"]
    thresholds    = { ledger_backlog_age = 600000, billing_dead_letters = 5 }
  }
}

module "publisher_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "checkout"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    publish-orders = { json = module.orders_bus.publisher_policy_json }
  }
}

module "partner_subscribers" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"
  providers = { aws = aws.partner }

  application  = "partner"
  environment  = "prod"
  name         = "shop-orders"
  existing_bus = { arn = module.orders_bus.arn }
  encryption   = "aws_key"
  role         = { arn = "arn:aws:iam::${local.partner_account}:role/deliver-events" }

  subscribers = {
    orders = {
      target_arn        = "arn:aws:sqs:${local.region}:${local.partner_account}:orders"
      dead_letter_queue = { arn = "arn:aws:sqs:${local.region}:${local.partner_account}:orders-failed" }
      filters           = { metadata = jsonencode({ tenant = ["partner"] }) }
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`. **A change replaces the bus** | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. **A change replaces the bus** | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 90 characters. **A change replaces the bus** | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `description` | What the bus is for, at most 512 characters | `string` | `null` | No |
| `existing_bus` | `{ arn }` of a bus that exists, such as one of another account. The module then creates no bus | `object({...})` | `null` | No |
| `retention_in_days` | Days that the bus keeps every event, 1 to 365. `null` is 1 day | `number` | `null` | No |
| `encryption` | `customer_key` or `aws_key`, for the bus and the log group | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `shared_with` | Label to `{ principal, access }`: an account or organization ID, and `publish`, `subscribe`, `event_sources`. See [Share the bus](#share-the-bus) | `map(object({...}))` | `{}` | No |
| `policy_statements` | Sid to `{ effect = "Allow", actions, principals, conditions = [{ test, variable, values }] }` | `map(object({...}))` | `{}` | No |
| `event_sources` | Label to `{ service, pattern, description, dead_letter_queue }`. The pattern has no `source`, `account` and `region` | `map(object({...}))` | `{}` | No |
| `subscribers` | Label to the target and its settings, see [Subscribers](#subscribers) | `map(object({...}))` | `{}` | No |
| `target_kms_key_arns` | Label to the ARN of a key of encrypted targets and dead-letter queues | `map(string)` | `{}` | No |
| `role` | `{ arn }` of your own role for the delivery. It must trust `events.amazonaws.com` | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Policy that limits the role of the module | `string` | `null` | No |
| `subscriber_logs` | `{ create = false, level = "ERROR", include_payload = "ON_ERROR_ONLY", disabled = [], retention_in_days = 3 }`. **The log has the content of failed events, and with `FULL` of all** | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The ARN again: AWS uses it as the ID | No |
| `arn` | Whole ARN of the bus, for publishers, `existing_bus` and `security/ram` | No |
| `publisher_policy_json` | Rights to publish and to use the key. For `inline_policies` of `security/iam/role`. With `existing_bus` without the key | No |
| `role_arn` | Role of the delivery, for the key policy of an encrypted target. `null` without subscribers and `role` | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | **A new bus with a new ARN. All events on the old one are lost**, and the subscribers are made again. It fails while another account has a subscriber |
| `target_arn`, `fifo`, `replay` of a subscriber, or its label | **The subscriber is deleted, then made again.** It starts at new events, so those in between are missed. Set `replay = { from = <before the change> }`, or add a second one first and accept doubles |
| An ARN of a target that is not known at plan | Also replaces the subscriber, because Terraform cannot see if it changed |
| Other fields of a subscriber | In place. The filters can change 24 times in 24 hours |
| `kms_key_arn`, `encryption` | In place. Keep the old key on until the apply is done |
| A lower `retention_in_days` | Older events are gone |
| `event_sources`, `shared_with`, `policy_statements` | In place, or removed. Existing subscribers of others stay |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ConcurrentModificationException` | AWS creates or deletes only one subscriber of a bus at a time, and Terraform starts several | Apply again, or use `terraform apply -parallelism=1`. If Cloud Control tries again by itself is not confirmed |
| `CREATE_FAILED` | EventBridge cannot use your key | Fix the [key policy](#key-policy), and apply again |
| No event arrives, without an error | The filter is for the wrong shape, or the event is older than the subscriber | Look at `FilterEvaluated` and `FilterMatched` in `AWS/EventsV2`, and turn on `subscriber_logs` with `INFO` |
| `ACCESS_DENIED` in the dead-letter queue | The role may not use the target or its key | `target_kms_key_arns`, and the policy of the target |
| The bus does not delete | Another account has a subscriber or event source, or you made a webhook by hand | Delete or revoke it |
| Type `AWS::EventsV2::...` not found | The Region does not have this bus | See [Accounts and Regions](#accounts-and-regions) |

#### Quotas

5 buses for each account and Region, 200 event sources, 10,000 subscribers for each bus and 20,480 bytes for its policy can be raised.
500,000 events a second for each bus, and 1 MB for each call are fixed. See
[the quotas](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-quota.html).

#### Sandbox test

`tests/sandbox` creates a bus with the key of AWS, then one with your key, a policy, an event source, two subscribers, logs and alarms.
It then removes most of it and pauses a subscriber. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. A helper makes a KMS key and two queues.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not send events, and does not test another account.

## AWS References

- Custom Event Bus: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-what-is.html
- Move from Classic: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-migrate.html
- Subscribers: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-subscribers.html
- Filters: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-filtering.html
- Targets: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-targets.html
- Retries: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-retry.html
- Event sources: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-event-sources.html
- Other accounts: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-sharing.html
- Encryption: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-encryption.html
- Metrics and logs: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-observability.html
- CloudFormation types: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-custom-bus-cloudformation.html
