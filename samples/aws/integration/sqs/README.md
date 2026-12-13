# AWS SQS Queue Module

Provisions an Amazon SQS queue with a dead-letter queue, a dedicated KMS key, TLS-only queue
policies, producer and consumer access built from typed contracts, and CloudWatch alarms. It is
a Layer 1 integration module (`modules/aws/integration/sqs`) and the pilot for the
[AWS module standard](../../../../docs/module-standard/README.md).

> **Sample for review.** Written against the provider documentation on the `main` branch of
> `hashicorp/terraform-provider-aws` on 2026-12-12. It has not been run through
> `terraform validate`, `terraform test` or `terraform providers schema -json`. Run the
> verification gate (standard section 7) before release and record the provider version it
> passed against here.

### Architecture & Managed Resources

**Scope.** One source queue and its own dead-letter queue. Out of scope: the producers (SNS
topics, EventBridge rules, producer roles), the consumers (Lambda functions, ECS services and
their roles), Lambda event source mappings, SNS subscriptions, EventBridge targets and the SNS
topic for alarm notifications. Those are owned by other modules and passed in as ARNs.

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_sqs_queue.this` | Owned | Always created |
| `aws_sqs_queue.dlq` | Owned | Always created |
| `aws_sqs_queue_redrive_policy.this` | Owned | DLQ created |
| `aws_sqs_queue_redrive_allow_policy.this` | Owned | DLQ created |
| `aws_sqs_queue_policy.this` | Owned | Always created (carries the TLS deny) |
| `aws_sqs_queue_policy.dlq` | Owned | DLQ created |
| KMS key and alias | Owned, through the [`security/kms`](../../security/kms) module | `kms.create = true` (default) and `kms.key_id` not set |
| `aws_iam_policy.consumer[key]` | Owned | one per `event_sources` entry |
| `aws_iam_role_policy_attachment.consumer[key]` | Owned (attachment only) | Role in this account (automatic). Roles in other accounts are not attached. |
| CloudWatch alarms, one per key | Owned, through the [`monitoring/cloudwatch/alarm`](../../monitoring/cloudwatch/alarm) module | `alarms.create = true` (off by default), key not in `alarms.disabled` |
| `data.aws_kms_key.existing` | Referenced | `kms.create = true` and `kms.key_id` set |
| Producer SNS topics, EventBridge rules, S3 buckets, roles | Referenced | `producers` |
| Other queue senders or receivers (Lambda, other accounts) | Referenced | `queue_policy_statements` |
| Consumer roles | Referenced | `event_sources` |
| Alarm SNS topic | Referenced | `alarms.sns_topic_arn` |

```text
 producers (SNS / EventBridge / roles) ──SendMessage──▶ source queue ──ReceiveMessage──▶ event_sources (roles)
                                                         │   ▲
                                         maxReceiveCount │   │ redrive (operator)
                                                         ▼   │
                                                     dead-letter queue (7 days by default)
 KMS key (rotating) encrypts both queues · alarms: dlq_visible_messages, queue_oldest_message_age
