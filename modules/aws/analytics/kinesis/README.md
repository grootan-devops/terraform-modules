# AWS Kinesis Data Streams Module

Creates one Kinesis data stream encrypted with the caller's customer managed KMS key, its
enhanced fan-out consumers, the stream and consumer resource policies built from role ARN maps,
identity policy JSON for producer and reader roles, and optional CloudWatch alarms. On-demand
capacity by default; provisioned capacity with a fixed shard count on request.

### Architecture & Managed Resources

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_kinesis_stream.this` | Owned | Always. Name `<application>-<environment>-<name>`, `encryption_type = "KMS"`, retention fixed at 24 hours |
| `aws_kinesis_stream_consumer.this` | Owned | One per `consumers` key. Named `<application>-<environment>-<name>-<key>` (standard 12 sub-resource suffix); the `Name` tag is the same |
| `aws_kinesis_resource_policy.stream` | Owned | Any of `producer_role_arns`, `consumer_role_arns` or a consumer's `role_arns` is non-empty |
| `aws_kinesis_resource_policy.consumer` | Owned | One per consumer whose `role_arns` is non-empty |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned | Always called; creates alarms only when `alarms.create = true` |
| `data.aws_kms_key.this`, `data.aws_caller_identity.current`, `data.aws_partition.current` | Read | Always: the inline key check and the role ARN check |
| KMS key, key policy, alias, grant | Referenced (`kms_key_arn`) | Never created. Create the key with `security/kms` |
| Producer, reader and consumer IAM roles | Referenced (role ARN maps) | Never created or modified. Create them with `security/iam/role` |
| SNS topic for alarms | Referenced (`alarms.sns_topic_arn`) | Never created |

![analytics/kinesis architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). Data flow in text form:

```text
producers (IAM roles) --PutRecord(s)--> [ stream: KMS (caller key), 24 h, on-demand | provisioned ]
                                              |-- shared throughput --> readers (IAM roles)
                                              '-- consumers[*] <stream>-<key> (enhanced fan-out) --> roles
