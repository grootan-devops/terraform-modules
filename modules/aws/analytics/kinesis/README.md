# Amazon Kinesis Data Streams Module

A stream for live data: many apps write records, and several apps read the same records, each at its own pace. Records stay for 24 hours or longer, so a reader can stop and catch up.

With only the required inputs you get an encrypted stream that grows with the load, keeps records for 24 hours, and that only roles of this account with their own rights can use.

### Architecture & Managed Resources

```mermaid
flowchart LR
  writers[Apps, DynamoDB, log groups] -->|producer_policy_json| stream["aws_kinesis_stream.this"]
  key[security/kms] -->|kms_key_arn| stream
  allow[allow] --> policy["aws_kinesis_resource_policy.stream"] --> stream
  stream --> consumer["aws_kinesis_stream_consumer.this[label]"]
  consumer --> cpolicy["aws_kinesis_resource_policy.consumer[label]"]
  stream -->|arn| shared[compute/lambda, eventbridge/pipe, analytics/firehose, analytics/glue]
  consumer -->|consumer_arns| fast[Readers with their own speed]
  stream --> alarms[module.alarms]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_kinesis_stream.this` | Always | The inputs below |
| `aws_kinesis_stream_consumer.this["<label>"]` | One per entry | `consumers` |
| `aws_kinesis_resource_policy.stream[0]` | When somebody is named | `allow`, `consumers[*].principal_arns` |
| `aws_kinesis_resource_policy.consumer["<label>"]` | When somebody is named | `consumers[*].principal_arns` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Several readers of the same live data | This module |
| Only to store live data in S3 or tables | [`analytics/firehose`](../firehose/README.md) alone. It needs no stream |
| Each message done once by one worker | [`integration/sqs`](../../integration/sqs/README.md) |
| A load that you do not know | `capacity` as it is: on demand |
| A steady, known load | `capacity = { mode = "provisioned", shards = <number> }`, often cheaper |
| A third reader, or a very fast one | `consumers` |
| Time to repair a reader over a weekend | `retention_hours = 72` |

#### Capacity

| Mode | Grows | Price |
| --- | --- | --- |
| On demand (default) | By itself, up to double the highest load of the last 30 days | For each stream and hour, and each GB |
| On demand with Advantage | The same, and `warm_mib_per_second` makes it ready for a known peak | No price for a stream and cheaper GB, but the **account** pays for at least 25 MiB per second in and out |
| Provisioned | Only when you change `shards` | For each shard and hour, and for records written |

- One shard takes 1 MB or 1,000 records per second, and gives 2 MB per second to all shared readers together.
- **On-demand Advantage is a setting of the whole account and Region**, not of a stream, so this module does not turn it on. Without it AWS refuses `warm_mib_per_second` and more than 20 consumers. Remove `warm_mib_per_second` before you turn it off.
- With `provisioned`, raise or lower `shards` in steps of at most double or half. Shards do not change by themselves: AWS has no auto scaling for them, so use `on_demand` for a load that changes.
- A partition key that most records share fills one shard while the others are empty. `shard_metrics` shows it.

#### Readers

| Reader | Pass |
| --- | --- |
| `compute/lambda` | `arn`, or `consumer_arns["<label>"]`, in `event_sources` |
| `integration/eventbridge/pipe`, `analytics/firehose` | `arn` as the source, with the key |
| `analytics/glue` streaming job | `arn` in `access.stream_arns`, and the key in `access.kms_key_arns` |
| An app of yours | `reader_policy_json`, or `consumer_policy_jsons["<label>"]`, in its role. The Kinesis Client Library also needs a DynamoDB table and CloudWatch metrics |

