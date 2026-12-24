# AWS EventBridge Pipe Module

Creates one pipe. It reads events from one source, such as a queue or a stream, can filter them and add data, and sends them to one
target. No Lambda function is needed in between.

With only the required inputs you get a running pipe from your source to your target, with a role that can use only these two. Its
settings are encrypted with your KMS key. Logs and alarms are off.

> One source to several targets, or events of AWS services: use [`eventbridge/event-bus`](../event-bus/README.md) or
> [`eventbridge/rules`](../rules/README.md).

### Architecture & Managed Resources

```mermaid
flowchart LR
  source["event_source: queue, stream, broker or Kafka"] -->|filters| pipe[aws_pipes_pipe.this]
  pipe -->|template| enrichment["enrichment: function, workflow or API"] --> pipe
  pipe -->|template| target["target: queue, function, bus, task ..."]
  role["module.pipe_role[0]"] -->|role_arn| pipe
  secret[Your secret] -->|login.secret_arn| pipe
  kms[security/kms] -->|kms_key_arn| pipe
  source -->|stream.dead_letter_queue| dead[Your queue or topic for failed records]
  pipe -->|pipe_logs| logs[observability/cloudwatch/log-group]
  pipe --> alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_pipes_pipe.this` | Always | `event_source`, `enrichment`, `target`, `paused`, `encryption`, `kms_key_arn` |
