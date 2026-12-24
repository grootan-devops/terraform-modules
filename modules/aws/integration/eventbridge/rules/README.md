# AWS EventBridge Rules Module

Creates EventBridge rules: when an event happens, such as a new image in ECR, a rule sends it to up to 5 targets, such as a Lambda
function, a queue or a workflow. The rules are on the `default` bus, where AWS services send their events, or on a classic bus of your own.

With only the required inputs nothing is created. A rule with a function, queue or topic as its target needs only `rules`.

### Architecture & Managed Resources

```mermaid
flowchart LR
  aws[AWS services] -->|events| default[default bus]
  app[Your app] -->|PutEvents| bus["aws_cloudwatch_event_bus.this[0]"]
  other[Other accounts] -->|publishers| bus
  default --> rule["aws_cloudwatch_event_rule.this[rule]"]
  bus --> rule
  bus -->|archives| archive["aws_cloudwatch_event_archive.this[label]"]
  bus -->|bus_logs| logs[log-group]
  rule --> target["aws_cloudwatch_event_target.this[rule/target]"]
  target -->|policy of the target| open["Lambda, SQS, SNS, log group"]
  target -->|role| closed["Step Functions, ECS, Kinesis, other buses ..."]
  target --> api["aws_cloudwatch_event_api_destination.this[label]"] --> web[HTTPS address]
  target -->|dead_letter_queue| queue[Your SQS queue]
  rule -->|alarms| alarm[alarm] --> sns[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_event_rule.this["<rule>"]` | One for each rule | `rules` |