stream policy: Producers, Consumers, EnhancedFanOutConsumers   consumer policy: per consumer
alarms (optional): AWS/Kinesis metrics per stream and per consumer --> SNS topic (caller)
```

Out of scope: Kinesis Video Streams, Amazon Data Firehose (`analytics/firehose`), Managed Service
for Apache Flink, `aws_kinesis_account_settings` (account-wide), VPC endpoints, cross-account and
organization access, and the paid or premium options the owner rule excludes: extended and
long-term retention (above 24 hours), the On-demand Advantage account mode and warm throughput.

Switches: there is no top-level `create`. The stream is always created. Consumers exist only when
listed in `consumers`. Resource policies exist only when a role map is non-empty. Alarms are off
until `alarms.create = true`.

#### Backup and recovery

AWS Backup does not support Kinesis Data Streams, so the module creates no backup plan or vault
(exempt under module standard 03 section 3.2). The recovery control is the retention window,
fixed at 24 hours (longer retention is a paid option the module does not offer): a reader
recovers by re-reading from `TRIM_HORIZON` or `AT_TIMESTAMP` within that window. Records older
than 24 hours are gone, so a reader outage longer than that loses data.
Restore test: replay a known time range from `AT_TIMESTAMP` in a sandbox stream and compare record
counts.

#### High availability

There is no `ha` input. Kinesis Data Streams is a Regional service with no Availability Zone
setting; AWS manages the replication of stream data. The HA controls are the capacity mode, the
retention window and the alarms. Multi-Region replication is not offered by the service and is
not built here.

#### Failure modes

| Failure | Effect | Alarm key | Operator action |
| --- | --- | --- | --- |
| Readers fall behind | Records expire unread after 24 hours | `iterator_age`, `<consumer>_millis_behind_latest` | Scale readers; move busy readers to enhanced fan-out; add shards (provisioned) |
| Write throttling | Producers get `ProvisionedThroughputExceededException` | `write_throttled`, `put_record_success`, `put_records_success` | Spread partition keys; retry with backoff; raise `capacity.shard_count` |
| Read throttling | `GetRecords` fails | `read_throttled`, `get_records_success` | Fewer shared readers; enhanced fan-out consumers; more shards |
| Key disabled, scheduled for deletion, or key access removed | Every read and write fails | `put_record_success`, `put_records_success`, `get_records_success` | Re-enable the key or restore the role's KMS permission |
| Stream renamed (`application`, `environment` or `name` changed) | Stream replaced; all data lost | none | Do not rename a stream that holds data |

### Security & Compliance Guardrails

- **Encryption at rest is mandatory.** `encryption_type` is always `KMS` with the caller's key
  (`kms_key_id` is the key ARN read back from the key check). There is no `NONE` option and no
  fallback to the AWS managed `alias/aws/kinesis` key.
- **Inline key check** (module standard 03 section 3.3, in `data.tf`): the key must be enabled,
  customer managed, `key_spec` `SYMMETRIC_DEFAULT` (the only allowed spec), `key_usage`
  `ENCRYPT_DECRYPT`, and in the caller's account. `kms_key_arn` accepts a key ARN or key ID, never
  an alias.
- **Unencrypted window at create.** The provider calls `CreateStream` and then
  `StartStreamEncryption`. Records written between the two calls are not encrypted. Do not point
  producers at the stream until the apply finishes.
- **Least-privilege resource policies.** Statements name IAM role ARNs only, never `*`, never a
  service principal. Producers: `kinesis:DescribeStreamSummary`, `kinesis:ListShards`,
  `kinesis:PutRecord`, `kinesis:PutRecords`. Consumers (shared throughput):
  `kinesis:DescribeStreamSummary`, `kinesis:GetRecords`, `kinesis:GetShardIterator`,
  `kinesis:ListShards`. EnhancedFanOutConsumers on the stream: `kinesis:DescribeStreamSummary`,
  `kinesis:ListShards`; on the consumer: `kinesis:DescribeStreamConsumer`,
  `kinesis:SubscribeToShard`. Every policy sets `Version = "2012-10-17"`.
- **Same account and partition only.** Role ARNs must match the caller's account and partition,
  checked before the policy is written. Cross-account access is not supported.
- **No TLS-only deny.** Such a statement needs a wildcard principal; the Kinesis API is HTTPS only.
- **Identity policies are outputs, never attached.** The module attaches nothing to any role.
  `DescribeStream` cannot be granted through a Kinesis resource policy; a reader that calls it
  (older clients) needs it in its own identity policy.
- **No IAM role is created**, so the module takes no `permissions_boundary_arn` (module standard
  03 section 3.4). It writes only resource policies and policy JSON outputs.
- **No secrets** are taken or stored. No output is sensitive.
- **Deployer permissions.** On create the provider calls `IncreaseStreamRetentionPeriod` even
  though retention stays at the 24-hour default, so the principal that runs Terraform needs
  `kinesis:IncreaseStreamRetentionPeriod` on the stream in addition to the create, tag, encryption
  and resource-policy actions.
- AWS security best practices for the service:
  <https://docs.aws.amazon.com/streams/latest/dev/security-best-practices.html>.

#### Key policy statements (caller side, `security/kms`)

The module changes no key policy. With `security/kms` the key policy always keeps the account
root statement, so a same-account role that carries the module's identity policy JSON needs no
key-policy edit. Attach:

| Principal | Key actions | Condition | How |
| --- | --- | --- | --- |
| Producer roles | `kms:GenerateDataKey` | `StringEquals` `kms:EncryptionContext:aws:kinesis:arn` = stream ARN | `producer_policy_json` on the role |
| Shared-throughput reader roles | `kms:Decrypt` | same | `consumer_policy_json` on the role |
| Enhanced fan-out consumer roles | `kms:Decrypt` | same | `consumer_efo_policy_json[<consumer>]` on the role |
| The principal that runs Terraform | `kms:DescribeKey` (the plan-time key check) | none | its own deployment policy |
| Stream administrators (the principal that creates, updates or deletes the stream, usually the one that runs Terraform) | `kms:List*`, `kms:DescribeKey*` (AWS's stream administrator permissions) | none | its own deployment policy |

Open question (spec O8, sandbox step M10): which further KMS actions, if any, the principal that
calls `StartStreamEncryption` needs on the key is not confirmed. The rows above list what AWS
documents; the sandbox CloudTrail step records the actual calls.

No `kinesis.amazonaws.com` service-principal statement is needed. If the caller prefers key-policy
grants instead of identity policies, add the same actions and condition for those role ARNs in
`security/kms` (`key_user_arns` grants broader key-user actions). Do not name roles in the key
policy in the same apply that creates them: IAM eventual consistency can fail the first apply
with an invalid-principal error; apply again once the roles exist.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.9.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

Validated against `hashicorp/aws` 6.75.0 with Terraform 1.17.3. The module has no `provider`
block and no `region` input: the calling stack's provider sets the Region.

| Child module | Source |
| --- | --- |
| `alarms` | `observability/cloudwatch/alarm` in this repository |

## Usage Examples

### Minimal Working Example

```hcl
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "events"
}