Shared readers divide the speed of a shard and at most 5 reads per second. From the third reader on, use `consumers`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `allow` or `consumers[*].principal_arns`, only with your own key. The other role needs the same right in its own policy, and a statement in your key policy, as in the complete example |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Let a reader write to a second stream, or let the apps write to both |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| [Queues](https://docs.aws.amazon.com/streams/latest/dev/queues-overview.html) on a stream | Console or AWS CLI | `integration/sqs`. A queue counts as one of the consumers |
| Streaming tables and delivery to S3 | Console or AWS CLI | `analytics/firehose` |
| Splitting or joining single shards | AWS CLI | `on_demand` |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_kinesis_account_settings` (On-demand Advantage) | It commits the whole account to a minimum price, so it does not belong into the module of one stream |
| No encryption (`NONE`) | The key of AWS needs no rights and no set-up |
| Shared key aliases | The ARN of the key is clear in every plan |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `application`, `environment`, `name` | **The plan stops.** A new name would delete the stream with its records |
| Lower `retention_hours` | Older records are gone at once |
| `capacity.mode` | In place, at most twice in 24 hours |
| `encryption`, `kms_key_arn` | In place, for new records. Keep the old key until the old records are gone |
| A label of `consumers` | A new consumer with a new ARN |
| Everything else | In place |

A new stream exists for some seconds before its encryption is on. Start the writers after the apply.

### Security & Compliance Guardrails

- Records are always encrypted. Every call uses HTTPS.
- The policies in the outputs name only this stream, and allow the key only for this stream.
- AWS does not accept `*` or AWS services in the policy of a stream, and the module refuses them at plan.

#### Key policy

A key of `security/kms` needs nothing more for roles of this account. For another account add `key_policy_statements` with `kms:Decrypt` for readers and `kms:GenerateDataKey` for writers, and the condition `kms:EncryptionContext:aws:kinesis:arn`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS: **a destroy deletes the stream with its records.** It stops only when others have registered consumers (`delete_with_consumers = false`). A new name stops at plan. |
| Backup | Not supported. `retention_hours` is the time to read again. For a copy for ever send the records to S3 with `analytics/firehose`. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS. |
| Encryption in transit | Always. |
| Logging | Kinesis writes no logs. Changes of settings are in CloudTrail. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | The module makes no role. It gives you policies for yours. |
| Public access | None. Other accounts get in only through `allow` and `consumers`. |
| High availability | AWS keeps each record in three zones. |
| Secrets | None. |
| Cost | A price for each stream or shard and hour, also without records: [prices](https://aws.amazon.com/kinesis/data-streams/pricing/). `consumers`, more than 24 hours and `shard_metrics` cost extra. |

#### Alarms

Each alarm fires after 5 minutes. Thresholds of `iterator_age` and `<label>_behind` are in milliseconds.

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `iterator_age` | Half of `retention_hours` | Look at the errors of the reader, or raise `retention_hours` |
| `<label>_behind`, for each of `consumers` | Half of `retention_hours` | The same |
| `write_throttles` | 1 refused record in each minute | Spread the partition keys, try again later, or add shards |
| `read_throttles` | 1 refused read in each minute | Use `consumers`, or add shards |
| `failed_records` | 1 record in each minute | Let the writers send failed records again |
| `put_success`, `get_success` | Below 0.99 | Look at rights, key and full shards |
| `write_capacity`, `read_capacity`, with `provisioned` | 80 percent of all shards | Add shards. One full shard shows only in `write_throttles` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: Kinesis Data Streams is on none of the AWS lists of ending services (only Kinesis Data Analytics for SQL is), and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "events"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}
```

### Complete Production Example

A stream with fixed shards, a writer, a shared reader, a fast reader, a partner in another account and alarms.

These cannot be combined: `warm_mib_per_second` and `shards`; `encryption = "aws_key"` and other accounts.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    partner = {
      actions    = ["kms:Decrypt"]
      principals = { AWS = ["arn:aws:iam::444455556666:role/partner"] }
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:kinesis:arn", values = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-events"] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { write-events = { json = module.events.producer_policy_json } }
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { read-events = { json = module.events.reader_policy_json } }
}

