# AWS SQS Queue Module

Creates one Amazon SQS source queue (standard or FIFO) encrypted with the caller's customer managed
KMS key, attaches a caller-supplied dead-letter queue through a separate redrive policy, writes the
queue policy (TLS-only deny, producer statements, one consumer statement and caller statements),
and outputs an identity policy for consumer roles. The age-of-oldest-message alarm is created
through `observability/cloudwatch/alarm` when alarms are switched on.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
producers (SNS topic, S3 bucket, EventBridge rule, IAM role)
        |  sqs:SendMessage, granted by the queue policy
        v
+---------------------------------------------+      redrive after max_receive_count
| aws_sqs_queue.this  <application>-<env>-<name>[.fifo] | ------------------------------> dead-letter queue
|   encrypted with kms_key_arn                |          (integration/dlq, input ARN)
|   aws_sqs_queue_policy.this                 |
|   aws_sqs_queue_redrive_policy.this         |
+---------------------------------------------+
        |  consumer roles (event_sources) receive, delete, change visibility
        v
consumers (Lambda, ECS) with consumer_policy_json attached by the caller

CloudWatch alarm queue_oldest_message_age (module.alarms, off by default)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_sqs_queue.this` | Owned | Always created. Name `<application>-<environment>-<name>`, plus `.fifo` on a FIFO queue. |
| `aws_sqs_queue_redrive_policy.this` | Owned | Always created. Points at `dead_letter_queue_arn` with `maxReceiveCount = max_receive_count`. |
| `aws_sqs_queue_policy.this` | Owned | Always created, because the TLS-only deny is always present. Authoritative: statements added outside Terraform are removed. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child | One alarm, only when `alarms.create = true`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | The inline key check (standard 03 section 3.3). |
| Dead-letter queue, its redrive allow policy and its alarms | Referenced | Created by `integration/dlq`. This module sees only the ARN. |
| KMS key and key policy | Referenced | Created by the caller with `security/kms`. This module creates no key, alias, grant or key policy. |
| Consumer and producer roles | Referenced | The module attaches nothing to any role. |

Out of scope: SNS subscriptions, S3 notifications, EventBridge targets, Lambda event source
mappings, and the dead-letter queue itself.

### Security & Compliance Guardrails

- **Encryption at rest.** The queue is always encrypted with the customer managed key in
  `kms_key_arn` (`kms_master_key_id`). There is no SQS-managed (`sqs_managed_sse_enabled`), AWS
  owned or AWS managed key fallback. The key must be enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT` and in the caller's account; the module checks this at plan time with
  postconditions on `data.aws_kms_key.this`. The symmetric-only rule comes from the KMS
  service-integration page and is still to be confirmed for SQS in the sandbox.
- **Encryption in transit.** The queue policy always starts with `DenyInsecureTransport`: a deny for
  every principal and `sqs:*` when `aws:SecureTransport` is `false`. It cannot be replaced.
- **Least privilege.** Producers get only `sqs:SendMessage`, scoped with `aws:SourceArn` and
  `aws:SourceAccount` for service principals. Consumer roles get only `sqs:ReceiveMessage`,
  `sqs:DeleteMessage`, `sqs:GetQueueAttributes` and `sqs:ChangeMessageVisibility`. No statement
  except the TLS deny uses `*` as a principal or an action, and `queue_policy_statements` rejects
  `*` principals and wildcard actions (`*`, `sqs:*` or a partial wildcard such as `sqs:Send*`).
- **No public exposure.** A `*` principal is rejected, so the queue cannot be made public through
  this module.
- **Policy version.** Every policy sets `"Version": "2012-10-17"`; a queue policy without it can hang
  create or update (provider docs).
- **No roles, no guardrails.** The module creates no IAM role, so `permissions_boundary_arn` does not
  apply. It adds no SCP, RCP or deny-ban.
- **Secrets.** No input or output is secret. Message bodies are protected by the key only; SSE does
  not encrypt queue metadata or metrics.
- AWS reference: [SQS security best practices](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-security-best-practices.html).

#### Caller key policy statements

The caller adds these to the key policy when it creates the key with `security/kms`. `Resource` is
`"*"` inside a key policy, as in the AWS examples.

| # | Principal | Actions | Conditions | When |
| --- | --- | --- | --- | --- |
| KP1 | Service `sns.amazonaws.com`, `s3.amazonaws.com` or `events.amazonaws.com` (one per producer service) | `kms:GenerateDataKey`, `kms:Decrypt` | `StringEquals aws:SourceAccount` = your account; `ArnEquals aws:SourceArn` = this queue's ARN (the `arn` output), the resource being encrypted | Each `sns`, `s3` or `eventbridge` producer |
| KP2 | Each IAM role producer, as a key user | `kms:GenerateDataKey`, `kms:Decrypt` | None | Each `iam_role` producer |
| KP3 | Each `event_sources` role | `kms:Decrypt` | None | Each consumer role |

