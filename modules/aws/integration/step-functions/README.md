# AWS Step Functions Module

Creates one Step Functions workflow (a state machine) from your definition, with a role that may use only what you name. It can
publish versions and aliases for gradual changes, make activities for your own workers, write logs, and warn you.

With only the required inputs you get a Standard workflow, encrypted with your KMS key. Its role has no right except on this key,
so also name what the workflow calls in `access`. Nobody can start it until you give somebody the right.

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| sfn[aws_sfn_state_machine.this]
  definition[Your definition] -->|definition| sfn
  access["access, policy_statements"] --> role["module.role[0]"] -->|role_arn| sfn
  sfn -->|publish| version[Version 1, 2, 3 ...] --> alias["aws_sfn_alias.this[name]"]
  start["App, API or schedule"] -->|start_policy_json, alias_arns| alias
  sfn --> activity["aws_sfn_activity.this[name]"] --> worker["Your worker, with worker_policy_json"]
  sfn -->|execution_logs| logs["module.log_group[0]"]
  sfn -->|metrics| alarms[module.alarms] --> sns[Your SNS topic]
  sfn -->|events| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_sfn_state_machine.this` | Always | `application`, `environment`, `name`, `type`, `definition`, `encryption`, `kms_key_arn`, `kms_data_key_reuse_period_seconds`, `publish_versions`, `tracing_enabled` |
| `module.role[0]` (`security/iam/role`) | Without `role` | `access`, `policy_statements`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_sfn_alias.this["<name>"]` | One for each entry | `aliases` |
| `aws_sfn_activity.this["<name>"]` | One for each entry | `activities` |
| `terraform_data.activity_encryption[0]` | With `activities` | Makes the activities again when the key changes, because AWS cannot change it |
| `module.log_group[0]` | With `execution_logs.create` | `execution_logs` |
| `module.alarms` | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

The state machine waits for its role, activities and log group, because AWS checks the rights for logs when it creates it.

#### Standard or Express

A change of `type` makes a new workflow, and the old history is lost.

| | `STANDARD` (default) | `EXPRESS` |
| --- | --- | --- |
| Runs up to | 1 year | 5 minutes |
| Each step runs | Once | At least once, so steps must bear a repeat |
| Good for | Orders, payments, jobs, approvals | Many short executions, APIs, streams |
| History | 90 days, in the console | Only with `execution_logs` |
| Start and wait for the result | No | Yes, `StartSyncExecution` |
| `.sync`, `.waitForTaskToken`, activities, distributed Map | Yes | Fails at plan. A distributed Map only when `access.distributed_map` is set |
| `alerts` | Yes | Fails at plan |
| You pay for | Each change of state | Each execution, its time and memory |

#### The definition

`definition` is JSON text: `jsonencode({ StartAt = ..., States = ... })`, `file("flow.asl.json")` or `templatefile(...)`.

- The provider asks AWS to check it at plan, but only when the whole text is known. With an ARN that is made in the same run it is checked at apply. The role that runs Terraform needs `states:ValidateStateMachineDefinition`.
- Use JSONata (`QueryLanguage = "JSONata"`) for new workflows. JSONPath still works.
- **Never write a secret in it.** For an HTTP API use an EventBridge connection, for others let a function read the secret.
- An activity ARN can come from the module itself: `module.<name>.activity_arns["<activity>"]`.

#### What the workflow may use

The role has only the rights of these entries. A missing one fails the step with `AccessDenied`, not the apply.