```

The redrive policy and redrive allow policy are separate resources, not the inline
`redrive_policy` and `redrive_allow_policy` arguments, because the provider drift-detects the
inline arguments only when they are configured and recommends the separate resources
(standard 8.1, 8a.1).

### Security & Compliance Guardrails

- **Encryption at rest.** Both queues use a customer managed KMS key, the dedicated one by
  default. With `kms.create = false` they use SQS-owned encryption (`sqs_managed_sse_enabled`)
  instead; that is the only case where it is set, because it conflicts with `kms_master_key_id`.
  The AWS managed `alias/aws/sqs` key is prohibited ([AWS catalog](../terraform-modules/docs/AWS.md)).
  SSE encrypts the message body only, not metadata or metrics.
- **Encryption in transit.** Both queue policies deny every `sqs:*` call where
  `aws:SecureTransport` is `false`.
- **Queue policy.** Always sets `"Version": "2012-10-17"`; the provider docs warn that
  `aws_sqs_queue_policy` can hang without it. Producers get `sqs:SendMessage` only. SNS and
  EventBridge and S3 producers are scoped by `aws:SourceArn` to the topic, rule or bucket ARN.
  Other services or accounts go through `queue_policy_statements`.
- **Consumer IAM.** One managed policy per consumer: `sqs:ReceiveMessage`,
  `sqs:DeleteMessage`, `sqs:GetQueueAttributes`, `sqs:ChangeMessageVisibility` on this queue
  only, and `kms:Decrypt` on this queue's key only, conditioned on `kms:ViaService =
  sqs.<region>.<dns-suffix>`.
- **Key policy (`kms.key_id` not set).** Administrators (the account root by default, or
  `kms.administrator_arns`) get key management actions only, with no `Encrypt`, `Decrypt` or
  `GenerateDataKey`; the account root also gets read-only key metadata. Consumer roles get
  `kms:Decrypt` via SQS. Producer roles get `kms:GenerateDataKey` and `kms:Decrypt` via SQS. SNS
  (scoped by `aws:SourceAccount`) and EventBridge get `kms:GenerateDataKey` and `kms:Decrypt`.
  `kms:DisableKeyRotation` and `kms:CreateGrant` are not granted to anyone. Rotation is always
  on and is not an input.
- **Existing key (`kms.key_id` set).** A plan-time postcondition checks the key is
  enabled, customer managed, symmetric and `ENCRYPT_DECRYPT`. The module does not change the key
  policy, so the caller grants producers and consumers on it. The standard asks for a check that
  the key policy allows the service; the provider has no data source that returns a key policy,
  so that check is not implemented.
- **No public access.** No statement grants `Principal: "*"` an `Allow`.
- **Roles.** The module creates no IAM role, so it takes no `permissions_boundary_arn`
  (standard 3.4 applies to modules that create a role).

**Wildcards, and why each is required (standard 3.4, 8.3):**

| Where | Wildcard | Reason |
| --- | --- | --- |
| Queue policies, `DenyInsecureTransport` | `Principal: {"AWS": "*"}`, `Action: "sqs:*"` | A `Deny` must cover every caller and every action to enforce TLS. AWS Well-Architected SQS guidance uses the same statement. |
| Key policy, every statement | `Resource: "*"` | In a key policy `*` means "this key"; AWS requires it. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.9.0` |
| aws (`hashicorp/aws`) | `>= 6.0.0` |

No `ephemeral` inputs and no `_wo` arguments, so the floor stays at 1.9.0 (standard section 6).
No `region` input: the calling stack's provider sets the region. The provider's per-resource
`region` argument is not exposed. The module declares no `provider` block.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=aws/sqs/v1.0.0"

  application = "core"
  environment = "dev"
  name        = "orders"
}
```

### Complete Production Example

```hcl
module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=aws/sqs/v1.0.0"

  application = "core"
  environment = "prod"
  name        = "orders"

  queue = {
    fifo_queue                  = true
    content_based_deduplication = true
    visibility_timeout_seconds  = 180
  }

  producers = {
    order_events      = aws_sns_topic.order_events.arn
    nightly_reconcile = aws_cloudwatch_event_rule.nightly_reconcile.arn
  }

  event_sources = {
    worker = aws_iam_role.worker.arn
  }

  alarms = {
    sns_topic_arn = aws_sns_topic.alerts.arn
    thresholds = {
      queue_oldest_message_age = 450
    }
  }
}
```

Full versions are in [`examples/minimal`](examples/minimal) and
[`examples/complete`](examples/complete). They call this sample through `source = "../.."`;
in a stack, use the git source above. The `ref` is a placeholder; pin the released tag.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Owning application; first segment of every name and the `Application` tag. Lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only; it changes no default. | `string` | **Required** | Yes |
| `name` | Queue name suffix. Lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `queue` | Source queue settings (see below). | `object({...})` | `{}` | No |
| `dlq` | `max_receive_count` (default `5`, 3 to 1000), `message_retention_seconds` (default `604800`, 60 to 1209600). | `object({...})` | `{}` | No |
| `producers` | Map of stable key to a producer ARN: SNS topic, EventBridge rule, S3 bucket or IAM role. The type is read from the ARN. | `map(string)` | `{}` | No |
| `queue_policy_statements` | Extra queue policy statements: `sid`, `effect`, `principal = { type, identifiers }`, `actions`, optional `condition`. The TLS deny is always kept. | `list(object({...}))` | `[]` | No |
| `event_sources` | Map of stable key to a consumer IAM role ARN. Roles in this account get the consumer policy attached. | `map(string)` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn`, `disabled`, `thresholds` (standard 3.1). | `object({...})` | `{}` | No |
| `kms` | `create` (default `true`; `false` uses SQS-owned encryption), `key_id` (unset creates a key), `administrator_arns`, `deletion_window_in_days` (default `30`, 7 to 30). | `object({...})` | `{}` | No |
| `tags` | Extra tags; governance tags win on conflict. | `map(string)` | `{}` | No |