module "fraud_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "fraud"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { read-events = { json = module.events.consumer_policy_jsons["fraud"] } }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "events"
  tags                  = { Team = "data" }
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  capacity              = { mode = "provisioned", shards = 4 }
  retention_hours       = 72
  max_record_kib        = 2048
  delete_with_consumers = false
  shard_metrics         = ["IncomingBytes", "WriteProvisionedThroughputExceeded"]

  consumers = {
    fraud   = {}
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/partner"] }
  }

  allow = {
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/partner"], access = "read" }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["get_success"]
    thresholds    = { write_capacity = 70, iterator_age = 3600000 }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. Letters, digits, _, . and -. A change needs a new stream, so the plan stops for a stream that exists. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _, . and -. A change needs a new stream, so the plan stops for a stream that exists. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `encryption` | Encryption of the records: customer_key (default) uses kms_key_arn, aws_key uses the key alias/aws/kinesis of AWS, which other accounts cannot use. A change works while the stream runs and counts for new records. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the records, in the same account and Region. Who writes needs kms:GenerateDataKey and who reads kms:Decrypt; the policies in the outputs have both. Needed with encryption customer_key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `capacity` | How the stream grows. mode on_demand (default) follows the load and is paid by use. warm_mib_per_second keeps it ready for a known peak, and works only when the account has On-demand Advantage. mode provisioned has a fixed number of shards, each for 1 MB per second in and 2 MB out, paid per hour. AWS allows two changes of mode in 24 hours. | `object({...})` | `{}` | No |
| `retention_hours` | How long records stay readable, 24 (default) to 8760 hours. More than 24 costs extra. **A lower value deletes older records at once.** | `number` | `24` | No |
| `max_record_kib` | Largest record in KiB, 1024 (default) to 10240. More than 1024 is only for a few big records between small ones, and every reader must accept them. | `number` | `1024` | No |
| `delete_with_consumers` | Let a destroy delete the stream also when consumers that others registered still read it. false (default) stops the destroy then. Without such consumers a destroy always deletes the stream with its records. | `bool` | `false` | No |
| `shard_metrics` | Metrics for each shard, to find an uneven partition key. Paid for each metric and shard, so none by default: IncomingBytes, IncomingRecords, IteratorAgeMilliseconds, OutgoingBytes, OutgoingRecords, ReadProvisionedThroughputExceeded and WriteProvisionedThroughputExceeded. | `set(string)` | `[]` | No |
| `consumers` | Readers with a speed of their own (enhanced fan-out), by a label: each gets 2 MB per second from each shard. Paid. At most 20, or 50 on demand in an account with On-demand Advantage. principal_arns are roles, users or accounts (arn:aws:iam::<account>:root) that get the right in the policy of the stream; roles of this account can take consumer_policy_jsons instead. compute/lambda and other readers take the ARN from consumer_arns. | `map(object({...}))` | `{}` | No |
| `allow` | Who gets rights in the policy of the stream, by a label: principal_arns (roles, users or accounts) and access: read, write or read_write. Needed for other accounts, which also need the right in their own policy and on your key. Roles of this account can take producer_policy_json and reader_policy_json instead. | `map(object({...}))` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: iterator_age (half of retention_hours, in milliseconds), write_throttles, read_throttles and failed_records (1 in each of 5 minutes), put_success and get_success (0.99), write_capacity and read_capacity (80 percent, only with provisioned), and <label>_behind for each of consumers (half of retention_hours, in milliseconds). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the stream, which is its ARN. | No |
| `arn` | ARN of the stream, for event_sources of compute/lambda, integration/eventbridge/pipe, the source of analytics/firehose, access.stream_arns of analytics/glue and kinesis_stream of database/dynamodb. It is ready before the policy, so that the policy can name roles that use this ARN. | No |
| `name` | Name of the stream, for writers that take a name and not an ARN. | No |
| `consumer_arns` | Label of each consumer to its ARN. A reader takes it in place of the ARN of the stream. Empty without consumers. | No |
| `producer_policy_json` | IAM policy for a role that writes records, with the key. Attach it with inline_policies of security/iam/role. | No |
| `reader_policy_json` | IAM policy for a role that reads records and shares the speed with other readers, with the key. Attach it with inline_policies of security/iam/role. | No |
| `consumer_policy_jsons` | Label of each consumer to the IAM policy of the role that reads with it, with the key. Attach it with inline_policies of security/iam/role. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| The apply fails with more than 5 new consumers | AWS makes only 5 at the same time | Apply again |
| `warm_mib_per_second` is refused | The account has no On-demand Advantage | Remove it, or turn Advantage on for the account |
| Every plan changes `warm_throughput_mib_ps` | AWS is still scaling, and the provider reads the current value | Wait some minutes |
| A writer gets `AccessDenied` for KMS | No `kms:GenerateDataKey` | `producer_policy_json` |
| A destroy says that consumers exist | Somebody else registered one | Remove it, or set `delete_with_consumers = true` |

[Quotas](https://docs.aws.amazon.com/streams/latest/dev/service-sizes-and-limits.html): 50 on-demand streams in an account and 1,000 to 20,000 shards by Region (both can be raised), 20 consumers for a stream, 20 KB for a policy.

### Sandbox test

`tests/sandbox` makes a key and a stream, shares it with a role and two consumers, then changes key and mode. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_principal_arn=<ARN of an IAM role>`.
- It changes the mode once. A second run in 24 hours uses a new stream, so it works.
- The key stays in "Pending deletion" for 7 days.
- It writes no records, and does not test another account or On-demand Advantage.

## AWS References

- Modes: https://docs.aws.amazon.com/streams/latest/dev/how-do-i-size-a-stream.html
- Retention: https://docs.aws.amazon.com/streams/latest/dev/kinesis-extended-retention.html
- Big records: https://docs.aws.amazon.com/streams/latest/dev/large-records.html
- Consumers: https://docs.aws.amazon.com/streams/latest/dev/enhanced-consumers.html
- Policies: https://docs.aws.amazon.com/streams/latest/dev/controlling-access.html
- Keys: https://docs.aws.amazon.com/streams/latest/dev/permissions-user-key-KMS.html
- Metrics: https://docs.aws.amazon.com/streams/latest/dev/monitoring-with-cloudwatch.html