| `aws_cloudwatch_event_target.this["<rule>/<target>"]` | One for each target | `rules[*].targets` |
| `aws_lambda_permission.this["<rule>/<target>"]` | For targets of type `lambda` | Lets only this rule call the function |
| `module.target_role[0]` | When a target needs a role | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_cloudwatch_event_bus.this[0]` | With `classic_bus` | `classic_bus`, `encryption`, `kms_key_arn`, `bus_logs` |
| `aws_cloudwatch_event_bus_policy.this[0]` | With `publishers` | `publishers` |
| `aws_cloudwatch_event_archive.this["<label>"]` | One for each entry | `archives` |
| `aws_cloudwatch_event_api_destination.this["<label>"]` | One for each entry | `api_destinations` |
| `aws_cloudwatch_event_endpoint.this[0]`, `module.replication_role[0]` | With `global_endpoint` | `global_endpoint` |
| `module.log_group[0]`, `aws_cloudwatch_log_delivery_source`, `_destination` and `aws_cloudwatch_log_delivery` | With `bus_logs` | `bus_logs` |
| `module.alarms` | With `alarms` | `alarms` |

#### Which one

| You need | Use |
| --- | --- |
| To react to events of AWS services, such as EC2, ECR or GuardDuty | This module, on the `default` bus |
| A bus for the events of your own apps | [`eventbridge/event-bus`](../event-bus): the new Custom Event Bus. **AWS recommends it for new apps.** It keeps events, keeps their order, and other accounts bring their own subscribers |
| More rules on a classic bus that you have, or a SaaS partner bus | This module, with `bus_name` or `classic_bus` |
| Something at a time of day or every hour | [`eventbridge/scheduler`](../scheduler). Scheduled rules are legacy, and this module refuses them |
| One queue or stream that feeds one target, with a step in between | [`eventbridge/pipe`](../pipe) |

A rule of this module can also send events to a new Custom Event Bus in the same Region: type `event-bus`, with the key of that bus in `kms_key_arn`.
Without the key nothing arrives, because `event-bus` uses your key by default.

#### Patterns

`pattern` says which events the rule wants. Write it with `jsonencode`. Every value is a list:

```hcl
pattern = jsonencode({
  source        = ["aws.s3"]
  "detail-type" = ["Object Created"]
  detail        = { bucket = { name = ["shop-prod-invoices"] } }
})
```

- A field that is wrong at the top, such as `detail_type`, stops the plan. A wrong field inside `detail` matches nothing, without an error.
- The console has a sandbox to test a pattern against an example event.
- `read_only_events = true` also sends the API calls that only read, such as `Get...`. These can be many. They need a CloudTrail trail.
- **Loops cost money.** If a target causes the same event again, the rule never stops. Set a threshold for `<rule>_invocations`.

#### Types of targets

`type` tells the module which rights are needed, also before the ARN is known.

| `type` | `arn` | Own settings | Access |
| --- | --- | --- | --- |
| `lambda` | Function, version or alias | | The module writes the permission on the function |
| `sqs` | Queue | `sqs = { message_group_id }`, needed for FIFO | Policy of the queue |
| `sns` | Standard topic | | Policy of the topic |
| `log-group` | Log group | Only `input_transformer` | Policy of the log group |
| `api-gateway` | `...:execute-api:<region>:<account>:<api>/<stage>/<method>/<path>` | `http` | Policy of the API, or the role with `use_role = true` |
| `api-destination` | `api_destination = "<label>"`, or the ARN of one | `http` | Role |
| `event-bus` | Default, classic or new bus. A new one also needs `kms_key_arn` | | Role |
| `step-functions` | State machine or alias | | Role |
| `kinesis` | Stream | `kinesis = { partition_key_path }` | Role |
| `firehose` | Firehose stream | | Role |
| `ecs` | **Cluster** | `ecs`, needed | Role, with `pass_role_arns` |
| `batch` | **Job queue** | `batch`, needed | Role |
| `run-command` | Document | `run_command`, needed: `instance_ids` or `instance_tags` | Role |
| `ssm-automation` | `...:automation-definition/<name>:$DEFAULT` | | Role, with `pass_role_arns` |
| `codebuild`, `codepipeline` | Project, pipeline | | Role |
| `glue-workflow`, `image-builder` | Workflow, image pipeline | | Role |
| `sagemaker-pipeline` | Pipeline | `sagemaker = { parameters }` | Role |
| `redshift` | Cluster or serverless workgroup | `redshift`, needed: `database`, `sql`, and `db_user` or `secret_arn` | Role |
| `appsync` | Endpoint: `...:endpoints/graphql-api/<ID>` | `appsync`, needed: `api_arn`, `mutation` | Role |

These work for every type:

| Field | Meaning |
| --- | --- |
| `input` | A fixed JSON text in place of the event |
| `input_path` | Only a part of the event, such as `$.detail` |
| `input_transformer` | `paths` gives names to parts of the event, `template` builds the text: `"\"<name> is paid\""` |
| `retry` | 24 hours and 185 attempts by default |
| `dead_letter_queue` | Your standard SQS queue for events that failed. **Without it these events are lost** |
| `use_role` | For `lambda`, `sqs`, `sns` and `api-gateway`: use the role and not the policy of the target. Needed when the target is in another account |
| `kms_key_arn` | Key of a new Custom Event Bus, a Kinesis stream, of the secret for Redshift, or of a queue or topic with `use_role`. The role may then use it |

Some types need more:

- **ECS:** `arn` is the cluster. `pass_role_arns` needs the execution role and the task role of the task definition, or the task does not start.
  Without a revision AWS takes the newest one.
- **Run Command:** `input` has the parameters of the document. The EventBridge guide shows `{ "Parameters": { "commands": ["date"] } }`, the
  Terraform provider `{ "commands": ["date"] }`. Which one AWS wants is not confirmed: test it.
- **Redshift:** the name of the statement is the name of the rule, because Redshift wants this.
- **Log groups:** the template must be `{"timestamp": <time>, "message": <text>}`.

#### What the target must allow

`arns["<rule>"]` is the ARN of the rule. For these targets the owner of the target gives the right:

| Target | What to set |
| --- | --- |
| Queue, also as a dead-letter queue | `producers = { paid = module.<rules>.arns["paid"] }` in `integration/sqs`. Give the output `arn` of the queue to the rule, never `ready_arn`: Terraform stops with `Error: Cycle` |
| Topic | `policy_statements` in `integration/sns`: `SNS:Publish` for `events.amazonaws.com`, with your account in `aws:SourceAccount`. Give the output `arn` of the topic to the rule, not `ready_arn` |
| Log group | `producers` in `observability/cloudwatch/log-group`: `events.amazonaws.com` and `delivery.logs.amazonaws.com`, with the ARN of the rule |
| API of API Gateway | `execute-api:Invoke` for `events.amazonaws.com` with the ARN of the rule, or `use_role = true` |
| Anything in another account | Your account or `role_arn`, and `use_role = true` here |

**An encrypted queue or topic also needs its key:** `kms:Decrypt` and `kms:GenerateDataKey` for `events.amazonaws.com`.

- For a topic only the condition `kms:EncryptionContext:aws:sns:topicArn` works. AWS does not support `aws:SourceAccount` and `aws:SourceArn` in the key
  policy for messages from EventBridge to an encrypted topic, and they would not arrive.
- EventBridge cannot send to a queue that uses a key owned by AWS, such as `encryption = "aws_key"` in `integration/sqs`.

#### HTTPS addresses

An API destination calls an address outside AWS. It needs a connection with the login. Terraform would keep this login in its state, so
make the connection by hand and give its ARN:

```bash
aws events create-connection --name crm --authorization-type API_KEY --kms-key-identifier <key ARN> \
  --auth-parameters file://login.json