`queue` attributes, with the ranges from the `aws_sqs_queue` argument reference:

| Attribute | Default | Range or values |
| --- | --- | --- |
| `fifo_queue` | `false` | DLQ always matches |
| `content_based_deduplication` | `false` | FIFO only |
| `deduplication_scope` | `null` (AWS default `queue`) | `messageGroup`, `queue`; FIFO only |
| `fifo_throughput_limit` | `null` (AWS default `perQueue`) | `perQueue`, `perMessageGroupId`; FIFO only |
| `visibility_timeout_seconds` | `30` | 0 to 43200. Set above the consumer's worst-case processing time. The DLQ copies it. |
| `message_retention_seconds` | `604800` (7 days) | 60 to 1209600 (14 days) |
| `max_message_size` | `262144` | 1024 to 1048576. The DLQ copies it. |
| `delay_seconds` | `0` | 0 to 900. The DLQ uses 0. |
| `receive_wait_time_seconds` | `20` (long polling) | 0 to 20. The DLQ copies it. |
| `kms_data_key_reuse_period_seconds` | `300` | 60 to 86400. Trades KMS cost against key refresh. |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Source queue ID (the provider sets it to the queue URL). | No |
| `arn` | Source queue ARN. | No |
| `name` | Source queue name. | No |
| `queue_url` | Source queue URL. Module-specific: the SQS endpoint producers and consumers call, under an explicit name. | No |
| `dlq_arn` | DLQ ARN, or `null`. Module-specific. | No |
| `dlq_url` | DLQ URL for inspection and redrive, or `null`. Module-specific. | No |
| `kms_key_arn` | Created key ARN, or the ARN read from `kms.key_id`. Null when `kms.create = false`. | No |
| `alarm_arns` | Map of alarm key to ARN; empty when alarms are off. | No |
| `consumer_policy_arns` | Map of `event_sources` key to consumer policy ARN. Module-specific. | No |

No `role_arn` (no role is created), no `endpoint` (`queue_url` is the endpoint), no
`backup_plan_arn` (no backup plan, see below).

## Defaults (one set for every environment)

`environment` labels the resources. It changes no default, so there is no prod switch. A stack that
needs stricter values for prod sets them explicitly.

| Setting | Default | Override |
| --- | --- | --- |
| Alarm actions | None unless `alarms.sns_topic_arn` is set | `alarms.sns_topic_arn` |
| Dead-letter queue | Always on | Not configurable |
| DLQ retention (recovery window) | 7 days (maximum 14) | `dlq.message_retention_seconds` |
| Source queue retention | 7 days (maximum 14) | `queue.message_retention_seconds` |
| KMS key rotation | On; not an input | none |
| KMS deletion window | 30 days | `kms.deletion_window_in_days` (7 to 30) |
| Deletion protection | Not applicable | none |
| Multi-AZ | Not applicable | none |
| TLS minimum | Not configurable | none |

- **Deletion protection.** `aws_sqs_queue` has no deletion protection argument and SQS has no
  such feature. Protect a queue in the calling stack with `prevent_destroy`, or with an SCP that
  denies `sqs:DeleteQueue`.
- **TLS minimum.** SQS has no queue-level TLS version setting. The module enforces TLS with
  `aws:SecureTransport`; the TLS version is negotiated by the SQS endpoint.

## Alarms

Keys are stable and are never renamed without a `moved` block. Default thresholds live in
`local.alarm_thresholds`; override one with `alarms.thresholds`, skip one with `alarms.disabled`.
Unknown keys fail validation.