module "kinesis" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

```hcl
module "kinesis" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn

  tags = {
    DataClassification = "internal"
  }

  capacity = {
    mode        = "provisioned"
    shard_count = 4
  }

  stream = {
    max_record_size_in_kib    = 2048
    shard_level_metrics       = ["IncomingBytes", "OutgoingBytes", "IteratorAgeMilliseconds"]
    enforce_consumer_deletion = false
  }

  producer_role_arns = {
    api = module.producer_role.arn
  }

  consumer_role_arns = {
    reader = module.reader_role.arn
  }

  consumers = {
    analytics = {
      role_arns = { analytics = module.analytics_role.arn }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    disabled      = ["put_record_success"]
    thresholds = {
      iterator_age                   = 3600000
      analytics_millis_behind_latest = 600000
    }
  }
}

module "reader_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "events-reader"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { kinesis-reader = module.kinesis.consumer_policy_json }
}
```

The full stack, with the key and all three roles, is in `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the stream name and the `Application` tag. `^[A-Za-z0-9_.-]+$` | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only; no default depends on it | `string` | **Required** | Yes |
| `name` | Stream name suffix. `^[A-Za-z0-9_.-]+$`; `<application>-<environment>-<name>` at most 128 characters, not truncated. Changing it replaces the stream | `string` | **Required** | Yes |
| `kms_key_arn` | Key ARN or key ID of the customer managed key that encrypts the stream. No alias. Checked at plan: enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account | `string` | **Required** | Yes |
| `tags` | Caller tags, at most 46 distinct keys counting the 4 mandatory tags, no `aws:` prefix. The mandatory tags win | `map(string)` | `{}` | No |
| `capacity` | `mode` (`on_demand` or `provisioned`, default `on_demand`); `shard_count` (null in on-demand; a whole number >= 1 in provisioned) | `object({...})` | `{}` | No |
| `stream` | `max_record_size_in_kib` (null or 1024 to 10240, default null); `shard_level_metrics` (subset of the seven shard-level metrics, no `ALL`, default `[]`, so off; enhanced shard-level metrics are billed separately as CloudWatch custom metrics); `enforce_consumer_deletion` (default `false`). Retention is not an input: it is fixed at 24 hours | `object({...})` | `{}` | No |
| `producer_role_arns` | Label to IAM role ARN (same account and partition). Producers statement in the stream policy | `map(string)` | `{}` | No |
| `consumer_role_arns` | Label to IAM role ARN (same account and partition). Consumers statement in the stream policy (shared throughput) | `map(string)` | `{}` | No |
| `consumers` | Enhanced fan-out consumers. Key `^[a-z][a-z0-9_]{0,39}$`, at most 20; the consumer is named `<application>-<environment>-<name>-<key>`, at most 128 characters. `role_arns`: label to IAM role ARN. All role maps together at most 100 entries | `map(object({ role_arns = optional(map(string), {}) }))` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn` (default null), `disabled` (alarm keys to skip), `thresholds` (alarm key to number). Unknown keys fail | `object({...})` | `{}` | No |

Plan-time checks (module standard 08 section 8.9). Each has a negative unit test.