Example KP1 statement for an SNS producer:

```json
{
  "Sid": "AllowSnsToEncryptQueueMessages",
  "Effect": "Allow",
  "Principal": { "Service": "sns.amazonaws.com" },
  "Action": ["kms:GenerateDataKey", "kms:Decrypt"],
  "Resource": "*",
  "Condition": {
    "StringEquals": { "aws:SourceAccount": "111122223333" },
    "ArnEquals": { "aws:SourceArn": "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders" }
  }
}
```

- `aws:SourceArn` in a KMS key policy for an encrypted queue is the ARN of the resource being
  encrypted, which is this queue, not the producer
  ([SQS key management](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-key-management.html),
  "Configure AWS KMS permissions with confused deputy protection"). The queue name is
  deterministic, so the caller can build the ARN before the queue exists. The producer ARN belongs
  in the queue policy (the `Producer<key>` statements), not in the key policy. AWS also allows
  `aws:SourceAccount` alone when the ARN is not known. Delivery with this form is checked in
  `tests/sandbox/integration.tftest.hcl` (run `kp1_queue_arn`). No encryption-context condition is
  documented for SQS.
- Where a statement goes: a role in this account uses its role policy (`consumer_policy_json` covers
  `kms:Decrypt`, because the `security/kms` root statement delegates to IAM); a service principal
  needs the key policy; a principal in another account needs both, and `security/kms` supports
  in-account principals only, so cross-account statements are written by hand.
- Changing the key: messages already in the queue stay encrypted under the old key. Keep the old
  key enabled until the queue and the dead-letter queue have drained.
- Use the same key for the queue and its dead-letter queue. With two keys, a dead-letter queue
  consumer needs `kms:Decrypt` on both.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.9.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The module has no `provider` block and no `region` input; the calling stack owns the provider and
the Region. The module needs Terraform `>= 1.9.0`; the test files need Terraform `>= 1.11`, because
they use the run-block `state_key` (added in Terraform 1.11). They were run with Terraform 1.17.3.
`tests/compositions/queue-dlq` is a mock-only composition root (`security/kms`, `integration/dlq`
and this module) that checks the two queues share the key and that their alarm keys are disjoint;
see its README for how to run it.

| Child module | Purpose |
| --- | --- |
| `observability/cloudwatch/alarm` | Creates the `queue_oldest_message_age` alarm. |

## Usage Examples

### Minimal Working Example

```hcl
module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application           = "shop"
  environment           = "dev"
  name                  = "orders"
  kms_key_arn           = module.kms.arn
  dead_letter_queue_arn = module.orders_dlq.arn
}
```

### Complete Production Example

```hcl
module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "orders"
  kms_key_arn           = module.kms.arn
  dead_letter_queue_arn = module.orders_dlq.arn
  max_receive_count     = 5

  queue = {
    visibility_timeout_seconds        = 180
    message_retention_seconds         = 1209600
    max_message_size                  = 1048576
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 300
  }

  producers = {
    orderEvents = module.order_events_topic.arn
    uploads     = "arn:aws:s3:::shop-prod-uploads"
    nightly     = "arn:aws:events:us-east-1:111122223333:rule/shop-prod-nightly"
    api         = "arn:aws:iam::111122223333:role/shop-prod-api"
  }

  event_sources = {
    worker = module.worker.role_arn
  }

  queue_policy_statements = {
    AllowAuditRead = {
      actions = ["sqs:GetQueueAttributes"]
      principals = [
        {
          type        = "AWS"
          identifiers = ["arn:aws:iam::111122223333:role/shop-prod-audit"]
        },
      ]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts_topic.arn
    thresholds = {
      queue_oldest_message_age = 3600
    }
  }

  tags = {
    Team = "orders"
  }
}
```