rm login.json
```

`login.json` is `{"ApiKeyAuthParameters": {"ApiKeyName": "x-api-key", "ApiKeyValue": "..."}}`. `BASIC` and `OAUTH_CLIENT_CREDENTIALS` work in the same way,
or use the console. AWS stores the login in Secrets Manager. Create the address only when the connection shows `AUTHORIZED`.

- The address must answer within 5 seconds. AWS tries again after 401, 407, 409, 429 and 5xx.
- With a low `calls_per_second` events can wait for more than 24 hours, and then they are lost. Set a `dead_letter_queue`.
- A login in `http.headers` is refused.

#### Classic bus

- `publishers` lets other accounts or your organization send events. Your own account needs no entry, only `publisher_policy_json` on the role.
- `archives` keeps events, for the `default` bus too. To send them again, start a replay in the console. Wait 10 minutes first.
- `global_endpoint` gives producers one address for two Regions. The bus in the other Region has the same name and comes from a second call
  of this module. The producer sends `EndpointId`, with the output `global_endpoint_id`. The health check is yours: AWS has
  [a template](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-ge-cfn.html). `replication = true` doubles the events.
- `dead_letter_queue` of the bus gets events that your key could not encrypt.

#### Key policy

The key of the classic bus and of the archives needs these statements. The [complete example](#complete-production-example) has all of them.

| Who | Actions | Condition |
| --- | --- | --- |
| `events.amazonaws.com` | `kms:DescribeKey` | AWS shows none. `security/kms` wants one, so the example has your account in `aws:SourceAccount`. That EventBridge sends it is **not confirmed** |
| `events.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey`, and for archives `kms:ReEncryptFrom`, `kms:ReEncryptTo` | `kms:EncryptionContext:aws:events:event-bus:arn` = ARN of the bus |
| `events.amazonaws.com`, `delivery.logs.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey`, only with `bus_logs` | `kms:EncryptionContext:SourceArn` = `arn:aws:logs:<region>:<account>:*` |
| `logs.<region>.amazonaws.com` | The usual actions for a log group, only with `bus_logs` | `kms:EncryptionContext:aws:logs:arn` = the log group |
| The role that runs Terraform | `kms:DescribeKey`, `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:ReEncryptFrom`, `kms:ReEncryptTo` | |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `publishers` for a classic bus. For the `default` bus see [What this module cannot set](#what-this-module-cannot-set). Targets in another account: `lambda`, `sqs`, `sns`, `api-gateway`, `kinesis` and `event-bus` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | A target of type `event-bus` in the other Region, or `global_endpoint`. A new Custom Event Bus must be in the same Region |

An event goes from one account to a second one, but not on to a third one. The same is true for Regions and for three buses in one account.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_event_rule` | `name`, `event_bus_name` | Names and label, `bus_name` or `classic_bus` |
| | `event_pattern`, `description` | `rules[*].pattern`, `description` |
| | `state` | `rules[*].enabled`, `read_only_events` |
| | `schedule_expression`, `is_enabled`, `role_arn`, `name_prefix`, `force_destroy` | Not used, see [Not covered](#not-covered) |
| `aws_cloudwatch_event_target` | `arn`, `target_id`, `role_arn` | `targets[*].arn` or `api_destination`, label, `role` |
| | `input`, `input_path`, `input_transformer` | Same name |
| | `retry_policy`, `dead_letter_config` | `retry`, `dead_letter_queue` |
| | `sqs_target`, `kinesis_target`, `http_target`, `batch_target`, `ecs_target`, `redshift_target`, `appsync_target` | `sqs`, `kinesis`, `http`, `batch`, `ecs`, `redshift`, `appsync` |
| | `run_command_targets`, `sagemaker_pipeline_target` | `run_command`, `sagemaker` |
| | `redshift_target.statement_name` | Always the name of the rule |
| | `force_destroy` | Not used |
| `aws_cloudwatch_event_bus` | `name`, `event_source_name`, `description`, `dead_letter_config` | `classic_bus` |
| | `kms_key_identifier`, `log_config` | `encryption`, `kms_key_arn`, `bus_logs` |
| `aws_cloudwatch_event_bus_policy` | `policy` | `publishers` |
| `aws_cloudwatch_event_archive` | `name`, `description`, `event_pattern`, `retention_days`, `kms_key_identifier`, `event_source_arn` | `archives`, `encryption`, the bus |
| `aws_cloudwatch_event_api_destination` | All | `api_destinations` |
| `aws_cloudwatch_event_endpoint` | All | `global_endpoint` |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `schedule_expression` | Legacy at AWS. Use `eventbridge/scheduler` |
| `is_enabled` | Deprecated in the provider. `state` replaces it |
| `aws_cloudwatch_event_permission` | Replaced by `aws_cloudwatch_event_bus_policy`. Both together remove each other's statements |
| `aws_cloudwatch_event_connection` | The password, API key or client secret would be in the Terraform state: the provider has no write-only argument. Make it by hand, see [HTTPS addresses](#https-addresses) |
| `role_arn` of a rule, `name_prefix`, `force_destroy` | The role is set for each target. Names are fixed. `force_destroy` is only for rules that AWS services made |
| The policy of the `default` bus or of a bus that exists already | It is one for the whole account, so a second call would overwrite the first |
| `aws_schemas_registry`, `_schema`, `_discoverer`, `_registry_policy` | Schemas help developers to write code, and no rule needs them. A discoverer does not work on a bus with your own key |
| Targets of Incident Manager | Closed to new customers since November 2025 |
| Targets of Inspector Classic | AWS has shut it down |
| EC2 actions such as stop or snapshot as a target | AWS supports them only in the console. Use `ssm-automation` with `AWS-StopEC2Instance` |
| OpsItem as a target | Rarely used. Security and operations messages go to a topic or queue |

#### What this module cannot set

The Terraform provider cannot set these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Key and dead-letter queue of the `default` bus | `aws events update-event-bus --name default --kms-key-identifier <key ARN> --dead-letter-config Arn=<queue ARN>` | Needed only when your own apps send events there. Events of AWS services always use a key of AWS |
| Logs of the `default` bus | `aws events update-event-bus --name default --log-config Level=ERROR,IncludeDetail=NONE`, then `log_sources` of `observability/cloudwatch/export` | AWS replaces the settings together, so give all of them in one command |
| Several SQL statements in one Redshift target (`Sqls`) | AWS CLI | One target for each statement |
| `ReferenceId` of an ECS task | AWS CLI | Use `group` or `tags` |
| `retention_days` of an archive from a number of days back to 0 | `aws events update-archive --archive-name <application>-<environment>-<name>-<label> --retention-days 0`, then apply again | Run it before you change the code: until then AWS goes on deleting old events. The archive and its events stay |

The provider also leaves out a key or a dead-letter queue that you remove (`encryption = "aws_key"`, or `classic_bus` without `dead_letter_queue`). If AWS then
keeps the old one is not confirmed. **These changes never pass silently: the apply stops with a message when AWS still has the old value.** Then:

1. Keep the old key, or events in the bus and the archive cannot be read.
2. Set "Use AWS owned key", or no dead-letter queue, in the EventBridge console: "Edit" of the bus or the archive. Apply again.
3. If that does not help, a new label makes a new archive. **It starts empty, and deleting the old label deletes its events.** Keep both entries until you do
   not need the old events.

To let another account send to the `default` bus, use the AWS CLI once:
`aws events put-permission --event-bus-name default --action events:PutEvents --principal <account> --statement-id <name>`.

#### What Terraform does not show

- Rules that AWS services make on the bus themselves, such as those of an archive or a global endpoint.
- If an event was delivered. Look at the alarms, the dead-letter queue or `bus_logs`.

### Security & Compliance Guardrails

- **No other account has access by default.** `*` is never accepted as a publisher, only an organization.
- **One role for the targets**, with rights only for the ARNs in `rules`, that trusts only the rules of this call.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **No login in the state.** Patterns, inputs, headers and SQL are in the state: never write a secret there.
- The replication role trusts `events.amazonaws.com` without a limit on the source, because AWS does not say which source it sends for it.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by EventBridge. A deleted bus also deletes its rules |
| Backup and recovery | `archives` keep events, off by default, because AWS bills them. AWS Backup does not support EventBridge |
| KMS encryption | Your key by default for a classic bus, its logs and archives. `aws_key` as a choice. AWS always encrypts. The `default` bus keeps its own setting |
| Encryption in transit | Always HTTPS. `api_destinations` take only `https://` |
| Logs | `bus_logs` for a classic bus, off by default, 3 days, with your key |
| Alarms and alerts | Four alarms for each rule, off by default. No alerts: a rule is itself the way to send an alert |
| IAM | One role for targets and one for replication, only when needed, with your policies and boundary, or your own role |
| Public access | Never. ECS tasks get no public address by default (`assign_public_ip`) |
| High availability | More than one zone, managed by AWS. A second Region with `global_endpoint`, off by default |
| Secrets | Only the ARN of a connection or of a secret for Redshift |
| Cost | Events that AWS services send by default are free. You pay for your own events, archives, replays, replication, logs and calls of API destinations. See [prices](https://aws.amazon.com/eventbridge/pricing/). `archives` end after 7 days by default |

#### Alarms

Off by default. The key is `<rule>_<alarm>`. All count events in 5 minutes, and start above the threshold.

| Alarm | Default threshold | Meaning |
| --- | --- | --- |
| `failed_invocations` | 0 | EventBridge gave up on an event |
| `dead_letter_messages` | 0 | An event is in the dead-letter queue. Only for rules with one |
| `lost_events` | 0 | The dead-letter queue refused an event. Only for rules with one |
| `invocations` | None: exists only with an entry in `thresholds` | More calls than normal, such as a loop |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and EventBridge was not in the AWS lists of retired services.

## Usage Examples

### Minimal Working Example

```hcl
module "image_rules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "images"

  rules = {
    image-pushed = {
      pattern = jsonencode({
        source        = ["aws.ecr"]
        "detail-type" = ["ECR Image Action"]
        detail        = { "action-type" = ["PUSH"], result = ["SUCCESS"] }
      })

      targets = {
        deploy = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-deploy" }
      }
    }
  }
}
```

### Complete Production Example

1. `account` has rules on the `default` bus: a message when a task fails, a check of each new image, and a rule that is off.
2. `orders` is a classic bus with almost every input, and `orders_ireland` is the bus that takes over in another Region.
3. `reports` adds a rule of a second team to the same bus, with its own role and a stream in another account.
4. `orders_app_role` is the app that sends events.

The connection of the CRM must exist before. `encryption = "aws_key"` cannot be combined with `kms_key_arn`, and `bus_name` not with
`classic_bus`. All IDs are placeholders, and so are the functions, workflows, tasks and the health check.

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
  region = "us-east-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

variable "crm_connection_arn" {
  description = "EventBridge connection with the login of the CRM. Make it by hand first, as the README shows."
  type        = string
  default     = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111"
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  organization_id = "o-a1b2c3d4e5"
  arn_prefix      = { for service in ["ecs", "lambda", "logs", "states"] : service => "arn:aws:${service}:us-east-1:${local.account_id}" }

  key_policy_statements = {
    for name, region in { virginia = "us-east-1", ireland = "eu-west-1" } : name => {
      events-checks-key = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:DescribeKey"]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
      }

      events-encrypts-bus = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:events:event-bus:arn", values = ["arn:aws:events:${region}:${local.account_id}:event-bus/shop-prod-orders"] }]
      }

      events-encrypts-new-bus = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = ["arn:aws:events:${region}:${local.account_id}:event-busv2/shop-prod-company/*"] }]
      }

      events-sends-to-queues = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:sqs:arn", values = ["arn:aws:sqs:${region}:${local.account_id}:shop-prod-*"] }]
      }

      events-sends-to-topics = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:${region}:${local.account_id}:shop-prod-*"] }]
      }

      events-encrypts-logs = {
        principals = { Service = ["events.amazonaws.com", "delivery.logs.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${region}:${local.account_id}:*"] }]
      }

      log-groups = {
        principals = { Service = ["logs.${region}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${region}:${local.account_id}:log-group:/aws/*/shop-prod-*"] }]
      }
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "events"
  key_policy_statements = local.key_policy_statements["virginia"]

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application           = "shop"
  environment           = "prod"
  name                  = "events"
  key_policy_statements = local.key_policy_statements["ireland"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:${local.account_id}:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "failed_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "failed-events"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }

  producers = {
    rules = "arn:aws:events:us-east-1:${local.account_id}:rule/*"
    bus   = "arn:aws:events:us-east-1:${local.account_id}:event-bus/shop-prod-orders"
  }
}