| `module.pipe_role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | Unless you set `role` | `connected_kms_key_arns`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.log_group[0]` ([`log-group`](../../../observability/cloudwatch/log-group/README.md)) | With `pipe_logs.create` | `pipe_logs` |
| `module.alarms` ([`alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

The pipe waits for the whole role (`depends_on`), because AWS checks the rights on the source when it creates the pipe.

#### Sources

| Source | `event_source` | Rights of the role |
| --- | --- | --- |
| SQS queue | `arn` | Read and delete messages of this queue |
| Kinesis stream | `arn`, `stream = {}` | Read this stream and its consumers. `kinesis:ListStreams` on `*` |
| DynamoDB stream | `arn` of the **stream**, `stream = {}` | Read this stream. `dynamodb:ListStreams` on `*` |
| Amazon MQ | `arn`, `broker = { engine, queue }`, `login` | `mq:DescribeBroker`, the secret, network and log rights |
| Amazon MSK, also Serverless | `arn`, `kafka = { topic }`. Without `login` it uses IAM | This cluster and topic, `kafka:GetBootstrapBrokers` on `*`, network and log rights |
| Your own Kafka, or Confluent, Redpanda and others | `kafka = { topic, bootstrap_servers }`, mostly with `login` and subnets | The secrets, log rights, and network rights with subnets |

- `filters` are up to 5 JSON patterns, and one match is enough. **A message in a queue that does not match is deleted.**
- `stream`: `starting_position` (`TRIM_HORIZON` is the oldest record), `starting_timestamp`, `retry = { max_attempts, max_age_seconds }`,
  `split_failed_batches`, `parallel_batches` and `dead_letter_queue = { arn }`, an SQS queue or an SNS topic.
- **A bad record blocks its shard** with the default `max_attempts = -1`, until the stream deletes it. Set a number and `dead_letter_queue`.
- A queue has its retries and its dead-letter queue itself. Make its visibility timeout at least six times as long as the
  pipe needs for one batch.
- `login = { type, secret_arn }` takes only the ARN of a secret. Types: `basic` for MQ; `scram_512` and `mtls` for MSK; `basic`,
  `scram_256`, `scram_512` and `mtls` for your own Kafka. What must be in it: [Kafka](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-kafka.html),
  [MSK](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-msk.html).
- MQ, MSK and Kafka in a VPC need a NAT gateway or a VPC endpoint for `pipes-data`, `lambda` and `sts`.

#### Enrichment

A step between source and target that adds data: a Lambda function, an **Express** state machine, API Gateway or an API destination. The
target gets only its answer. An empty answer, such as `{}` or `[]`, stops the event there.

#### Targets

| Target | Fields | Right of the role | Most events in one call |
| --- | --- | --- | --- |
| SQS queue | For FIFO `message_group_id`, `message_deduplication_id` | `sqs:SendMessage` | 10 |
| SNS topic, not FIFO | | `sns:Publish` | 10 |
| Lambda function | `wait_for_result`, `true` by default | `lambda:InvokeFunction` | 10,000 |
| Step Functions | `wait_for_result = true` only for Express | `states:StartExecution`, or `states:StartSyncExecution` | 10,000 |
| Kinesis stream | `partition_key`, needed | `kinesis:PutRecords` | 500 |
| Firehose stream | | `firehose:PutRecordBatch` | 500 |
| Classic event bus in the same account and Region | `event = { source, detail_type, resources, time }` | `events:PutEvents` | 10 |
| CloudWatch log group | `log = { stream_name, timestamp }` | `logs:CreateLogStream`, `logs:PutLogEvents` | 10,000 |
| API destination, API Gateway | `http = { path_value, headers, query }` | `events:InvokeApiDestination`, `execute-api:Invoke` | 1 |
| ECS task: `arn` is the cluster | `task`, needed | `ecs:RunTask` only in this cluster, `iam:PassRole` for `role_arns` | 1 |
| Batch: `arn` is the job queue | `job`, needed | `batch:SubmitJob` | 1 |
| Redshift cluster or workgroup | `sql`, needed | `redshift-data:` to run statements, and the secret | 1 |
| SageMaker pipeline | `pipeline_parameters` | `sagemaker:StartPipelineExecution` | 1 |

- **A pipe cannot send to the new Custom Event Bus** (`event-busv2`), only to a Classic one.
- `batch_size` is by default 10 for a queue and 100 for other sources, or the most that the target takes. Too much fails at plan.
- **Lambda and Step Functions always get a JSON array**, also for one event.
- `wait_for_result = false`: the pipe does not see errors of the function, and does not try again.
- AWS does not list the rights that each target needs. Those in the table come from the API call that AWS describes, and are not
  confirmed before the sandbox test.

#### Templates

`template` in `enrichment` and `target` changes the event: `{"id": <$.body.id>, "pipe": <aws.pipes.pipe-name>}`. Without it, the
target gets the whole event with the data of the source around it.

- `<$.body>` for a queue and `<$.data>` for Kinesis are read as JSON when they are JSON.
- Most text fields of the target also take a path, such as `partition_key = "$.partitionKey"`. The whole value must be the path.
- A path that does not exist gives an empty text, not an error.

#### Key policy

| Who | Needs on the key |
| --- | --- |
| The role of the pipe | `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey`. The module writes them into the role. A key of `security/kms` needs nothing more in the same account |
| `logs.<region>.amazonaws.com`, with `pipe_logs` | See [`log-group`](../../../observability/cloudwatch/log-group/README.md) |
| `delivery.logs.amazonaws.com`, with `include_execution_data` | `kms:Decrypt`, `kms:GenerateDataKey`, as in the [complete example](#complete-production-example) |

- Encrypted source, target, dead-letter queue or secret: put their keys in `connected_kms_key_arns`.
- AWS writes the name of the encryption context as `aws:pipes:arn` and as `aws:pipe:arn` on the same page. The role has therefore no
  condition on it.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: a pipe has no policy. Let the other account write into the source queue |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. A pipe holds no events, so call the module again there |

On 2026-12-24 Pipes did not exist in Taipei, Melbourne, Malaysia, Thailand, Calgary, Tel Aviv, Mexico and GovCloud. See
[the list](https://docs.aws.amazon.com/eventbridge/latest/userguide/feature-availability.html).

#### Argument coverage

| `aws_pipes_pipe` | Input |
| --- | --- |
| `name`, `tags` | `application`, `environment`, `name`, `tags` |
| `description`, `desired_state`, `kms_key_identifier`, `role_arn` | `description`, `paused`, `kms_key_arn`, `role` |
| `source`, `source_parameters` | `event_source` |
| `enrichment`, `enrichment_parameters` | `enrichment` |
| `target`, `target_parameters` | `target` |
| `log_configuration`: `level`, `include_execution_data`, `cloudwatch_logs_log_destination` | `pipe_logs` |
| `log_configuration`: `firehose_log_destination`, `s3_log_destination` | Not used, see [Not covered](#not-covered) |
| `region`, `name_prefix`, `timeouts` | Not used: the Region of the provider, a fixed name, 30 minutes |

#### Not covered

| Left out | Reason |
| --- | --- |
| Timestream for LiveAnalytics as a target | AWS takes no new customers. The provider has no argument for it |
| `inference_accelerator_override` of an ECS task | AWS has deprecated it in the ECS API |
| `db_user` of Redshift | It needs the right to make database logins. A secret is safer |
| `endpoint_id` of a global endpoint | Rarely needed |
| ECS: `placement_*`, `ephemeral_storage`, `environment_file`, memory and CPU of a single container, tags, `reference_id` | Set them in the task definition or the cluster |
| Batch: `depends_on`, `instance_type` | A pipe does not know the IDs of other jobs, and the job definition has the instance type |
| Logs to S3 or Firehose | One log is enough. Send the log group on with `observability/cloudwatch/log-group` |
| A Kinesis consumer with enhanced fan-out as the source | AWS says that it is possible, but not which ARN the pipe takes. The role already has the right, `kinesis:SubscribeToShard` |

#### What this module cannot set

Limits of the Terraform provider (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| No retry at all for a stream (0) | `aws pipes update-pipe` | The provider does not send 0, and AWS then retries without end. Use 1 |
| More than one path value in `http` | `aws pipes update-pipe` | The provider takes one |
| Remove `enrichment.template` or `enrichment.http` from a pipe | `terraform apply -replace` on the pipe | The provider does not send the removal, and each plan shows it again. For a stream see [Lifecycle](#lifecycle-and-recreation) |

#### What Terraform does not show

- **AWS stops a pipe by itself** when its rights or its target are wrong for some time. The plan shows `desired_state` only.
  Look at the state in the console.
- The log group of Kafka and MQ sources. AWS makes it itself, and does not document its name. Set its retention and key by hand.

### Security & Compliance Guardrails

- **The role can only use this source, enrichment and target.** `*` is only for actions that have no resource (`kinesis:ListStreams`,
  `dynamodb:ListStreams`, `kafka:GetBootstrapBrokers`) and for the network interfaces of Kafka and MQ. The logs of these two can go to
  every log group of the account and Region, because AWS does not name it.
- Only this pipe can take the role: the trust policy names its ARN and your account.
- **Passwords stay in Secrets Manager.** The state has only the ARN. `http.headers` and `environment` are in the state, so never write
  a secret there.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- `include_execution_data` writes whole events into the log.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. A deleted pipe loses no events of a queue: they stay there |
| Backup and recovery | Nothing to back up. A pipe stores no events, only its settings, and these are in your code |
| KMS encryption | Filters and templates with your key by default, `aws_key` as a choice. No `off` |
| Encryption in transit | HTTPS to AWS. For your own Kafka use a `login` or `ca_secret_arn`, because AWS takes plain text when the broker has nothing else |
| Logs | `pipe_logs`, off by default, 3 days, with the key of the module |
| Alarms and alerts | `alarms`, off by default, all four with a threshold |
| IAM | One role, only for this pipe. `role`, `managed_policy_arns` and `permissions_boundary_arn` change it |
| Public access | Never: nobody can call a pipe. `task.public_ip` is off by default |
| High availability | A Regional service in several zones, managed by AWS |
| Secrets | Only ARNs, and the role may read only these |
| Cost | You pay for events after the filter. No fixed price. See [prices](https://aws.amazon.com/eventbridge/pricing/) |

#### Alarms

Off by default. All fire above 0 in 5 minutes, or above your number in `thresholds`.

| Key | Metric | Means |
| --- | --- | --- |
| `failed` | `ExecutionFailed` | The enrichment or the target fails |
| `partially_failed` | `ExecutionPartiallyFailed` | The target took only a part of the events |
| `throttled` | `ExecutionThrottled` | The quota for pipes that run at the same time |
| `timeout` | `ExecutionTimeout` | Longer than 5 minutes |

- Also watch the age of the oldest message in the source. It shows a pipe that AWS stopped.
- The namespace `AWS/EventBridge/Pipes` is not in the AWS guide. It is from the metric list of Grafana, and not confirmed.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and no source or target in use was on the AWS lists of ending services.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application  = "shop"
  environment  = "dev"
  name         = "orders"
  kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }
  target       = { arn = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-orders" }
}
```

### Complete Production Example

1. `orders_pipe`: from a queue to a Classic event bus, with filters, a Lambda function that adds data, templates, logs and alarms.
2. `stock_pipe`: from a DynamoDB stream to an ECS task, with retries and a queue for failed records.
3. `clicks_pipe`: from your own Kafka to Firehose, with your own role and the key of AWS.

The functions, tables, streams, clusters, roles, policies and secrets must exist. All IDs are placeholders.

These cannot be combined: `event_source.arn` with `bootstrap_servers`; `role` with `connected_kms_key_arns`, `managed_policy_arns` or
`permissions_boundary_arn`; and `kms_key_arn` with `encryption = "aws_key"`.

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
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-pipe-alarms"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "pipes"

  key_policy_statements = {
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

    events-in-logs = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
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
  name        = "pipe-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "new-orders"
  kms_key_arn = module.kms.arn
}

module "failed_changes" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "failed-changes"
  kms_key_arn = module.kms.arn
}

module "orders_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application            = "shop"
  environment            = "prod"
  name                   = "orders"
  description            = "Orders from the queue to the event bus, with the data of the customer."
  tags                   = { Team = "orders" }
  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  connected_kms_key_arns = { queue = module.kms.arn }
  paused                 = false

  event_source = {
    arn                  = module.orders_queue.arn
    batch_size           = 10
    batch_window_seconds = 5

    filters = [
      jsonencode({ body = { kind = ["order"] } }),
      jsonencode({ body = { total = [{ numeric = [">", 500] }] } }),
    ]
  }

  enrichment = {
    arn      = "arn:aws:lambda:${local.region}:${local.account_id}:function:add-customer:live"
    template = "{\"order\": <$.body>}"
  }

  target = {
    arn      = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop-prod-legacy"
    template = "{\"order\": <$.order>, \"customer\": <$.customer>}"

    event = {
      source      = "com.example.orders"
      detail_type = "OrderPlaced"
    }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/read-schemas"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  pipe_logs = {
    create                 = true
    level                  = "INFO"
    include_execution_data = true
    retention_in_days      = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["partially_failed"]
    thresholds    = { failed = 5 }
  }
}