| Check | Rule |
| --- | --- |
| V1 | `environment` is `dev`, `staging` or `prod` |
| V2 | `application` and `name` match `^[A-Za-z0-9_.-]+$` |
| V3 | `tags` plus the 4 mandatory tags at most 46 distinct keys; no key starts with `aws:` |
| V4 | `kms_key_arn` is a key ARN or key ID (standard 03 section 3.3) |
| V5 | `capacity.mode` is `on_demand` or `provisioned` |
| V7 | `stream.max_record_size_in_kib` is null or a whole number from 1024 to 10240 |
| V8 | `stream.shard_level_metrics` is a subset of `IncomingBytes`, `IncomingRecords`, `OutgoingBytes`, `OutgoingRecords`, `WriteProvisionedThroughputExceeded`, `ReadProvisionedThroughputExceeded`, `IteratorAgeMilliseconds` |
| V9 | Every role map value is an IAM role ARN |
| V10 | `consumers` keys match `^[a-z][a-z0-9_]{0,39}$` |
| V11 | At most 20 `consumers` |
| X1 | `on_demand` takes no `shard_count` |
| X2 | `provisioned` needs a whole `shard_count` >= 1 |
| X4 | `<application>-<environment>-<name>` at most 128 characters |
| X5 | `alarms.thresholds` and `alarms.disabled` keys are known alarm keys (consumer keys included); thresholds >= 0, the `*_success` keys at most 1; `sns_topic_arn` is an SNS topic ARN |
| X6 | All role maps together at most 100 entries |
| X7 | Each consumer name `<application>-<environment>-<name>-<key>` at most 128 characters (no truncation) |
| L2 | Every role ARN is in the caller's account and partition (precondition on the stream policy) |
| L3 | Each resource policy is at most 20480 bytes (one precondition on the stream policy, one on each consumer policy). A consumer policy is longer than the stream policy's matching statement (longer resource ARN and action names), so it can exceed the limit on its own; each precondition has its own test |
| Key check | The five postconditions on `data.aws_kms_key.this` |

L2 and L3 run at plan when the role ARNs and the stream ARN are known, otherwise at apply. A
`check` block warns when `alarms.create = true` and `alarms.sns_topic_arn` is null. The spec's V6
(retention range) no longer exists: retention is fixed at 24 hours and is not an input.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Stream ID; equals the stream ARN | No |
| `arn` | Stream ARN (Lambda event source, Firehose source) | No |
| `stream_arn` | Same value as `arn`, for `stream_arn` contracts | No |
| `name` | Stream name `<application>-<environment>-<name>` | No |
| `kms_key_arn` | ARN of the caller's key, read back from the key check (an ARN even when a key ID was given) | No |
| `consumer_arns` | Map of `consumers` key to consumer ARN; empty when `consumers` is empty | No |
| `producer_policy_json` | Identity policy JSON for producer roles: write actions on the stream, `kms:GenerateDataKey` with the stream encryption context | No |
| `consumer_policy_json` | Identity policy JSON for shared-throughput readers: read actions on the stream, `kms:Decrypt` with the stream encryption context | No |
| `consumer_efo_policy_json` | Map of `consumers` key to identity policy JSON for that consumer's roles | No |
| `alarm_arns` | Map of alarm key to alarm ARN; empty when alarms are off | No |

## Alarms

Off by default. `alarms.create = true` creates every key below except those in `alarms.disabled`.
Namespace `AWS/Kinesis`, dimension `StreamName` (plus `ConsumerName`, the rendered consumer name
`<application>-<environment>-<name>-<key>`, for consumer keys), period 60
seconds, 5 of 5 datapoints, `treat_missing_data = notBreaching`. Alarm names are
`<application>-<environment>-<name>-<key>`. `alarms.sns_topic_arn` is the alarm and OK action.

| Key | Metric | Statistic and comparison | Default threshold |
| --- | --- | --- | --- |
| `iterator_age` | `GetRecords.IteratorAgeMilliseconds` | Maximum >= | 43200000 ms (half the fixed 24-hour retention) |
| `write_throttled` | `WriteProvisionedThroughputExceeded` | Sum >= | 1 |
| `read_throttled` | `ReadProvisionedThroughputExceeded` | Sum >= | 1 |
| `put_record_success` | `PutRecord.Success` | Average < | 0.99 |
| `put_records_success` | `PutRecords.Success` | Average < | 0.99 |
| `get_records_success` | `GetRecords.Success` | Average < | 0.99 |
| `<consumer>_millis_behind_latest` | `SubscribeToShardEvent.MillisBehindLatest` | Maximum >= | 43200000 ms (half the fixed 24-hour retention) |

`thresholds` for `iterator_age` and the consumer keys are milliseconds; the `*_success` keys are
ratios from 0 to 1. Each alarm description says what to do when it fires. Renaming a key or a
consumer recreates the alarm.

## Quotas and Limits