| `access` | Rights |
| --- | --- |
| `functions` | `lambda:InvokeFunction`. An ARN without a version also allows all versions and aliases |
| `state_machines` | Starts another workflow. With Standard also what `.sync` needs: `DescribeExecution`, `StopExecution` and the managed rule. If it has a key of its own, name the key in `kms_keys`: without it `startSyncExecution` and `.sync` fail |
| `queues`, `topics`, `event_buses` | `sqs:SendMessage`, `sns:Publish`, `events:PutEvents` |
| `tables` | `GetItem`, `PutItem`, `UpdateItem`, `DeleteItem` |
| `ecs_tasks` | `RunTask` in this cluster, `iam:PassRole` for `role_arns`. With Standard also `DescribeTasks`, `StopTask` and the managed rule |
| `http_endpoints` | HTTPS calls to `url` (`*` at the end allowed) with `methods`, and the EventBridge connection |
| `assume_roles` | Roles in other accounts, for `Credentials` in a step |
| `kms_keys` | `kms:Decrypt` and `kms:GenerateDataKey` on the keys of these queues, topics, tables and state machines. Without it a step to something with a key of yours fails. Also for an old key of this workflow, see [A new key](#a-new-key) |
| `distributed_map` | Starts, follows and redrives its own child executions. Files in S3 need `policy_statements` |

**The rule for `.sync`:** Step Functions waits with a rule in EventBridge that AWS manages. For `state_machines` and `ecs_tasks` the
module gives the rights. For other services add them to `policy_statements`: `events:PutRule`, `events:PutTargets` and
`events:DescribeRule` on `arn:aws:events:<region>:<account>:rule/<rule>`, and these actions:

| Service | Actions | `<rule>` |
| --- | --- | --- |
| AWS Batch | `batch:SubmitJob`, `batch:DescribeJobs`, `batch:TerminateJob` | `StepFunctionsGetEventsForBatchJobsRule` |
| CodeBuild | `codebuild:StartBuild`, `codebuild:StopBuild`, `codebuild:BatchGetBuilds` | `StepFunctionsGetEventForCodeBuildStartBuildRule` |
| Glue | `glue:StartJobRun`, `glue:GetJobRun`, `glue:GetJobRuns`, `glue:BatchStopJobRun` | None: Step Functions asks Glue |
| Others | [The page of the service](https://docs.aws.amazon.com/step-functions/latest/dg/integrate-optimized.html) | Same page |

Wide resources are used only where AWS has no other way: `*` for log delivery, X-Ray and `SendTask*` of workers. An entry in `http_endpoints` lets
the role read the secrets of **all** EventBridge connections of this account and Region (`events!connection/*`), as AWS shows it: AWS does not
document the full name of such a secret.

#### Who may start it

`start_policy_json` on the role of the app, API, schedule or rule is all that is needed. It also covers versions and aliases.

| You need | Use |
| --- | --- |
| Always the newest definition | `arn` |
| A tested version, and a gradual change | `alias_arns["live"]` |
| To read the state of an execution | Your own statement with `states:DescribeExecution` on `arn:aws:states:<region>:<account>:execution:<name>:*`, and `kms:Decrypt` on the key |
| To answer a step with `.waitForTaskToken` | `states:SendTaskSuccess` and `states:SendTaskFailure` on `*` |

#### Versions and gradual changes

With an entry in `aliases`, or with `publish_versions = true`, each change of the workflow becomes a numbered version.

1. Start with `aliases = { live = {} }`. `live` always points to the newest version.
2. For a gradual change look at `version_arn`: its last number is live now, such as `4`. Change the definition **and** set
   `live = { percent = 10, other_version = 4 }`. One apply makes version 5 and gives it 10 percent of the starts.
3. Good: go back to `live = {}`. Bad: set `live = { version = 4 }`. This needs no new version.

- A version keeps its definition, role, logs and tracing, but not the **rights** of the role. Keep the old rights until nobody uses
  the old version.
- Running executions always finish with the definition they started with.
- Terraform does not move the percent by itself. Watch the metrics of `Alias` and `Version` in CloudWatch.

#### Activities

A step waits until your own program takes the task and answers, for example a server in your office or a person.

- The worker needs `worker_policy_json`, polls with `GetActivityTask`, and answers with `SendTaskSuccess` or `SendTaskFailure`.
- Set `HeartbeatSeconds` in the step. Without it and without a worker the execution waits up to a year.
- For new work prefer a queue with `.waitForTaskToken`: it needs no polling of Step Functions.

#### Key policy

The role uses the key with its own IAM rights, so the normal policy of `security/kms` is enough. Add these only when you need them:

| When | Principal | Actions | Condition |
| --- | --- | --- | --- |
| `execution_logs` | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` is the log group |
| `execution_logs` | `delivery.logs.amazonaws.com` | `kms:Decrypt` | `kms:EncryptionContext:SourceArn` is `arn:aws:logs:<region>:<account>:*` |
| `alarms`, `alerts` | `cloudwatch.amazonaws.com`, `events.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` on the key of the topic | `kms:EncryptionContext:aws:sns:topicArn` |

The role that runs Terraform needs `kms:DescribeKey`, `kms:GenerateDataKey` and `kms:Decrypt`. If the key is disabled or deleted, all
running executions fail, and the data of a deleted key is lost.

#### A new key

Running executions and old versions still need the key that they started with. So in one change:

1. Set the new `kms_key_arn`, or `encryption = "aws_key"`, and put the old key into `access.kms_keys`. With your own `role` give it the right there.
2. Remove it when no execution runs with it and no alias points to a version from before the change. A Standard execution can run a year.
3. Keep the key itself 90 days more, for the history.

That AWS uses the old key for running executions follows from its pages, but it has no direct sentence about it. For an Express workflow also give
who starts an old version `kms:Decrypt` on the old key: `start_policy_json` has only the new one.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Step Functions has no resource policy. Make a role in this account with `start_policy_json` that the other account may assume. For the other direction, a workflow that uses another account: `access.assume_roles`, and `Credentials` in the step |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS: call the module once more there. A workflow can only use services of its own Region |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_sfn_state_machine` | `name` | `application`, `environment`, `name` |
| | `definition`, `type` | Same name |
| | `role_arn` | `role`, or the role of the module |
| | `publish` | `publish_versions`, `aliases` |
| | `encryption_configuration` | `encryption`, `kms_key_arn`, `kms_data_key_reuse_period_seconds` |
| | `logging_configuration`, `tracing_configuration` | `execution_logs`, `tracing_enabled` |
| | `name_prefix`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_sfn_alias` | `name`, `description`, `routing_configuration` | `aliases` |
| | `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_sfn_activity` | `name`, `encryption_configuration` | `activities`, and the encryption of the module |
| All | `tags` | `tags` plus the governance tags. An alias has no tags |
| | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `name_prefix` | Names are fixed, so that the role can name the workflow |
| `timeouts` | The defaults of the provider are long enough |
| Action `aws_sfn_start_execution` | It starts an execution, it creates nothing. Use it in your own code |
| Files of a distributed Map in S3 | Buckets, folders and keys differ too much. Use `policy_statements` and [this page](https://docs.aws.amazon.com/step-functions/latest/dg/iam-policies-eg-dist-map.html) |

#### What this module cannot set

The Terraform provider has no argument for these (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Description of a version | Not possible together with `aliases` or `publish_versions`: they have already published the version | Write the change in the `Comment` of the definition |
| Deleting old versions | `aws stepfunctions delete-state-machine-version` | Only near 1000 versions |
| History of 30 in place of 90 days | A support case, for the whole account and Region | Only if a rule asks for it |

### Security & Compliance Guardrails

- **Least privilege.** The role has only the rights of your inputs, and only Step Functions can use it for this workflow.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **No personal data in logs by default.** `include_data = true` writes input and output into them.
- With `encryption = "aws_key"` the messages of `alerts` hold input and output of the execution. With your own key AWS leaves them out.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. A delete also removes all versions and the history. Protect it with an IAM policy |
| Backup and recovery | Not supported by AWS. The definition is in your code, and old versions can run again. Failed Standard executions can be started again from the failed step for 14 days |
| KMS encryption | Your key by default, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | Step Functions has only HTTPS. `http_endpoints` takes only `https://` |
| Logs | `execution_logs`, off by default, 3 days, with your key, without input and output |
| Alarms and alerts | `alarms` for metrics and `alerts` for events, off by default |
| IAM | One role with the rights of `access`. More with `policy_statements`, `managed_policy_arns` and `permissions_boundary_arn`, or your own `role` |
| Public access | Never. For a public API put API Gateway in front |
| High availability | More than one zone, managed by AWS |
| Secrets | None. An EventBridge connection holds the login of an HTTP API |
| Cost | Nothing while idle, except activities with your worker and the key. See [prices](https://aws.amazon.com/step-functions/pricing/) |

#### Alarms

Off by default. `create = true` turns them on, `disabled` skips single keys, `thresholds` changes the numbers.

| Key | Fires when | Default |
| --- | --- | --- |
| `failed` | So many executions failed in 5 minutes | 1 |
| `timed_out` | So many executions ran into their time limit in 5 minutes | 1 |
| `throttled` | So many changes of state were slowed down in 5 minutes. Only with `STANDARD` | 1 |
| `slow` | The slowest 5 percent of the executions took so many **seconds** | Only with an entry in `thresholds` |

The alarms count all executions, also of versions and aliases.

#### Alerts

Off by default, only for `STANDARD`. Each entry sends one message for each execution to one SNS topic. `enabled = false` pauses it.

| Event | When | In the default |
| --- | --- | --- |
| `failed`, `timed_out`, `aborted` | The execution ended badly, or somebody stopped it | Yes |
| `started`, `succeeded` | Each start and each good end. Many messages | No |
| `pending_redrive` | A distributed Map waits to be started again | No |

The topic must allow `events.amazonaws.com`, and so must its key. The complete example shows both.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and Step Functions was in no AWS list of retired services.

## Usage Examples

### Minimal Working Example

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

module "order_flow" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "order-flow"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  definition = jsonencode({
    StartAt = "ChargeCard"

    States = {
      ChargeCard = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        Parameters = { FunctionName = "arn:aws:lambda:us-east-1:111122223333:function:charge-card", "Payload.$" = "$" }
        End        = true
      }
    }
  })

  access = {
    functions = ["arn:aws:lambda:us-east-1:111122223333:function:charge-card"]
  }
}
```

### Complete Production Example

1. `order_flow` uses every input except `role`: it calls an Express workflow, an activity, a payment API, a table, an ECS task, a queue, a
   function of a partner account, an event bus, a distributed Map, a Glue job and a topic.
2. `validate_order` is an Express workflow that `order_flow` starts and waits for. The call succeeds also when that workflow fails, so `IsValid`
   looks at its `Status`.
3. `shop_role` starts the workflow, `fraud_worker_role` answers the activity.

**A gradual change:** change the definition and set `old_version` to the version that is live. The new one gets 10 percent. Remove
`old_version` to finish.

The functions, table, cluster, job, connection and roles must exist before the workflow runs. All IDs are placeholders. These cannot be
combined: `role` with `access`, `policy_statements`, `managed_policy_arns` and `permissions_boundary_arn`; `kms_key_arn` with
`encryption = "aws_key"`; `EXPRESS` with `activities` and `alerts`.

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

variable "old_version" {
  description = "Number of the version that is live now, while a new one gets 10 percent of the orders. null sends all orders to the newest version."
  type        = number
  default     = null
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-order-flow-alerts"
  function_prefix = "arn:aws:lambda:${local.region}:${local.account_id}:function"
  table_arn       = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-orders"
  payment_api     = "arn:aws:events:${local.region}:${local.account_id}:connection/payment-api/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  partner_role    = "arn:aws:iam::${local.partner_account}:role/book-shipping"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "order-flow"

  key_policy_statements = {
    log-groups = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/step-functions/shop-prod-*"]
      }]
    }
  }

  service_principals = {
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:aws:logs:${local.region}:${local.account_id}:*" }
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "order-flow-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "invoices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "invoices"
  kms_key_arn = module.kms.arn
}

module "validate_order" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "validate-order"
  type             = "EXPRESS"
  encryption       = "customer_key"
  kms_key_arn      = module.kms.arn
  publish_versions = true

  definition = jsonencode({
    StartAt = "Validate"

    States = {
      Validate = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        Parameters = { FunctionName = "${local.function_prefix}:validate-order", "Payload.$" = "$" }
        Retry      = [{ ErrorEquals = ["Lambda.TooManyRequestsException", "Lambda.ServiceException"], MaxAttempts = 3, BackoffRate = 2 }]
        End        = true
      }
    }
  })

  access = {
    functions = ["${local.function_prefix}:validate-order"]
  }

  execution_logs = { create = true, level = "ERROR" }
}

module "order_flow" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application                       = "shop"
  environment                       = "prod"
  name                              = "order-flow"
  tags                              = { Team = "orders" }
  type                              = "STANDARD"
  encryption                        = "customer_key"
  kms_key_arn                       = module.kms.arn
  kms_data_key_reuse_period_seconds = 900
  managed_policy_arns               = ["arn:aws:iam::${local.account_id}:policy/read-price-list"]
  permissions_boundary_arn          = "arn:aws:iam::${local.account_id}:policy/workload-boundary"
  tracing_enabled                   = true
  activities                        = ["check-fraud"]

  definition = jsonencode({
    Comment        = "Takes one order from payment to delivery."
    QueryLanguage  = "JSONata"
    StartAt        = "ValidateOrder"
    TimeoutSeconds = 172800

    States = {
      ValidateOrder = {
        Type      = "Task"
        Resource  = "arn:aws:states:::aws-sdk:sfn:startSyncExecution"
        Arguments = { StateMachineArn = module.validate_order.arn, Input = "{% $string($states.input) %}" }
        Assign    = { order = "{% $states.input %}", check = "{% $states.result.Status %}" }
        Next      = "IsValid"
      }

      IsValid = {
        Type    = "Choice"
        Choices = [{ Condition = "{% $check = 'SUCCEEDED' %}", Next = "CheckFraud" }]
        Default = "Failed"
      }

      CheckFraud = {
        Type             = "Task"
        Resource         = module.order_flow.activity_arns["check-fraud"]
        Arguments        = "{% $order %}"
        HeartbeatSeconds = 300
        TimeoutSeconds   = 86400
        Next             = "ChargeCard"
      }

      ChargeCard = {
        Type     = "Task"
        Resource = "arn:aws:states:::http:invoke"
        Arguments = {
          ApiEndpoint      = "https://api.example.com/payments"
          Method           = "POST"
          InvocationConfig = { ConnectionArn = local.payment_api }
          RequestBody      = { order = "{% $order.id %}", amount = "{% $order.amount %}" }
        }
        Catch = [{ ErrorEquals = ["States.ALL"], Next = "PaymentFailed" }]
        Next  = "SaveOrder"
      }

      SaveOrder = {
        Type     = "Task"
        Resource = "arn:aws:states:::dynamodb:putItem"
        Arguments = {
          TableName = "shop-prod-orders"
          Item      = { id = { S = "{% $order.id %}" }, state = { S = "paid" } }
        }
        Next = "MakeInvoice"
      }

      MakeInvoice = {
        Type     = "Task"
        Resource = "arn:aws:states:::ecs:runTask.sync"
        Arguments = {
          LaunchType           = "FARGATE"
          Cluster              = "arn:aws:ecs:${local.region}:${local.account_id}:cluster/shop-prod"
          TaskDefinition       = "arn:aws:ecs:${local.region}:${local.account_id}:task-definition/make-invoice"
          NetworkConfiguration = { AwsvpcConfiguration = { Subnets = ["subnet-0123456789abcdef0"], AssignPublicIp = "DISABLED" } }
        }
        Next = "SendInvoice"
      }

      SendInvoice = {
        Type      = "Task"
        Resource  = "arn:aws:states:::sqs:sendMessage"
        Arguments = { QueueUrl = module.invoices.url, MessageBody = { order = "{% $order.id %}" } }
        Next      = "BookShipping"
      }

      BookShipping = {
        Type        = "Task"
        Resource    = "arn:aws:states:::lambda:invoke"
        Credentials = { RoleArn = local.partner_role }
        Arguments   = { FunctionName = "arn:aws:lambda:${local.region}:${local.partner_account}:function:book-shipping", Payload = "{% $order %}" }
        Next        = "TellOthers"
      }

      TellOthers = {
        Type     = "Task"
        Resource = "arn:aws:states:::events:putEvents"
        Arguments = {
          Entries = [{ Source = "shop.orders", DetailType = "OrderPaid", EventBusName = "default", Detail = { order = "{% $order.id %}" } }]
        }
        Next = "UpdateStock"
      }

      UpdateStock = {
        Type  = "Map"
        Items = "{% $order.items %}"
        ItemProcessor = {
          ProcessorConfig = { Mode = "DISTRIBUTED", ExecutionType = "EXPRESS" }
          StartAt         = "Reserve"
          States = {
            Reserve = {
              Type      = "Task"
              Resource  = "arn:aws:states:::lambda:invoke"
              Arguments = { FunctionName = "${local.function_prefix}:reserve-item:live", Payload = "{% $states.input %}" }
              End       = true
            }
          }
        }
        MaxConcurrency = 20
        Next           = "WriteReport"
      }

      WriteReport = {
        Type      = "Task"
        Resource  = "arn:aws:states:::glue:startJobRun.sync"
        Arguments = { JobName = "order-report" }
        End       = true
      }

      PaymentFailed = {
        Type      = "Task"
        Resource  = "arn:aws:states:::sns:publish"
        Arguments = { TopicArn = module.alerts.arn, Message = "{% 'Payment failed for order ' & $order.id %}" }
        Next      = "Failed"
      }

      Failed = { Type = "Fail", Error = "OrderFailed" }
    }
  })

  access = {
    functions       = ["${local.function_prefix}:reserve-item:live"]
    state_machines  = [module.validate_order.arn]
    queues          = [module.invoices.arn]
    topics          = [module.alerts.arn]
    tables          = [local.table_arn]
    event_buses     = ["arn:aws:events:${local.region}:${local.account_id}:event-bus/default"]
    assume_roles    = [local.partner_role]
    kms_keys        = [module.kms.arn]
    distributed_map = true

    ecs_tasks = [{
      cluster_arn         = "arn:aws:ecs:${local.region}:${local.account_id}:cluster/shop-prod"
      task_definition_arn = "arn:aws:ecs:${local.region}:${local.account_id}:task-definition/make-invoice"
      role_arns           = ["arn:aws:iam::${local.account_id}:role/make-invoice", "arn:aws:iam::${local.account_id}:role/make-invoice-execution"]
    }]

    http_endpoints = {
      Payments = {
        url            = "https://api.example.com/payments"
        methods        = ["POST"]
        connection_arn = local.payment_api
      }
    }
  }

  policy_statements = {
    RunReport = {
      effect    = "Allow"
      actions   = ["glue:BatchStopJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:StartJobRun"]
      resources = ["arn:aws:glue:${local.region}:${local.account_id}:job/order-report"]
      conditions = [
        { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
      ]
    }
  }

  publish_versions = true

  aliases = {
    live = {
      description   = "What the shop starts."
      percent       = var.old_version == null ? 100 : 10
      other_version = var.old_version
    }

    first = { version = 1 }
  }

  execution_logs = {
    create            = true
    level             = "ALL"
    include_data      = false
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["throttled"]
    thresholds    = { failed = 5, slow = 3600 }
  }

  alerts = {
    problems = {
      sns_topic_arn = module.alerts.arn
      events        = ["aborted", "failed", "timed_out"]
      enabled       = true
    }
  }
}

module "shop_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "checkout"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    start-order-flow = { json = module.order_flow.start_policy_json }
  }
}

module "fraud_worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "fraud-worker"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    take-tasks = { json = module.order_flow.worker_policy_json }
  }
}

output "start_with" {
  description = "ARN that the shop starts."
  value       = module.order_flow.alias_arns["live"]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`. **A change replaces the workflow** | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. **A change replaces the workflow** | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 80 characters. **A change replaces the workflow** | `string` | `**Required**` | Yes |
| `definition` | The workflow as JSON with `StartAt` and `States`, at most 1 MB. See [The definition](#the-definition) | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `type` | `STANDARD` or `EXPRESS`. **A change replaces the workflow** | `string` | `"STANDARD"` | No |
| `encryption` | `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `kms_data_key_reuse_period_seconds` | How long AWS uses one data key, 60 to 900. `null` means 300. Longer costs less in KMS. Only with `customer_key` | `number` | `null` | No |
| `access` | What the workflow may use: `{ functions, state_machines, queues, topics, tables, event_buses, assume_roles, kms_keys, ecs_tasks = [{ cluster_arn, task_definition_arn, role_arns }], http_endpoints = { <label> = { url, connection_arn, methods = ["GET"] } }, distributed_map = false }`. See [What the workflow may use](#what-the-workflow-may-use) | `object({...})` | `{}` | No |
| `policy_statements` | Sid to `{ effect = "Allow", actions, resources, conditions = [{ test, variable, values }] }`, for all other services | `map(object({...}))` | `{}` | No |
| `managed_policy_arns` | More policies for the role | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Policy that limits the role | `string` | `null` | No |
| `role` | `{ arn }` of your own role, in place of the one of the module | `object({...})` | `null` | No |
| `publish_versions` | Publishes a version at each change, also without an alias | `bool` | `false` | No |
| `aliases` | Name to `{ description, version, percent = 100, other_version }`. See [Versions and gradual changes](#versions-and-gradual-changes) | `map(object({...}))` | `{}` | No |
| `activities` | Names of [activities](#activities) | `set(string)` | `[]` | No |
| `execution_logs` | `{ create = false, level = "ALL", include_data = false, retention_in_days = 3 }`. `level` is `ALL`, `ERROR` or `FATAL` | `object({...})` | `{}` | No |
| `tracing_enabled` | Traces to X-Ray. Costs money | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`, see [Alerts](#alerts) | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The ARN again: AWS uses it as the ID | No |
| `arn` | ARN of the workflow, for what starts it, such as `integration/eventbridge/scheduler` | No |
| `alias_arns` | Alias to its ARN, for the same use | No |
| `version_arn` | ARN of the newest version. Its last number goes into `aliases`. `null` without versions | No |
| `role_arn` | Role of the workflow, for a bucket or key policy, or a role in another account | No |
| `start_policy_json` | Starts this workflow. For `inline_policies` of `security/iam/role` | No |
| `activity_arns` | Activity to its ARN, for `definition` and the worker | No |
| `worker_policy_json` | Takes and answers tasks of the activities. For `inline_policies` of `security/iam/role`. `null` without activities | No |
| `log_group_arn` | Log group, for `observability/cloudwatch/export`. `null` without `execution_logs` | No |
| `alarm_arns` | Alarm key to ARN, for example for rollbacks in `management/appconfig` | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `type` | **A new workflow with a new history.** Versions and aliases are lost, and running executions stop |
| `definition`, `access`, `execution_logs`, `tracing_enabled` | In place. Running executions keep their definition, but use the new rights |
| `kms_key_arn`, `encryption` | In place for the workflow. **Put the old key into `access.kms_keys` in the same change**, see [A new key](#a-new-key). **Activities are made again** and lose waiting tasks |
| An activity or alias removed | Deleted at once. Who still uses its ARN gets an error |
| `aliases` and `publish_versions` removed | No new versions. The old ones stay in AWS until the workflow is deleted |

#### Move from 3.1.0

The name stays the same, so the workflow and its history stay.

- `lambda_function_arns` is now `access.functions`. An empty list no longer allows all functions.
- `cloudwatch_logs` is now `execution_logs`: off by default, and without input and output. The log group has a new name, so **old logs are
  deleted**.
- X-Ray (`tracing_enabled`) is now off by default.
- The outputs `state_machine_arn` and `state_machine_name` are gone. Use `arn`.
- The role has a new name. Change key and bucket policies that name it.

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `invalid Step Functions State Machine definition` at plan | AWS found a mistake in the definition | Read the message, it names the state |
| `not authorized to access the Log Destination` at apply | The new rights of the role are not everywhere yet, or your own `role` lacks them | Apply again |
| `AccessDenied` in a step | Missing in `access` or `policy_statements`, or the key of a queue or another workflow is not in `kms_keys` | Add it |
| An execution hangs in a `.sync` step | The rights to follow the job are missing | [What the workflow may use](#what-the-workflow-may-use) |
| `ResourceNotFound` for an alias | `version` or `other_version` does not exist | Look at the versions in the console |
| A long execution fails after 25,000 events | The history of a Standard execution is full | Use a distributed Map, or start a new execution for the rest |

#### Quotas

256 KiB for the input and output of a step, 1 MB for the definition, 25,000 events in the history of a Standard execution, 1,000,000 open
executions, 1000 versions and 100 aliases. The rate of state changes is 800 or 5,000 a second, depending on the Region, and new accounts
have less; AWS can raise it. All policies of `access` together have at most 10,240 characters. See
[the quotas](https://docs.aws.amazon.com/step-functions/latest/dg/service-quotas.html).

#### Not confirmed

- Which `aws:SourceArn` AWS sends for a version, an alias or a distributed Map when it takes the role. The role accepts the ARN of this
  workflow with and without such an ending.
- That a distributed Map uses the same encryption context of the key as the workflow itself.
- That the rights `logs:PutResourcePolicy` and `logs:DescribeResourcePolicies` could be left out, because the module writes the policy of
  the log group itself. AWS lists them, so the role has them.
- That AWS makes an activity again at once with the same name after a delete.

#### Sandbox test

`tests/sandbox` creates a Standard workflow with your key, then with an alias, an activity, logs, X-Ray and alarms, then a second version
with a gradual change, then with the key of AWS, and an Express workflow with logs. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1` and starts no execution, so it does not prove the rights of `access`.
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- Standard and Express: https://docs.aws.amazon.com/step-functions/latest/dg/choosing-workflow-type.html
- Rights for each service: https://docs.aws.amazon.com/step-functions/latest/dg/service-integration-iam-templates.html
- `.sync` and tokens: https://docs.aws.amazon.com/step-functions/latest/dg/connect-to-resource.html
- HTTP calls: https://docs.aws.amazon.com/step-functions/latest/dg/call-https-apis.html
- Other accounts: https://docs.aws.amazon.com/step-functions/latest/dg/concepts-access-cross-acct-resources.html
- KMS: https://docs.aws.amazon.com/step-functions/latest/dg/encryption-at-rest.html
- Logs: https://docs.aws.amazon.com/step-functions/latest/dg/cw-logs.html
- Versions and aliases: https://docs.aws.amazon.com/step-functions/latest/dg/concepts-cd-aliasing-versioning.html
- Metrics: https://docs.aws.amazon.com/step-functions/latest/dg/procedure-cw-metrics.html
- Events: https://docs.aws.amazon.com/step-functions/latest/dg/eventbridge-integration.html