module "stock_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application            = "shop"
  environment            = "prod"
  name                   = "stock-report"
  kms_key_arn            = module.kms.arn
  connected_kms_key_arns = { failed = module.kms.arn }

  event_source = {
    arn     = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-stock/stream/2026-12-24T00:00:00.000"
    filters = [jsonencode({ eventName = ["MODIFY"], dynamodb = { NewImage = { amount = { N = ["0"] } } } })]

    stream = {
      starting_position    = "TRIM_HORIZON"
      retry                = { max_attempts = 10, max_age_seconds = 43200 }
      split_failed_batches = true
      parallel_batches     = 2
      dead_letter_queue    = { arn = module.failed_changes.arn }
    }
  }

  target = {
    arn = "arn:aws:ecs:${local.region}:${local.account_id}:cluster/shop-prod"

    task = {
      task_definition_arn = "arn:aws:ecs:${local.region}:${local.account_id}:task-definition/shop-prod-stock-report"
      count               = 1
      launch_type         = "FARGATE"
      subnet_ids          = ["subnet-0a1b2c3d4e5f60718", "subnet-0a1b2c3d4e5f60719"]
      security_group_ids  = ["sg-0a1b2c3d4e5f60718"]

      role_arns = {
        execution = "arn:aws:iam::${local.account_id}:role/shop-prod-stock-report-execution"
        task      = "arn:aws:iam::${local.account_id}:role/shop-prod-stock-report-task"
      }

      containers = {
        report = { environment = { PRODUCT = "$.dynamodb.Keys.id.S" } }
      }
    }
  }
}