Not checked at plan (module standard 08 section 8.9): list them in capacity planning.
Source: <https://docs.aws.amazon.com/streams/latest/dev/service-sizes-and-limits.html>.

- Registered consumers: 20 per stream (the module caps `consumers` at 20; the higher limit needs
  On-demand Advantage, which this module does not use). The limit counts every registered
  consumer on the stream: consumers registered outside this module (for example by a KCL
  application) and Kinesis queues count against it too, so the module's 20 may not all fit.
- `RegisterStreamConsumer`: 5 transactions per second per stream, and at most 5 consumers in the
  `CREATING` state at once per stream; registering a sixth while five are creating fails with
  `LimitExceededException`. An apply that adds more than five consumers can hit this; apply
  again, or lower `-parallelism`. (The quotas page states per stream; the API reference states
  the rate per account. Plan for the lower.)
- Account shard quota and on-demand stream quota per Region. The provider compares them at plan
  when the deploying principal may call `DescribeLimits`.
- Capacity mode switches: two per stream per rolling 24 hours.
- Encryption key changes (`StartStreamEncryption`): 25 per stream per rolling 24 hours.
- Control-plane rates: `CreateStream` and `PutResourcePolicy` at 5 transactions per second per
  account. Many streams or policies in one apply can be throttled; lower `-parallelism` if they
  are.
- Resource policy size: 20 KB (checked at plan as 20480 bytes, L3).
- Retention is fixed at 24 hours, the minimum, which is included in the stream price. Extended
  (above 24 hours) and long-term (above 168 hours) retention are paid options this module does
  not offer.

## Ownership, Lifecycle and Caveats

- `application`, `environment` and `name` form the stream name, which forces a new stream: a
  rename replaces the stream and loses its data. A stream rename or a consumer key change also
  renames, and so replaces, the consumer `<application>-<environment>-<name>-<key>`.
- No deletion protection exists for Kinesis streams in the provider. Destroying the module
  deletes the stream and its data.
- `stream.enforce_consumer_deletion = true` deregisters every consumer on destroy, including
  consumers registered outside this module (for example by KCL).
- A KCL application registers its own enhanced fan-out consumer named after the application. Do
  not give a KCL application the same name as a module consumer
  (`<application>-<environment>-<name>-<key>`); whether KCL then reuses or collides with it is
  open (spec O4, sandbox step M9).
- Drift: in provisioned mode `shard_count` reads back the open shard count; reshard only through
  `capacity.shard_count`. `kms_key_id` is set as the key ARN. The module never sets warm
  throughput. The provider reads `WarmThroughput.CurrentMiBps` back into `warm_throughput_mib_ps`
  only when AWS returns it, which happens only in accounts in the On-demand Advantage mode;
  `stream.tf` ignores changes to that attribute so this read-back never plans an update. In such
  an account the same `ignore_changes` also hides warm throughput set out of band (console, CLI or
  another tool): Terraform neither shows nor reverts it, and it is billed.
- Changing `kms_key_arn` re-encrypts new records with the new key; existing records stay
  encrypted with the old key, which must stay enabled until they expire.
- Recovery after a disabled key: re-enable the key; reads and writes fail until then.

## AWS References

- Developer guide: <https://docs.aws.amazon.com/streams/latest/dev/introduction.html>
- Server-side encryption: <https://docs.aws.amazon.com/streams/latest/dev/what-is-sse.html>
- KMS key permissions for producers and consumers: <https://docs.aws.amazon.com/streams/latest/dev/permissions-user-key-KMS.html>
- Access control and resource policies: <https://docs.aws.amazon.com/streams/latest/dev/controlling-access.html>
- Enhanced fan-out consumers: <https://docs.aws.amazon.com/streams/latest/dev/enhanced-consumers.html>
- CloudWatch metrics: <https://docs.aws.amazon.com/streams/latest/dev/monitoring-with-cloudwatch.html>
- Capacity modes: <https://docs.aws.amazon.com/streams/latest/dev/how-do-i-size-a-stream.html>
- Quotas: <https://docs.aws.amazon.com/streams/latest/dev/service-sizes-and-limits.html>
- `PutResourcePolicy`: <https://docs.aws.amazon.com/kinesis/latest/APIReference/API_PutResourcePolicy.html>
- Well-Architected reliability pillar: <https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/welcome.html>