module "shipping_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shipping"
  kms_key_arn = module.kms.arn
  producers   = { paid = module.orders.arns["paid"] }
}

module "event_log" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "account-events"
  log_group_name = "/aws/events/shop-prod-account"
  kms_key_arn    = module.kms.arn

  producers = {
    events   = { service = "events.amazonaws.com", source_arns = ["arn:aws:events:us-east-1:${local.account_id}:rule/shop-prod-account-*"] }
    delivery = { service = "delivery.logs.amazonaws.com", source_arns = ["arn:aws:events:us-east-1:${local.account_id}:rule/shop-prod-account-*"] }
  }
}

module "company_bus" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "company"
  kms_key_arn = module.kms.arn
}

module "account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "account"
  tags        = { Team = "platform" }

  rules = {
    task-stopped = {
      description = "A task of the shop stopped with an error."
      pattern = jsonencode({
        source        = ["aws.ecs"]
        "detail-type" = ["ECS Task State Change"]
        detail = {
          clusterArn = ["${local.arn_prefix["ecs"]}:cluster/shop-prod"]
          lastStatus = ["STOPPED"]
          stopCode   = ["EssentialContainerExited", "TaskFailedToStart"]
        }
      })

      targets = {
        alert = {
          type = "sns"
          arn  = module.alerts.arn

          input_transformer = {
            paths    = { task = "$.detail.taskArn", reason = "$.detail.stoppedReason" }
            template = "\"The task <task> stopped: <reason>\""
          }

          dead_letter_queue = { arn = module.failed_events.arn }
        }

        log = { type = "log-group", arn = module.event_log.arn }
      }
    }

    new-image = {
      description = "Checks a new image, and then brings it to the web servers."
      pattern = jsonencode({
        source        = ["aws.ecr"]
        "detail-type" = ["ECR Image Action"]
        detail        = { "action-type" = ["PUSH"], result = ["SUCCESS"], "repository-name" = ["shop"] }
      })

      targets = {
        check = {
          type           = "ecs"
          arn            = "${local.arn_prefix["ecs"]}:cluster/shop-prod"
          pass_role_arns = ["arn:aws:iam::${local.account_id}:role/shop-prod-check-execution", "arn:aws:iam::${local.account_id}:role/shop-prod-check-task"]

          ecs = {
            task_definition_arn = "${local.arn_prefix["ecs"]}:task-definition/shop-prod-check"
            task_count          = 1
            launch_type         = "FARGATE"
            platform_version    = "LATEST"
            propagate_tags      = true
            managed_tags        = true
            tags                = { Team = "platform" }

            network = {
              subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
              security_group_ids = ["sg-0123456789abcdef0"]
            }
          }
        }

        web-servers = {
          type        = "run-command"
          arn         = "arn:aws:ssm:us-east-1:${local.account_id}:document/shop-prod-update"
          run_command = { instance_tags = { Role = ["web"] } }
        }

        scan = {
          type = "batch"
          arn  = "arn:aws:batch:us-east-1:${local.account_id}:job-queue/shop-prod"
          batch = {
            job_definition_arn = "arn:aws:batch:us-east-1:${local.account_id}:job-definition/shop-prod-scan"
            job_name           = "scan"
            attempts           = 2
          }
        }
      }
    }

    database-events = {
      description = "Brings the events of RDS to the new Custom Event Bus of the company."
      pattern     = jsonencode({ source = ["aws.rds"] })

      targets = {
        company = {
          type              = "event-bus"
          arn               = module.company_bus.arn
          kms_key_arn       = module.kms.arn
          dead_letter_queue = { arn = module.failed_events.arn }
        }
      }
    }

    bucket-reads = {
      description      = "Off until an audit needs it."
      enabled          = false
      read_only_events = true
      pattern = jsonencode({
        source        = ["aws.s3"]
        "detail-type" = ["AWS API Call via CloudTrail"]
        detail        = { eventName = [{ prefix = "Get" }] }
      })
    }
  }

  managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/shop-boundary"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["bucket-reads_failed_invocations"]
    thresholds    = { new-image_invocations = 100 }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  classic_bus = {
    description       = "Events of the orders app."
    dead_letter_queue = { arn = module.failed_events.arn }
  }

  publishers = {
    Billing = { arn = "arn:aws:iam::${local.partner_account}:role/billing", sources = ["partner.billing"] }
    Company = { organization_id = local.organization_id, sources = ["shop.stock"] }
  }

  archives = {
    paid = {
      description    = "Paid orders, to send them again after a problem."
      pattern        = jsonencode({ source = ["shop.orders"], "detail-type" = ["Paid"] })
      retention_days = 30
    }
  }

  global_endpoint = {
    description       = "Orders go to Ireland when Virginia has a problem."
    secondary_bus_arn = module.orders_ireland.bus_arn
    health_check_arn  = "arn:aws:route53:::healthcheck/11111111-1111-4111-8111-111111111111"
    replication       = true

    permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/shop-boundary"
  }

  api_destinations = {
    crm = {
      description      = "Tells the CRM about paid orders."
      connection_arn   = var.crm_connection_arn
      url              = "https://crm.example.com/customers/*/orders"
      method           = "POST"
      calls_per_second = 10
    }
  }

  rules = {
    paid = {
      description = "Starts the work for a paid order."
      pattern     = jsonencode({ source = ["shop.orders"], "detail-type" = ["Paid"] })

      targets = {
        shipping = {
          type              = "sqs"
          arn               = module.shipping_queue.arn
          input_path        = "$.detail"
          retry             = { max_age_seconds = 3600, max_attempts = 10 }
          dead_letter_queue = { arn = module.failed_events.arn }
        }

        invoice = {
          type              = "step-functions"
          arn               = "${local.arn_prefix["states"]}:stateMachine:shop-prod-invoice"
          dead_letter_queue = { arn = module.failed_events.arn }
        }

        crm = {
          type              = "api-destination"
          api_destination   = "crm"
          http              = { path_values = ["$.detail.customer"], headers = { X-Source = "shop" } }
          dead_letter_queue = { arn = module.failed_events.arn }
        }

        mail = { type = "lambda", arn = "${local.arn_prefix["lambda"]}:function:shop-prod-mail:live" }
      }
    }
  }

  bus_logs = {
    create            = true
    level             = "INFO"
    include_detail    = false
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
  }
}