module "clicks_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "clicks"
  encryption  = "aws_key"
  role        = { arn = "arn:aws:iam::${local.account_id}:role/clicks-pipe" }

  event_source = {
    batch_size           = 500
    batch_window_seconds = 60

    kafka = {
      topic              = "clicks"
      starting_position  = "LATEST"
      consumer_group_id  = "shop-prod-clicks"
      bootstrap_servers  = ["kafka-1.example.com:9096", "kafka-2.example.com:9096"]
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-0a1b2c3d4e5f60719"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
      ca_secret_arn      = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-kafka-ca-AbCdEf"
    }

    login = {
      type       = "scram_512"
      secret_arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-kafka-AbCdEf"
    }
  }

  target = {
    arn      = "arn:aws:firehose:${local.region}:${local.account_id}:deliverystream/shop-prod-clicks"
    template = "<$.value>"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`. **A change replaces the pipe** | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. **A change replaces the pipe** | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 64 characters. **A change replaces the pipe** | `string` | `**Required**` | Yes |
| `event_source` | `{ arn, filters, batch_size, batch_window_seconds = 0, stream, kafka, broker, login }`, see [Sources](#sources). **Another source replaces the pipe** | `object({...})` | `**Required**` | Yes |
| `target` | `{ arn, template, wait_for_result, ... }`, see [Targets](#targets) | `object({...})` | `**Required**` | Yes |
| `enrichment` | `{ arn, template, http }`, see [Enrichment](#enrichment) | `object({...})` | `null` | No |
| `paused` | `true` stops the pipe. Events wait in the source | `bool` | `false` | No |
| `description` | What the pipe is for, at most 512 characters | `string` | `null` | No |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the settings of the pipe and the log group | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `connected_kms_key_arns` | Label to the ARN of a key of the encrypted source, target, dead-letter queue or secret | `map(string)` | `{}` | No |
| `role` | `{ arn }` of your own role. It must trust `pipes.amazonaws.com` | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Policy that limits the role of the module | `string` | `null` | No |
| `pipe_logs` | `{ create = false, level = "ERROR", include_execution_data = false, retention_in_days = 3 }`. `level` is `ERROR`, `INFO` or `TRACE` | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the pipe | No |
| `arn` | ARN of the pipe | No |
| `role_arn` | Role of the pipe, for the policy of a queue, topic, secret or key | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, or `arn` of the source | **A new pipe.** A queue loses nothing |
| `starting_position`, `starting_timestamp`, `topic`, `queue`, `virtual_host`, `bootstrap_servers`, `consumer_group_id` of your own Kafka | **A new pipe.** With a stream it starts again at `starting_position`: `TRIM_HORIZON` reads old records twice, `LATEST` misses some |
| `consumer_group_id` of MSK | AWS does not allow this change. Use another `name` |
| Everything else | In place. For a stream it can take minutes, and `LATEST` can miss events in that time |
| `enrichment.template` or `http` removed, with the enrichment still there | See [What this module cannot set](#what-this-module-cannot-set) |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `does not have required permissions` at create | A policy of the queue or key refuses the role, or IAM is not ready yet | Add the key to `connected_kms_key_arns`, and apply again |
| The pipe is `STOPPED` by itself | The target or the rights are wrong, or a Standard state machine with `wait_for_result = true` | Read the reason in the console, fix it, start the pipe there or with `paused` |
| The pipe is dead after the DynamoDB stream was off | The table has a new stream with a new ARN | Put the new ARN in `event_source.arn` |
| `Connection error` | A VPC without a NAT gateway or endpoints | See [Sources](#sources) |
| Lambda fails on every event | It expects one event, and gets an array | Loop over the array |
| Each plan changes `log_configuration` | AWS does not return the level `OFF`. Not confirmed, the sandbox test checks it | Tell the owner of this module |

#### Quotas

1,000 pipes for each account and Region. 1,000 executions at the same time, or 3,000 in some Regions. 6 MB for each batch, or less if
the target takes less, and 5 minutes for each execution. See
[the quotas](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-quota.html).

#### Sandbox test

`tests/sandbox` creates a pipe from a stream to a queue, and one between two queues with a key, filter, template, log and alarms. Then it
removes these again, pauses the pipe and checks that a second plan changes nothing. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. A helper makes two queues and a Kinesis stream, which costs money for each hour.
- The KMS key stays in "Pending deletion" for 7 days.
- It sends no events, and does not test Kafka, MQ, ECS, Batch, Redshift or SageMaker.

## AWS References

- Pipes: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes.html
- Sources: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-event-source.html
- Targets: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-event-target.html
- Rights: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-permissions.html
- Filters: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-event-filtering.html
- Templates: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-input-transformation.html
- Batches: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-batching-concurrency.html
- Encryption: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-encryption-pipes-cmkey.html
- Logs: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-logs.html
- Errors: https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-pipes-error-troubleshooting.html
- Role trust: https://docs.aws.amazon.com/eventbridge/latest/userguide/cross-service-confused-deputy-prevention.html