| Key | Queue | Metric (AWS/SQS) | Statistic / period | Default threshold | Fires when | What to do |
| --- | --- | --- | --- | --- | --- | --- |
| `dlq_visible_messages` | DLQ | `ApproximateNumberOfMessagesVisible` | Maximum / 60 s, 1 of 1 | `0` | `> 0` | Read the consumer's errors, fix the cause, redrive the DLQ to the source queue. |
| `queue_oldest_message_age` | Source | `ApproximateAgeOfOldestMessage` | Maximum / 60 s, 15 of 15 | `900` s | `>= threshold` | Check consumer health, scale consumers, look for a poison message. |

`treat_missing_data = "notBreaching"`, because SQS stops publishing metrics for an inactive
queue. The `dlq_visible_messages` alarm stays in `ALARM` until the DLQ is drained, which is
intended. AWS recommends setting the age threshold 50% above the maximum expected processing
time; 900 s is a starting point, so tune it per workload. The DLQ alarm always exists, because the DLQ is always created.

## Backup and recovery

SQS has no native backup or point-in-time recovery, and AWS Backup does not list SQS among its
supported resources. The module therefore creates no AWS Backup plan or vault, and takes no
`backup.vault` or `backup.vault_arn` input; an input that changed nothing would mislead. The
recovery mechanism is the DLQ:

- Messages that fail `dlq.max_receive_count` times move to the DLQ, which keeps them for
  `dlq.message_retention_seconds` (default 7 days, configurable up to the 14-day maximum).
- A message keeps its original enqueue time in the DLQ, so the DLQ's retention must be at least
  the source queue's. A precondition enforces this.
- **Restore procedure.** Fix the consumer, then redrive: SQS console, DLQ, "Start DLQ redrive"
  to the source queue, or the `StartMessageMoveTask` API against the DLQ ARN
  (`dlq_arn` output). The redrive allow policy (`byQueue`, this source queue only) keeps other
  queues from using the DLQ.
- Schedule a restore test: send a message the consumer rejects, confirm it reaches the DLQ and
  the alarm fires, redrive it and confirm it is processed.

Messages that are never processed and never fail (no consumer) expire from the source queue
after `queue.message_retention_seconds`. The `queue_oldest_message_age` alarm is the warning.

## High availability and resilience

`aws_sqs_queue` exposes no multi-AZ or replica setting, so there is no `ha` object (standard
3.5 applies where the service supports it). For this module the resilience controls are the
DLQ, the alarms and the retention window. Regional failover needs a second queue in another
region through an aliased provider in the stack; this module does not do it.

Failure modes:

| What fails | Signal | Operator action |
| --- | --- | --- |
| Consumer throws on a message | `dlq_visible_messages` | Fix and redrive |
| Consumers stopped or too slow | `queue_oldest_message_age` | Scale or restart consumers |
| Visibility timeout shorter than processing | Duplicate processing, then DLQ arrivals | Raise `queue.visibility_timeout_seconds` |
| Key disabled or key policy missing a grant | Producers get `KMS.*` errors, consumers cannot decrypt; age alarm | Re-enable the key, fix the grant |
| Producer not in `producers` | `AccessDenied` on `SendMessage` at the producer | Add it to `producers` |

`dlq.max_receive_count` defaults to 5. The standard sets 3 as the minimum; AWS re:Post advises
at least 5 for Lambda consumers so throttled or briefly failing invocations get more attempts.

## Quotas a developer can hit

- Queue name: 80 characters including `-dlq`. A precondition checks the DLQ name.
- In-flight messages: about 120,000 for standard queues (`OverLimit` on short polling) and
  120,000 for FIFO queues (no error, processing stalls).
- Long polling wait: 20 seconds maximum. Delay: 15 minutes maximum.
- Message size: 1 MiB maximum (`queue.max_message_size`).
- Redrive allow policy `byQueue`: up to 10 source queues per DLQ (this module uses 1).

## Contracts

- **`producers`** writes the source queue policy (`sqs:SendMessage` only) and, when the module
  creates the key, the key policy statements each producer type needs. Same-account roles work
  from the queue policy alone; cross-account producer roles also need an IAM policy in their own
  account.