Attach `module.orders_queue.consumer_policy_json` to the worker role in its own role module. The
dead-letter queue module needs this queue's ARN in its `source_queue_arns`. Runnable copies are in
`examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of the queue name and the `Application` tag. `^[A-Za-z0-9_-]+$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it. | `string` | **Required** | Yes |
| `name` | Queue name part. Same characters as `application`. The rendered name is validated, not truncated: at most 80 characters (standard) or 75 (FIFO, `.fifo` makes 80). | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed key that encrypts the queue. Aliases are rejected. Not nullable. | `string` | **Required** | Yes |
| `dead_letter_queue_arn` | ARN of the dead-letter queue from `integration/dlq`. Same account and Region as the queue; FIFO exactly when `queue.fifo` is true. Not nullable. | `string` | **Required** | Yes |
| `max_receive_count` | Receives before a message moves to the dead-letter queue. Whole number from 1 to 1000. | `number` | `5` | No |
| `queue` | Queue settings. See the `queue` fields table below. | `object({...})` | `{}` | No |
| `producers` | Map of statement key to producer ARN (SNS topic, S3 bucket, EventBridge rule or IAM role). One `Producer<key>` statement each, `sqs:SendMessage` only. | `map(string)` | `{}` | No |
| `event_sources` | Map of key to consumer IAM role ARN. All roles share one `ConsumerRoles` statement. At most 50, and each counts toward the 50 principals of the whole queue policy. | `map(string)` | `{}` | No |
| `queue_policy_statements` | Extra queue-policy statements keyed by Sid. See the table below. | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Only key: `queue_oldest_message_age`. | `object({...})` | `{}` | No |
| `tags` | Caller tags, merged under the four mandatory tags. At most 46. Keys must not start with `aws:` in any casing (reserved by AWS). | `map(string)` | `{}` | No |

`queue` fields:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `fifo` | `bool` | `false` | Changing it recreates the queue. |
| `content_based_deduplication` | `bool` | `false` | `true` only when `fifo = true`. |
| `deduplication_scope` | `string` | `null` | `messageGroup` or `queue`; FIFO only. |
| `fifo_throughput_limit` | `string` | `null` | `perQueue` or `perMessageGroupId`; FIFO only; `perMessageGroupId` needs `deduplication_scope = "messageGroup"`. |
| `visibility_timeout_seconds` | `number` | `30` | 0 to 43200. |
| `message_retention_seconds` | `number` | `604800` (7 days) | 60 to 1209600 (14 days). |
| `delay_seconds` | `number` | `0` | 0 to 900. |
| `max_message_size` | `number` | `1048576` (1 MiB, the AWS maximum) | 1024 to 1048576 bytes; at least 65536 with an S3 producer. |
| `receive_wait_time_seconds` | `number` | `20` (long polling) | 0 to 20. |
| `kms_data_key_reuse_period_seconds` | `number` | `300` | 60 to 86400. |

All `queue` numbers must be whole numbers.

`queue_policy_statements` entry:

| Field | Type | Default | Allowed |
| --- | --- | --- | --- |
| `effect` | `string` | `"Allow"` | `Allow` or `Deny`. |
| `actions` | `list(string)` | Required | 1 to 7 actions; no wildcard (`*`, `sqs:*`, `sqs:Send*`). |
| `principals` | `list(object({ type = string, identifiers = list(string) }))` | Required | Type `AWS`, `Service`, `Federated` or `CanonicalUser`; 1 to 50 identifiers in total; no `*`. |
| `conditions` | `list(object({ test = string, variable = string, values = list(string) }))` | `[]` | At most 10; each `test` and `variable` pair once. |

Keys of `producers`, `event_sources` and `queue_policy_statements` match `^[A-Za-z][A-Za-z0-9]{0,63}$`
(IAM Sid characters). `DenyInsecureTransport`, `ConsumerRoles` and keys starting with `Producer`
are reserved in `queue_policy_statements`.

Producer ARN patterns (the type comes from the ARN; queues are not producers):

| Type | Pattern | Principal and conditions |
| --- | --- | --- |
| `sns` | `^arn:aws[a-z-]*:sns:<region>:<account>:<topic>(.fifo)?$` | Service `sns.amazonaws.com`; `ArnEquals aws:SourceArn` = topic; `StringEquals aws:SourceAccount` = account in the ARN |
| `s3` | `^arn:aws[a-z-]*:s3:::<bucket>$` | Service `s3.amazonaws.com`; `ArnLike aws:SourceArn` = bucket; `StringEquals aws:SourceAccount` = the caller's account (same-account bucket) |
| `eventbridge` | `^arn:aws[a-z-]*:events:<region>:<account>:rule/[<bus>/]<rule>$` | Service `events.amazonaws.com`; `ArnEquals aws:SourceArn` = rule; `StringEquals aws:SourceAccount` = account in the ARN |
| `iam_role` | `^arn:aws[a-z-]*:iam::<account>:role/<path and name>$` | AWS = the role ARN; no condition |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Queue ID. The provider sets it to the queue URL. | No |
| `arn` | Queue ARN. | No |
| `name` | Queue name, including `.fifo` on a FIFO queue. | No |
| `url` | Queue URL, the endpoint producers and consumers call. There is no separate `endpoint` output. | No |
| `kms_key_arn` | ARN of the key that encrypts the queue, read back from the key. Never null. | No |
| `consumer_policy_json` | IAM policy JSON for consumer roles: the four consumer actions on the queue and `kms:Decrypt` on the key. Built even when `event_sources` is empty. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. Empty when alarms are off. | No |