module "orders_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms_ireland.arn
  classic_bus = { description = "Takes over when Virginia has a problem." }

  rules = {
    paid = {
      pattern = jsonencode({ source = ["shop.orders"], "detail-type" = ["Paid"] })
      targets = { mail = { type = "lambda", arn = "arn:aws:lambda:eu-west-1:${local.account_id}:function:shop-prod-mail:live" } }
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  bus_name    = module.orders.bus_name

  rules = {
    all-orders = {
      description = "A second team uses the same bus for its reports."
      pattern     = jsonencode({ source = ["shop.orders"] })

      targets = {
        partner-stream = {
          type        = "kinesis"
          arn         = "arn:aws:kinesis:us-east-1:${local.partner_account}:stream/orders"
          kms_key_arn = "arn:aws:kms:us-east-1:${local.partner_account}:key/11111111-1111-4111-8111-111111111111"
          kinesis     = { partition_key_path = "$.detail.customer" }
        }
      }
    }
  }

  role = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-reports-events" }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { send-events = { json = module.orders.publisher_policy_json } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. Only a label | `string` | **Required** | Yes |
| `name` | Last part of the name. The full name has at most 62 characters, and with the label of a rule 64 | `string` | **Required** | Yes |
| `tags` | At most 46 more tags | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the classic bus, its logs and the archives | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed with `customer_key` when there is a `classic_bus` or an archive, and not allowed otherwise | `string` | `null` | No |
| `bus_name` | Bus that exists already: `default`, or the name of a classic or partner bus | `string` | `"default"` | No |
| `classic_bus` | Creates a bus: `{ description, dead_letter_queue = { arn }, partner_event_source }` | `object({...})` | `null` | No |
| `publishers` | Label to `{ arn }` or `{ organization_id }`, with `sources` | `map(object({...}))` | `{}` | No |
| `archives` | Label to `{ description, pattern, retention_days = 7 }`. 0 days is forever | `map(object({...}))` | `{}` | No |
| `global_endpoint` | `{ secondary_bus_arn, health_check_arn, description, replication = true, role = { arn }, managed_policy_arns, permissions_boundary_arn }`. The last three are for the replication role | `object({...})` | `null` | No |
| `api_destinations` | Label to `{ connection_arn, url, method = "POST", calls_per_second = 300, description }` | `map(object({...}))` | `{}` | No |
| `rules` | Label to `{ pattern, description, enabled = true, read_only_events = false, targets }`, see [Types of targets](#types-of-targets) | `map(object({...}))` | `{}` | No |
| `role` | `{ arn }` of your own role for the targets, which must trust `events.amazonaws.com`. By default the module makes one when a target needs it | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role that the module makes for the targets | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary of the role that the module makes for the targets | `string` | `null` | No |
| `bus_logs` | `{ create = false, level = "ERROR", include_detail = false, retention_in_days = 3 }` | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

Fields of `ecs`: `task_definition_arn`, `task_count` (1), `launch_type`, `platform_version`, `capacity_providers` (name to `weight` and `base`),
`network` (`subnet_ids`, `security_group_ids`, `assign_public_ip`), `group`, `tags`, `propagate_tags`, `managed_tags`, `execute_command`,
`placement_constraints` and `placement_strategies`. `batch`: `job_definition_arn`, `job_name`, `array_size`, `attempts`.
`redshift`: `database`, `sql`, `db_user`, `secret_arn`, `send_event`. `http`: `headers`, `path_values`, `query`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `ids` | Rule label to ID | No |
| `arns` | Rule label to ARN. For `producers` of `integration/sqs` and `observability/cloudwatch/log-group` | No |
| `bus_name` | Name of the bus. For `bus_name` of another call | No |
| `bus_arn` | ARN of the bus. For `secondary_bus_arn` of the call in the first Region, or a target of type `event-bus` | No |
| `role_arn` | Role for the targets, or `null`. For the policy of a target or its key in another account | No |
| `api_destination_arns` | Label to ARN. For targets of another call and of `eventbridge/pipe` | No |
| `global_endpoint_id` | `EndpointId` for `PutEvents`, or `null` | No |
| `publisher_policy_json` | Lets a role send events to this bus. For `inline_policies` of `security/iam/role` | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, or another label | The rule, target, archive or bus is made again. Events in between are missed, and an archive starts empty |
| `bus_name`, or `classic_bus` added or removed | All rules and archives are made again on the other bus. Removing `classic_bus` deletes the bus |
| `pattern`, `targets`, `enabled` | In place. AWS needs a short time until a change works |
| `kms_key_arn`, `encryption` | In place. For a change to `aws_key` see [What this module cannot set](#what-this-module-cannot-set). Keep the old key |
| `retention_days` shorter | Older events in the archive are deleted |
| `retention_days` back to 0 | Needs a command first, see [What this module cannot set](#what-this-module-cannot-set). Without it the apply stops, and AWS goes on deleting old events |
| `pattern` of an archive removed | In place, and events stay. The archive then takes all new events: the module sends a pattern that matches every event |
| Label of an archive changed or removed | **The archive is deleted with all its events** |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Nothing arrives, and no `Invocations` | The pattern does not match | Test it in the console. Compare upper and lower case |
| `FailedInvocations` for a queue or topic | Its policy or key does not allow EventBridge | [What the target must allow](#what-the-target-must-allow) |
| `lost_events` | The same for the dead-letter queue | The same, for that queue |
| An ECS task does not start | `pass_role_arns` is missing, or the subnet has no way to the image | Look at the dead-letter queue and at the cluster |
| `Error: Cycle` | A queue with `producers` from this module, and its `ready_arn` as the target | Use `arn` of the queue |
| `ValidationException` for an API destination | The connection is not `AUTHORIZED` | Check the login of the connection |
| `is not authorized to perform: events:AllowVendedLogDeliveryForResource` | The role that runs Terraform needs this right for `bus_logs` | Add it |

#### Quotas

5 targets for each rule (fixed), 300 rules for each bus, 100 buses, 30 rules with wildcards for each bus (fixed), 2,048 characters for a pattern,
10,240 for the policy of a bus, and 3,000 API destinations. The rights of the target role have at most 10,240 characters: for very many targets,
use more than one call. See [the list](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-quota.html). Not every feature is in every
Region: see [feature availability](https://docs.aws.amazon.com/eventbridge/latest/userguide/feature-availability.html).

#### Sandbox test

`tests/sandbox` creates rules on the `default` bus with three kinds of targets, a classic bus with your key, archive, logs and a global endpoint to
`us-west-2`, and then goes back to the key of AWS and to an
archive without a pattern and without an end. It cannot run in Regions without global endpoints. It does not test another account, a partner bus or
an API destination. The KMS key stays for 7 days. How to run it:
[Run the sandbox test](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

### AWS references

- [Targets](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-targets.html),
  [roles for targets](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-events-iam-roles.html) and
  [policies of targets](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-use-resource-based.html)
- [Targets in other accounts](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-service-cross-account.html) and
  [buses in other Regions](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-cross-region.html)
- [Encryption](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-encryption-event-bus-cmkey.html),
  [archives](https://docs.aws.amazon.com/eventbridge/latest/userguide/encryption-archives.html) and
  [logs](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-event-bus-logs.html)
- [Metrics](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-monitoring.html) and
  [dead-letter queues](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-rule-dlq.html)