- **`event_sources`** writes one managed IAM policy per consumer and attaches it to the role
  (the role name is parsed from the ARN, path included) when the role is in this account. For a
  role in another account the module does not attach it: attach `consumer_policy_arns[key]` there.
  The module still adds the consumer to the queue policy and the key policy so cross-account
  access works.
- Every role or topic in the key policy must exist before the key policy is written; KMS rejects
  a policy whose principal does not exist. A role created in the same apply can hit IAM
  eventual consistency on the first run.
- For an existing key (`kms.key_id` set), grants on the key are the caller's responsibility.
- **EventBridge key statement.** The AWS SQS key management page shows the EventBridge
  statement without a condition, so the module adds none. SNS is scoped by
  `aws:SourceAccount`, as in the SQS least-privilege guide.

## Design record (standard 8 and 8a.0)

| Step | Record |
| --- | --- |
| 1. Scope | See Architecture. Primary resource `aws_sqs_queue`. |
| 2. Provider argument reference | `website/docs/r/` in `hashicorp/terraform-provider-aws`: `sqs_queue`, `sqs_queue_policy`, `sqs_queue_redrive_policy`, `sqs_queue_redrive_allow_policy`, `cloudwatch_metric_alarm`, `kms_key`, `kms_alias`, `iam_policy`, `iam_role_policy_attachment`; `website/docs/d/`: `kms_key`, `region`, `caller_identity`, `partition`. |
| 3. Pinned provider schema | **Not run.** Run `terraform providers schema -json` against `>= 6.0.0` before release. |
| 4. Dependency graph | See the resource table. No stateful resource owned by another module is created. |
| 5. AWS guidance | See References. |
| 6. Baseline | alarms with 2 keys; DLQ as recovery (no AWS Backup); `kms` key_id or created; no `ha`; section 4 outputs. |
| 7. Integrations | `producers`, `event_sources`. |
| 8. Region | None needed; no region-bound feature. |
| 9. Tests and examples | `tests/unit.tftest.hcl` (mock provider), `examples/minimal`, `examples/complete`. `tests/integration.tftest.hcl` is not written yet. |

Provider version validated against: **none yet** (see the note at the top).

## References

- SQS dead-letter queues: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html>
- DLQ retention must exceed source retention (enqueue timestamp is kept): <https://docs.aws.amazon.com/help-panel/AWSSimpleQueueService/latest/console/hp-createq-config-retention.html>
- `maxReceiveCount` of at least 5 for Lambda consumers: <https://repost.aws/knowledge-center/lambda-retrying-valid-sqs-messages>
- DLQ redrive to source queues and alarming on DLQ arrivals: <https://aws.amazon.com/blogs/compute/introducing-amazon-simple-queue-service-dead-letter-queue-redrive-to-source-queues/>
- Redrive allow policy (`byQueue`, up to 10 source queues): <https://docs.aws.amazon.com/cdk/api/v2/docs/aws-cdk-lib.aws_sqs.CfnQueueProps.html>
- SQS key management and service event sources in the key policy: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-key-management.html>
- Least-privilege policies for encrypted queues (SNS key statement, TLS deny): <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-least-privilege-policy.html>
- Encryption at rest: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-server-side-encryption.html>
- Well-Architected SQS, security (`aws:SecureTransport`): <https://aws.amazon.com/blogs/compute/implementing-aws-well-architected-best-practices-for-amazon-sqs-part-2/>
- Well-Architected SQS, reliability (age-of-oldest-message alarm): <https://aws.amazon.com/blogs/compute/implementing-aws-well-architected-best-practices-for-amazon-sqs-part-1/>
- CloudWatch recommended alarms for SQS: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Best_Practice_Recommended_Alarms_AWS_Services.html>
- In-flight message limits: <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html>
- FIFO quotas (name length, in-flight): <https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/quotas-fifo.html>
- AWS Backup supported resources (no SQS): <https://docs.aws.amazon.com/aws-backup/latest/devguide/whatisbackup.html>
- KMS key policies and the default key policy: <https://docs.aws.amazon.com/kms/latest/developerguide/key-policies.html>
