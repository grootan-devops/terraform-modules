# AWS SQS Dead-Letter Queue Module

Creates one Amazon SQS queue that serves as the dead-letter queue (DLQ) for one to ten source
queues. It sets the redrive allow policy (`byQueue`) that authorizes those sources, writes the
queue policy (TLS-only deny, producer `SendMessage` statements and caller statements), encrypts the
queue with the caller's customer managed KMS key, and creates two CloudWatch alarms (off by default)
through `observability/cloudwatch/alarm`.

The DLQ holds messages that a source queue's consumers failed to process `maxReceiveCount` times,
and messages that SNS subscriptions, EventBridge rules or Lambda async invocations could not
deliver. It is the recovery path: operators inspect it, fix the cause and move the messages back
with `StartMessageMoveTask`.

Designed and validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
 source queues (integration/sqs)            direct senders (producers)
 aws_sqs_queue_redrive_policy               SNS subscription DLQ, EventBridge rule DLQ,
   deadLetterTargetArn = module.dlq.arn     S3 notifications, Lambda execution role
            |                                          |
            | redrive (byQueue, sources listed)        | sqs:SendMessage only
            v                                          v
   +-----------------------------------------------------------------+
   | aws_sqs_queue.this  <application>-<environment>-<name>-dlq[.fifo] |
   |   encrypted with kms_key_arn (caller's customer managed key)      |
   | aws_sqs_queue_redrive_allow_policy.this  byQueue, sorted sources  |
   | aws_sqs_queue_policy.this  TLS deny + producers + statements      |
   +-----------------------------------------------------------------+
            |
            v
   module "alarms" (observability/cloudwatch/alarm), alarms.create = true
     dlq_visible_messages, dlq_oldest_message_age
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_sqs_queue.this` | Owned | The DLQ. Always created. |
| `aws_sqs_queue_redrive_allow_policy.this` | Owned | `byQueue` with `sort(distinct(source_queue_arns))`. Separate resource, as the provider recommends, so drift is detected. Authoritative for this queue. |
| `aws_sqs_queue_policy.this` | Owned | Minified JSON built with `jsonencode` (`local.queue_policy`), `Version = "2012-10-17"` always. Authoritative: hand-added statements are removed. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned (child) | Only when `alarms.create = true`. |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current` | Read | The inline key check (standard 03 section 3.3). |
| KMS key and key policy | Referenced (`kms_key_arn`) | Created by the caller with `security/kms`. This module never creates a key, alias, grant or key policy. |
| Source queues and their redrive policy | Referenced (`source_queue_arns`) | Created by `integration/sqs` (`dead_letter_queue_arn = module.dlq.arn`). This module does not attach itself to any queue. |
| Producers (SNS topics, EventBridge rules, S3 buckets, IAM roles) | Referenced (`producers`) | The module writes only the queue policy statement for each. |
| Readers of the DLQ | Not an input | See [Readers of the DLQ](#readers-of-the-dlq). |

Not in scope: a key or key policy, a role (so there is no `permissions_boundary_arn`), a backup plan
(SQS is exempt), an `ha` object (SQS has no HA setting), `region`, `timeouts`, a top-level `create`
switch, `allowAll` or `denyAll` redrive permissions, a DLQ of this DLQ, `delay_seconds`,
`deduplication_scope` and `fifo_throughput_limit` (provider defaults; high-throughput FIFO is not a
DLQ concern).

### Security & Compliance Guardrails

- **Encryption at rest.** The queue is encrypted with `kms_key_arn`, a required customer managed key.
  There is no SQS-managed (`sqs_managed_sse_enabled`) or AWS managed (`alias/aws/sqs`) fallback. The
  inline key check fails the plan when the key is not `Enabled`, not customer managed, not
  `SYMMETRIC_DEFAULT`, not `ENCRYPT_DECRYPT`, or not in the caller's account. Aliases are rejected.
  SQS encrypts the message body only, not metadata or metrics.
- **Allowed key spec and usage.** `key_spec` in `["SYMMETRIC_DEFAULT"]`, `key_usage = "ENCRYPT_DECRYPT"`
  (KMS `service-integration` and key spec pages; not stated on an SQS page, to be confirmed in the
  sandbox).
- **Encryption in transit.** The queue policy always holds `DenyInsecureTransport`: `Deny`, all
  principals, `sqs:*`, `Bool aws:SecureTransport = false`. It cannot be removed or replaced. This is
  the only statement with a `*` principal and a `*` action.
- **Least privilege.** Each producer gets one statement that allows only `sqs:SendMessage` on this
  queue's ARN. Service principals are scoped with `aws:SourceArn` and `aws:SourceAccount`. Caller
  statements reject `*` principals and any action that contains `*`. Every statement's resource is
  this queue's ARN.
- **No public exposure.** There is no input that opens the queue to `*`.
- **No secrets.** The module takes and returns no secret.
- **Policy `Version`.** Always `2012-10-17`; the provider docs warn that a queue policy without it
  can hang create or update.
- AWS guidance: [SQS security best practices](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-security-best-practices.html).

#### Caller key policy statements

The caller adds these to the key with `security/kms` at the root of its stack. The module changes no
key policy. `security/kms` adds the account-root statement itself.

| # | `security/kms` input | Principal | Actions | Conditions | Source |
| --- | --- | --- | --- | --- | --- |
| KP1 | `service_principals` (one per `sns`, `s3` or `eventbridge` producer) | Service `sns.amazonaws.com`, `s3.amazonaws.com` or `events.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `source_accounts = ["111122223333"]` (`aws:SourceAccount`), `source_arns = [<this DLQ's ARN>]` (`aws:SourceArn`). SQS key management says to set `aws:SourceArn` to the ARN of the resource being encrypted, which is this DLQ, not the producer; the producer ARN goes in the queue policy. The DLQ name is deterministic, so the ARN is known before the queue exists. Delivery with this form is checked in the sandbox. | SQS `sqs-key-management`; EventBridge `eb-targets`; SNS `sns-dead-letter-queues` |
| KP2 | `key_user_arns` (each `iam_role` producer) | The role | `kms:GenerateDataKey`, `kms:Decrypt` | None | SQS `sqs-key-management`; Lambda `invocation-async-retain-records` |
| KP3 | `decrypt_only_arns` (each reader of the DLQ) | The reader role (ops role, draining Lambda) | `kms:Decrypt` | None | SQS `sqs-key-management` |

- Placement: a principal in this account can get the KMS permission from its role policy (the root
  statement delegates to IAM); a service principal gets it from the key policy; a cross-account
  principal needs both. `security/kms` supports in-account roles only, so a cross-account role
  needs a hand-written key statement.
- SNS needs a customer managed key whose policy grants the SNS service principal before it can send
  to an encrypted DLQ. EventBridge does not support queues encrypted with an AWS owned key; the
  caller key satisfies this.
- Use the same key for the source queue and its DLQ. A reader of the DLQ also needs `kms:Decrypt` on
  the source queue's key when they differ. Messages moved by redrive keep their encryption.
- **IAM eventual consistency.** When a role and a key policy that names the role are created in the
  same apply, the first apply can fail with an invalid-principal error. Re-run the apply, or create
  the role first.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` |
| `hashicorp/aws` | `>= 6.75.0` (validated against v6.75.0) |

| Module | Source | Purpose |
| --- | --- | --- |
| `alarms` | `observability/cloudwatch/alarm` | DLQ alarms |

The module has no `provider` block and no `region` input; the calling stack's provider sets the
Region. The test files need Terraform `>= 1.11`, because they use the run-block `state_key` (added
in Terraform 1.11).

## Usage Examples

### Minimal Working Example

```hcl
module "dlq" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/dlq?ref=<version>"

  application       = "shop"
  environment       = "dev"
  name              = "orders"
  kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
  source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"]
}
```

The source queue `shop-dev-orders` sets `dead_letter_queue_arn = module.dlq.arn` in
`integration/sqs`. See `examples/minimal`.

### Complete Production Example

```hcl
module "dlq" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/dlq?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"

  source_queue_arns = [
    "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders",
    "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders-priority",
  ]

  queue = {
    fifo                              = false
    message_retention_seconds         = 1209600
    visibility_timeout_seconds        = 60
    max_message_size                  = 1048576
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 300
  }

  producers = {
    OrdersTopic  = "arn:aws:sns:us-east-1:111122223333:shop-prod-orders"
    OrdersRule   = "arn:aws:events:us-east-1:111122223333:rule/shop-prod-orders"
    OrdersWorker = "arn:aws:iam::111122223333:role/shop-prod-orders-worker"
  }

  queue_policy_statements = {
    OrdersBusDlq = {
      actions = ["sqs:SendMessage"]
      principals = [
        {
          type        = "Service"
          identifiers = ["events.amazonaws.com"]
        }
      ]
      conditions = [
        {
          test     = "ArnEquals"
          variable = "aws:SourceArn"
          values   = ["arn:aws:events:us-east-1:111122223333:event-bus/shop-prod-orders"]
        }
      ]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    thresholds = {
      dlq_oldest_message_age = 259200
    }
  }

  tags = {
    Team = "orders"
  }
}
```

See `examples/complete`. The key policy for this example needs KP1 for `sns.amazonaws.com` and
`events.amazonaws.com` (the rule and the event bus), and KP2 for the worker role.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name. First part of every rendered name and the `Application` tag. `^[A-Za-z0-9_-]+$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it. | `string` | **Required** | Yes |
| `name` | Name of the queue this DLQ serves. `^[A-Za-z0-9_-]+$`. The rendered `<application>-<environment>-<name>` is at most 76 characters (standard) or 71 (FIFO). | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the caller's customer managed symmetric key. Aliases rejected. `nullable = false`. | `string` | **Required** | Yes |
| `source_queue_arns` | 1 to 10 distinct SQS queue ARNs allowed to use this DLQ (`byQueue`). Same partition, Region and account as the DLQ. `.fifo` must match `queue.fifo`. | `list(string)` | **Required** | Yes |
| `tags` | Caller tags, at most 46. Keys must not start with `aws:` in any casing. Governance tags win. | `map(string)` | `{}` | No |
| `queue` | DLQ settings: `fifo` (`false`), `content_based_deduplication` (`false`, FIFO only), `message_retention_seconds` (`1209600`, 60 to 1209600), `visibility_timeout_seconds` (`30`, 0 to 43200), `max_message_size` (`1048576`, 1024 to 1048576), `receive_wait_time_seconds` (`20`, 0 to 20), `kms_data_key_reuse_period_seconds` (`300`, 60 to 86400). Integers only. | `object({...})` | `{}` | No |
| `producers` | Statement key (`^[A-Za-z][A-Za-z0-9]{0,63}$`) to ARN of a direct sender: SNS topic, EventBridge rule, S3 bucket or IAM role. Type derived from the ARN. | `map(string)` | `{}` | No |
| `queue_policy_statements` | Extra statements keyed by Sid: `effect` (`Allow`), `actions` (1 to 7, no `*`), `principals` (`AWS`, `Service`, `Federated` or `CanonicalUser`; 1 to 50 identifiers, no `*`), `conditions` (at most 10). Keys must not be `DenyInsecureTransport` or start with `Producer`. | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Keys: `dlq_visible_messages`, `dlq_oldest_message_age`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Queue ID; the provider sets it to the queue URL. | No |
| `arn` | DLQ ARN. Pass it to `integration/sqs` `dead_letter_queue_arn`, SNS subscription and EventBridge target dead-letter settings. | No |
| `name` | DLQ name, including `.fifo` for FIFO. | No |
| `url` | DLQ URL. It is the endpoint, so no `endpoint` output is exported. | No |
| `kms_key_arn` | The caller's key ARN read back from the key. Never null. | No |
| `alarm_arns` | Alarm key to ARN. `{}` when alarms are off. | No |

Outputs read only `aws_sqs_queue.this`, never the policies, so wiring `arn` into a source queue
creates no dependency cycle.

## Plan-time Validation

Each rule has a negative test in `tests/unit.tftest.hcl`.

| # | Rule | Fails on | Source |
| --- | --- | --- | --- |
| V1 | Rendered name characters and length (76 standard, 71 FIFO). | `name` | SQS `quotas-queues`, `quotas-fifo` |
| V2 | `content_based_deduplication = true` needs `fifo = true`. | `queue` | CreateQueue API |
| V3 | No `s3` producer on a FIFO DLQ. | `producers` | S3 notification destinations |
| V4 | An `s3` producer needs `max_message_size >= 65536`. | `producers` | S3 notification destinations |
| V5 | No `eventbridge` producer on a FIFO DLQ. | `producers` | EventBridge `eb-rule-dlq` |
| V6 | Each source ARN's `.fifo` suffix equals `queue.fifo`. | `source_queue_arns` | CreateQueue API; SQS DLQ configure page |
| V7 | Each `sns` producer's `.fifo` suffix equals `queue.fifo`. | `producers` | SNS `sns-dead-letter-queues` |
| V8 | `1 + length(producers) + length(queue_policy_statements) <= 20` statements. | `producers` | SQS `quotas-policies` |
| V8a | At most 50 principals in the whole queue policy: 1 (the TLS deny's `*`) + producers + `queue_policy_statements` identifiers. | `producers` | General Reference, SQS quotas ("Principals per Queue Policy") |
| V8b | At most 10 conditions in the whole queue policy: 1 (the TLS deny) + 2 per SNS, S3 or EventBridge producer + `queue_policy_statements` conditions. | `producers` | General Reference, SQS quotas ("Conditions per Queue Policy") |
| V9 | `source_queue_arns` has 1 to 10 distinct entries. | `source_queue_arns` | CreateQueue API |
| V10 | At most 46 `tags`; no key starting with `aws:` in any casing (reserved by AWS). | `tags` | Standard 12; AWS tagging rules |
| V11 | Every `producers` and `source_queue_arns` entry matches its ARN pattern; a queue name is at most 80 characters including `.fifo`. | the variable | Standard 08 section 8.2; SQS `quotas-queues` |
| V12 | Only known keys in `alarms.disabled` and `alarms.thresholds`; thresholds > 0; `sns_topic_arn` null or an SNS ARN. | `alarms` | Standard 03 section 3.1 |
| V13 | `queue` ranges and integers. | `queue` | CreateQueue API |
| P1 | Every source queue is in the DLQ's partition, Region and account (`precondition`, runs once the queue ARN is known). | `aws_sqs_queue_redrive_allow_policy.this` | SQS DLQ page |
| P2 | The minified queue policy JSON the module sends is at most 8192 bytes (`precondition`). | `aws_sqs_queue_policy.this` | SQS `quotas-policies` |

Checks derived from an ARN (V3 to V7, V11 and P1) are deferred to apply when the ARN is unknown at
plan, for example when it comes from a resource created in the same apply.

V8a and V8b count across all statements because the
[SQS quotas in the AWS General Reference](https://docs.aws.amazon.com/general/latest/gr/sqs-service.html)
state the principal and condition limits per queue policy (not adjustable). A condition is counted
as one operator and key pair and the TLS deny's `*` as one principal; AWS does not define either
unit, so the count is conservative and is to be confirmed in the sandbox. In practice, at most four
SNS, S3 or EventBridge producers fit beside the TLS deny. The per-statement checks in
`queue_policy_statements` (1 to 50 identifiers, at most 10 conditions) still apply; while one of
them fails, Terraform skips V8a and V8b.

Actions: the same General Reference table lists "Actions per Queue Policy" as 7, while the
[SQS policy quotas page](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-policies.html)
in the SQS developer guide and the `AddPermission` API say 7 actions per statement. The module
follows the developer guide and checks 1 to 7 actions per `queue_policy_statements` entry. Read
per policy, the TLS deny (`sqs:*`) and the producers (`sqs:SendMessage`) would leave almost no
room; confirm in the sandbox.

## Alarms

Off by default. `alarms.create = true` creates both; `alarms.disabled` skips a key;
`alarms.thresholds` overrides a default. Names are `<application>-<environment>-<name>-<key>`, so
they do not collide with the `integration/sqs` alarm of the same `name`. When `create = true` and
`sns_topic_arn` is null, a `check` warns that the alarms notify no one.

| Key | Metric (`AWS/SQS`) | Dimension | Default threshold | What to do |
| --- | --- | --- | --- | --- |
| `dlq_visible_messages` | `ApproximateNumberOfMessagesVisible` | `QueueName` = DLQ name | `>= 1` | A consumer or sender is failing. Find the cause, fix it, then redrive with `StartMessageMoveTask`. |
| `dlq_oldest_message_age` | `ApproximateAgeOfOldestMessage` | `QueueName` = DLQ name | `>= floor(queue.message_retention_seconds / 2)` seconds (604800 by default) | Messages are halfway to expiry. Redrive or process them before they are deleted. |

Both use statistic `Maximum`, period 300, one evaluation period, `GreaterThanOrEqualToThreshold`
and `treat_missing_data = "notBreaching"`. `ApproximateNumberOfMessagesVisible` is the recommended
DLQ metric; `NumberOfMessagesSent` misses redriven messages
([SQS CloudWatch metrics](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-available-cloudwatch-metrics.html)).
The source queue's age alarm (`queue_oldest_message_age`) lives in `integration/sqs`, not here.

## Integrations

### Source queues

- Every source queue that redrives into this DLQ must be in `source_queue_arns`. The allow policy is
  authoritative: a source left out cannot use this DLQ. AWS allows at most 10 sources under
  `byQueue`; use one DLQ per group of at most 10 sources.
- The redrive policy itself (`deadLetterTargetArn`, `maxReceiveCount`) is created on the source queue
  by `integration/sqs`.
- Source and DLQ must be in the same account and Region, and of the same type (standard or FIFO).
- **Retention.** Keep this DLQ's `queue.message_retention_seconds` longer than every source queue's
  retention (AWS DLQ page). Neither module can read the other's value, so the composition root sets
  both. The default here is the 14-day maximum.
- **Message size.** Keep `queue.max_message_size` at least equal to every source queue's maximum.
  The 1 MiB default is the AWS maximum.
- **FIFO.** A DLQ on a FIFO queue can break message order (AWS DLQ page).

### Producers

| Type | Principal | Conditions |
| --- | --- | --- |
| `sns` (subscription DLQ) | Service `sns.amazonaws.com` | `ArnEquals aws:SourceArn` = topic ARN; `StringEquals aws:SourceAccount` = account in the ARN |
| `eventbridge` (rule target DLQ) | Service `events.amazonaws.com` | `ArnEquals aws:SourceArn` = rule ARN; `StringEquals aws:SourceAccount` = account in the ARN |
| `s3` | Service `s3.amazonaws.com` | `ArnLike aws:SourceArn` = bucket ARN; `StringEquals aws:SourceAccount` = the caller's account |
| `iam_role` | AWS = the role ARN | None |

- SNS and EventBridge need the DLQ in the same account and Region.
- An **EventBridge event-bus DLQ** uses the bus ARN as `aws:SourceArn`; add it through
  `queue_policy_statements` (see the complete example).
- A **Lambda async DLQ** supports standard queues only. The function's execution role needs
  `sqs:SendMessage` (add it as an `iam_role` producer or in its role policy) and KP2 on the key.
  The module cannot tell a Lambda role from another role, so it cannot reject a FIFO DLQ here.

### Readers of the DLQ

The module has no input for readers. An operator role or a draining Lambda needs, in its own role
policy: `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueAttributes` and
`sqs:ChangeMessageVisibility` on this queue's ARN, plus `kms:Decrypt` on this key (KP3) and on the
source queue's key if it differs. The role that runs a redrive (`StartMessageMoveTask`) also needs
the message-move-task actions on the DLQ and `sqs:SendMessage` on the destination queue; take the
exact list from the SQS DLQ redrive permissions page. A reader in another account also needs a
`queue_policy_statements` entry.

## Backup, Recovery and High Availability

- **Backup.** AWS Backup does not support SQS, so the module creates no plan or vault (standard 03
  section 3.2). The retention control is `queue.message_retention_seconds` (default 1209600, 14
  days, the AWS maximum).
- **Restore.** Move messages back to their source with a DLQ redrive (`StartMessageMoveTask`, in
  the console or API). Test the redrive procedure on a schedule.
- **High availability.** SQS is a regional service with no AZ setting, so there is no `ha` object.
  The recovery controls are this DLQ, its retention and its alarms.

## Resilience and Failure Modes

| What fails | Alarm | Operator action |
| --- | --- | --- |
| Source consumers fail repeatedly; messages land in the DLQ | `dlq_visible_messages` | Fix the consumer, then redrive. |
| Messages stay in the DLQ near retention | `dlq_oldest_message_age` | Redrive or process before expiry. |
| The key is disabled or its policy lacks KP1 or KP2 | None in this module | Senders and redrive fail. Re-enable the key or fix the key policy. |
| A source is missing from `source_queue_arns` | None | Redrive from that source cannot use this DLQ. Add it. |
| A rename (`name`, `queue.fifo`) | None | Recreates the DLQ and loses its messages. Drain it first and apply the source queue's new `dead_letter_queue_arn` in the same apply. |

## Quotas

| Quota | Value | Source |
| --- | --- | --- |
| Queue name | 80 characters including `.fifo` | [quotas-queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-queues.html), [quotas-fifo](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-fifo.html) |
| Sources under `byQueue` | 10 | [CreateQueue API](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/APIReference/API_CreateQueue.html) |
| Queue policy statements | 20 | [quotas-policies](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-policies.html) |
| Actions per statement | 7 (developer guide and `AddPermission`; the General Reference says 7 per policy, see Plan-time Validation) | [quotas-policies](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-policies.html) |
| Queue policy principals and conditions | 50 principals and 10 conditions per policy, across all statements | [SQS quotas, General Reference](https://docs.aws.amazon.com/general/latest/gr/sqs-service.html) |
| Queue policy size | 8192 bytes, measured on the minified JSON | Same page |
| Message retention | 60 to 1209600 seconds | CreateQueue API |
| Message size | 1024 to 1048576 bytes | CreateQueue API |
| Tags per queue | 50 (module uses at most 46 caller tags + 4) | Standard 12 |

## Ownership, Lifecycle and Caveats

- `name` and `queue.fifo` are ForceNew. Recreation is an accepted breaking change; the module has no
  `moved` blocks. Record it in `CHANGELOG.md`.
- The queue policy and the allow policy are authoritative. Manage statements only through this
  module's inputs.
- The policy-size precondition measures `local.queue_policy`, the minified `jsonencode` output
  that is also the `policy` argument, so the check and AWS see the same document. `length` counts
  characters, so a policy with non-ASCII condition values is a few bytes longer than measured.
- The symmetric-only key rule for SQS is taken from the general KMS integration rule; confirm it in
  the sandbox.
- **Tests.** `tests/unit.tftest.hcl` runs with a mock provider. `tests/sandbox/integration.tftest.hcl`
  applies real resources and runs only with `terraform test -test-directory=tests/sandbox` in a
  sandbox account.

## AWS References

- SQS dead-letter queues: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html>
- Configure a DLQ: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-configure-dead-letter-queue.html>
- Server-side encryption: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-server-side-encryption.html>
- Key management: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-key-management.html>
- Policy examples: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-basic-examples-of-sqs-policies.html>
- SNS dead-letter queues: <https://docs.aws.amazon.com/sns/latest/dg/sns-dead-letter-queues.html>
- EventBridge rule DLQ: <https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-rule-dlq.html>
- Lambda async records: <https://docs.aws.amazon.com/lambda/latest/dg/invocation-async-retain-records.html>
- S3 destination permissions: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/grant-destinations-permissions-to-s3.html>
- KMS service integration: <https://docs.aws.amazon.com/kms/latest/developerguide/service-integration.html>
- Well-Architected reliability pillar: <https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/welcome.html>