Outputs read only the queue and the key, never the queue policy or the redrive policy, so a stack
can wire `arn` into the dead-letter queue's `source_queue_arns` without a dependency cycle.

## Plan-time Validation

Checks that combine inputs (standard 08 section 8.9). Each has a negative test in
`tests/unit.tftest.hcl`.

| Rule | Fails on |
| --- | --- |
| `content_based_deduplication = true` needs `fifo = true` | `queue` |
| `deduplication_scope` and `fifo_throughput_limit` need `fifo = true` | `queue` |
| `fifo_throughput_limit = "perMessageGroupId"` needs `deduplication_scope = "messageGroup"` | `queue` |
| Rendered name at most 80 (standard) or 75 (FIFO) characters | `name` |
| No S3 producer on a FIFO queue | `producers` |
| `queue.max_message_size` at least 65536 with an S3 producer | `producers` |
| Dead-letter queue FIFO exactly when `queue.fifo` is true; its name at most 80 characters including `.fifo` | `dead_letter_queue_arn` |
| At most 20 queue-policy statements (TLS deny + producers + `ConsumerRoles` + caller statements) | `producers` |
| At most 50 principals in the whole queue policy: 1 (the TLS deny's `*`) + producers + `event_sources` roles + `queue_policy_statements` identifiers | `producers` |
| At most 10 conditions in the whole queue policy: 1 (the TLS deny) + 2 per SNS, S3 or EventBridge producer + `queue_policy_statements` conditions | `producers` |
| Dead-letter queue in the same partition, Region and account as the queue | `aws_sqs_queue_redrive_policy.this` precondition |
| Rendered queue policy at most 8192 bytes | `aws_sqs_queue_policy.this` precondition |

The principal and condition limits apply to the whole queue policy, not to each statement: the
AWS General Reference lists them as "Principals per Queue Policy" (50) and "Conditions per Queue
Policy" (10), not adjustable
([SQS endpoints and quotas](https://docs.aws.amazon.com/general/latest/gr/sqs-service.html)). A
condition is counted as one operator and key pair, and the TLS deny's `*` is counted as a
principal; AWS does not define either unit, so the count is conservative and is to be confirmed in
the sandbox. In practice, at most four SNS, S3 or EventBridge producers fit beside the TLS deny.
The per-statement checks on `event_sources` (50 roles) and `queue_policy_statements` (50
identifiers, 10 conditions) still apply. An input that breaks one of them fails on that variable,
and Terraform skips the policy-wide checks on `producers` until it is fixed.
The same General Reference table lists "Actions per Queue Policy" as 7, while the SQS policy quota
page and the `AddPermission` API say 7 actions per statement. The module checks 7 per statement;
the module's own statements already use six distinct actions in total, so a per-policy reading
would leave almost no room and is to be confirmed in the sandbox.

Checks on ARNs that are unknown at plan (for example `module.dlq.arn` on first create) run during
apply instead.

## Alarms

Alarms are off by default. `alarms.create = true` creates them, `alarms.disabled` skips a key and
`alarms.thresholds` overrides a threshold. With alarms on and `alarms.sns_topic_arn` null, a `check`
block warns that the alarms notify no one.

| Key | Metric | Dimensions | Default threshold | Settings | What to do |
| --- | --- | --- | --- | --- | --- |
| `queue_oldest_message_age` | `AWS/SQS` `ApproximateAgeOfOldestMessage` | `QueueName` = queue name (with `.fifo`) | `floor(queue.message_retention_seconds / 2)` seconds (302400 for 7 days) | `Maximum`, period 300, 1 evaluation period, `GreaterThanOrEqualToThreshold`, missing data `notBreaching` (the metric is reported only while the queue holds a message) | Check that consumers are running, not failing or throttled, and scaled for the load. |

The alarm is named `<application>-<environment>-<name>-queue_oldest_message_age` and carries the
caller `tags`. The dead-letter queue alarms live in `integration/dlq`; no alarm key is created
twice.

## Consumers

- Attach `consumer_policy_json` to each consumer role in that role's own module. The module never
  attaches a policy to a role, because `security/iam/role` removes policies it did not create.
- The `ConsumerRoles` queue-policy statement lets roles in other accounts receive; for a role in
  this account it is redundant but harmless.
- Lambda: set `visibility_timeout_seconds` to at least six times the function timeout, and keep
  `max_receive_count` at 5 or more (the default).

## Backup, Recovery and High Availability

- **Backup exemption.** AWS Backup does not support SQS, so the module creates no vault or plan
  (standard 03 section 3.2). The retention controls are `queue.message_retention_seconds` (default 7
  days, maximum 14) and the dead-letter queue module's retention.
- **Restore procedure.** Messages that failed `max_receive_count` times wait in the dead-letter
  queue. Redrive them back to this queue with a DLQ redrive (`StartMessageMoveTask`) after fixing
  the consumer. Keep the dead-letter queue's retention longer than this queue's (AWS DLQ guidance);
  on a standard queue a moved message keeps its original enqueue time, so it expires early otherwise.
- **High availability.** SQS is a regional service and the provider has no multi-AZ argument, so
  there is no `ha` input. The HA controls are the dead-letter queue, the alarm and the retention
  window.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| Queue name | 80 characters, including `.fifo` | [Queue quotas](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-queues.html), [FIFO quotas](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-fifo.html) |
| Message size | 1 MiB (1048576 bytes) | [Message quotas](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-messages.html) |
| Queue policy | 20 statements, 8192 bytes, 50 principals and 10 conditions per policy (across all statements); 7 actions per statement | [Policy quotas](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-policies.html), [SQS endpoints and quotas](https://docs.aws.amazon.com/general/latest/gr/sqs-service.html) |
| `maxReceiveCount` | 1 to 1000 | [Configure a dead-letter queue](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-configure-dead-letter-queue.html) |
| Tags | 50 per queue; the module takes at most 46 caller tags | Standard 12 |

Throughput and in-flight message quotas are account quotas and are not checked at plan time; see
the quota pages above.

## Lifecycle and Known Caveats

- **Recreation.** Changing `name`, `application`, `environment` or `queue.fifo` recreates the queue
  and loses its messages. AWS needs about 60 seconds before a deleted queue name can be reused; the
  provider retries. There are no `moved` blocks; record recreations in `CHANGELOG.md`.
- **Destroy deletes messages.** `aws_sqs_queue` has no deletion protection. Recovery is a DLQ
  redrive only.
- **Authoritative queue policy.** Statements added outside Terraform are removed on the next apply.
  Use `queue_policy_statements`.
- **First message before the policy.** Outputs do not wait for the queue policy, so a producer can
  be wired before its permission exists. Its first sends can be denied until the policy is applied.
- **IAM eventual consistency.** A queue policy that names a role created in the same apply can fail
  with an invalid-principal error. The provider retries "Invalid value for the parameter Policy";
  if the apply still fails, run it again once the role exists.
- **Dead-letter queue.** It must be in the same account and Region, must permit this queue in its
  redrive allow policy (`byQueue` with this ARN in `source_queue_arns`), should keep its maximum
  message size at least this queue's, and should use the same key. This module cannot read any of
  these from the ARN.
- **FIFO.** A dead-letter queue can break message order on a FIFO queue. An EventBridge target on a
  FIFO queue needs a message group ID in `SqsParameters`. S3 cannot send to a FIFO queue.
- **S3 producers.** The bucket must be in the queue's Region and, as written, in the caller's
  account.

## References

- Provider docs (v6.75.0): `sqs_queue`, `sqs_queue_policy`, `sqs_queue_redrive_policy`, `kms_key`
  (data source), `caller_identity` (data source).
- [SQS dead-letter queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html)
- [SQS server-side encryption](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-server-side-encryption.html)
  and [key management](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-key-management.html)
- [SQS policy examples](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-basic-examples-of-sqs-policies.html)
- [SQS CloudWatch metrics](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-available-cloudwatch-metrics.html)
- [CreateQueue API](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/APIReference/API_CreateQueue.html)
- [SNS to SQS](https://docs.aws.amazon.com/sns/latest/dg/subscribe-sqs-queue-to-sns-topic.html),
  [S3 destination permissions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/grant-destinations-permissions-to-s3.html),
  [EventBridge resource-based policies](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-use-resource-based.html)
- [Lambda with SQS](https://docs.aws.amazon.com/lambda/latest/dg/services-sqs-configure.html)
- [KMS service integration](https://docs.aws.amazon.com/kms/latest/developerguide/service-integration.html)
