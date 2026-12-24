# AWS EventBridge Scheduler Module

Creates one schedule group with any number of schedules. A schedule starts something at a time: a Lambda function, a container, a
workflow, a message, or any other AWS API call. It runs every few minutes, at a time of day in your time zone, or once.

With only the required inputs you get an empty group. Each schedule has 24 hours of retries, an input that is encrypted with your KMS key,
and a role that can reach only the targets that you name.

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| schedule
  group["aws_scheduler_schedule_group.this"] --> schedule["aws_scheduler_schedule.this[label]"]
  role["module.role[0]"] -->|role_arn| schedule
  schedule -->|target| target["Lambda, SQS, SNS, ECS, Step Functions, event bus ..."]
  schedule -->|universal| api[Any AWS API call]
  schedule -->|dead_letter_queue| queue[Your SQS queue]
  group -->|alarms| alarm[alarm] --> sns[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_scheduler_schedule_group.this` | Always | `application`, `environment`, `name`, `tags` |
| `aws_scheduler_schedule.this["<label>"]` | One for each entry | `schedules`, `encryption`, `kms_key_arn` |
| `module.role[0]` | With a schedule, unless you bring your own role | `role`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.alarms` | With `alarms` | `alarms` |

For events, such as "a file was uploaded", use [`eventbridge/rules`](../rules) or [`eventbridge/event-bus`](../event-bus). Scheduled rules of
EventBridge are legacy: this module replaces them.

#### When it runs

| `expression` | Meaning |
| --- | --- |
| `rate(5 minutes)` | Every 5 minutes, from now or from `start_date`. Also `hours` and `days`. A day is always 24 hours |
| `cron(0 6 ? * MON-FRI *)` | 6:00 on every working day. The fields are minute, hour, day, month, weekday, year. Either day or weekday is `?` |
| `cron(0 8 L * ? *)` | 8:00 on the last day of each month |
| `at(2027-11-26T00:00:00)` | Once, at this time |

- **`timezone`** is UTC by default. With `Europe/Berlin` a schedule follows summer and winter time. A time that does not exist on the day of the
  change is left out, and a time that comes twice runs once.
- A run starts within the minute, not at its first second. The shortest time between two runs is 1 minute.
- `flexible_window_minutes` lets AWS start somewhere in this time after the planned one. Use it when many schedules start at once.
- `enabled = false` pauses a schedule. **A schedule with `at()` in the past can run at once when you turn it on again.**
- `delete_after_completion = true` lets AWS delete a schedule after its last run. Terraform then wants to create it again, so remove the entry
  after the run. It is made for apps that create schedules themselves.
- **AWS can start a run more than once**, for example after a timeout. The target must accept that.

#### Fields of a schedule

| Field | Default | Meaning |
| --- | --- | --- |
| `expression` | Required | See [When it runs](#when-it-runs) |
| `timezone` | `"UTC"` | Name of the IANA database |
| `description`, `enabled` | `null`, `true` | |
| `start_date`, `end_date` | `null` | Such as `2027-01-31T08:00:00Z`. Not with `at()` |
| `flexible_window_minutes` | `null` | 1 to 1440 |
| `delete_after_completion` | `false` | Needs `at()` or `end_date` |
| `retry` | `{ max_age_seconds = 86400, max_attempts = 185 }` | 60 to 86400, and 0 to 185 |
| `dead_letter_queue` | `null` | `{ arn, kms_key_arn }` |
| `target` | Required | `type`, `arn`, `input`, `kms_key_arn`, `pass_role_arns`, and the settings of the type, see [Targets](#targets) |

#### Targets

| `type` | `arn` | Own settings | `input` |
| --- | --- | --- | --- |
| `lambda` | Function, version or alias | | JSON |
| `step-functions` | State machine or alias | | JSON |
| `sqs` | Queue | `sqs = { message_group_id }`, needed for FIFO. The queue needs `content_based_deduplication` | Text of the message |
| `sns` | Standard topic | | Text of the message |
| `event-bus` | Default or classic bus | `event = { source, detail_type }`, needed | JSON, the detail of the event |
| `ecs` | **Cluster** | `ecs`, needed, and `pass_role_arns` | JSON with overrides, such as `containerOverrides` |
| `kinesis` | Stream | `kinesis = { partition_key }`, needed | Text |
| `firehose` | Firehose stream | | Text |
| `codebuild`, `codepipeline` | Project, pipeline | | |
| `sagemaker-pipeline` | Pipeline | `sagemaker = { parameters }` | |
| `universal` | None | `universal`, needed | JSON, the parameters of the API call |

- `input` can have `<aws.scheduler.scheduled-time>`, `<aws.scheduler.schedule-arn>`, `<aws.scheduler.execution-id>` and
  `<aws.scheduler.attempt-number>`. AWS fills them in.
- `kms_key_arn` in `target` is the key of the queue, topic or stream. The role may then use it.
- **ECS** needs the execution role and the task role of the task definition in `pass_role_arns`, or the task does not start.

**Any AWS API call** works with `universal`. The names are those of the AWS SDK, and the rights are yours to name:

```hcl
target = {
  type  = "universal"
  input = jsonencode({ DbInstanceIdentifier = "shop-test" })

  universal = {
    service       = "rds"
    action        = "stopDBInstance"
    iam_actions   = ["rds:StopDBInstance"]
    iam_resources = ["arn:aws:rds:us-east-1:111122223333:db:shop-test"]
  }
}
```

- `service` can differ from the name in IAM: Step Functions is `sfn` here and `states:` in IAM.
- Calls that only read, such as `get`, `list` and `describe`, are not possible.
- **AWS does not check `input` at apply.** A wrong parameter fails at every run. Try it with `at()` and a `dead_letter_queue` first.
- If the call hands over a role, add it to `pass_role_arns`.

#### Failed runs

AWS tries 185 times in 24 hours by default (`retry`). For a job that must run now or not at all, set a shorter `max_age_seconds`.

- **Without a `dead_letter_queue` a failed run is lost**, and only the alarm `dropped_invocations` tells you.
- The message in the queue has the attributes `ERROR_CODE` and `ERROR_MESSAGE`. AWS does not try it again: start the job by hand.
- `dead_letter_queue` takes a standard queue and the ARN of its key. The role gets both rights, so the queue needs no policy in this account. Use the output `arn` of
  `integration/sqs`.
- A success means that the target took the call. If the function or task fails later, only its own logs and alarms show it.

#### Key policy

Your key encrypts only `input`. AWS uses it with the rights of others, so no statement for this is needed when the key trusts IAM of the account, as
`security/kms` does.

| Who | Needs on the key |
| --- | --- |
| The role of the schedules | `kms:Decrypt`. The module writes it, only for inputs of this group |
| The role that runs Terraform | `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:Decrypt` |
| `scheduler.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` on the key of an encrypted dead-letter queue. AWS asks for it in its troubleshooting guide, also when the role has the right. If both are really needed is not confirmed |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | The target can be an event bus of another account in the same Region, which must allow this account. The dead-letter queue can be in another account too. For other types AWS does not say it, so it is not confirmed. A schedule itself cannot be shared |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region. Targets are in the same Region |
| Copy it to other Regions | Not supported by AWS. A second call in another Region would run everything twice: keep it with `enabled = false` until you need it |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_scheduler_schedule_group` | `name`, `tags` | `application`, `environment`, `name`, `tags` |
| | `name_prefix`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_scheduler_schedule` | `name`, `group_name` | Names and label. Always the group of this call |
| | `schedule_expression`, `schedule_expression_timezone` | `expression`, `timezone` |
| | `description`, `start_date`, `end_date` | Same name |
| | `state`, `action_after_completion`, `flexible_time_window` | `enabled`, `delete_after_completion`, `flexible_window_minutes` |
| | `kms_key_arn` | `encryption`, `kms_key_arn` |
| | `target.arn`, `role_arn`, `input` | `target.arn` or `target.universal`, `role`, `target.input` |
| | `target.retry_policy`, `dead_letter_config` | `retry`, `dead_letter_queue` |
| | `target.sqs_parameters`, `kinesis_parameters`, `eventbridge_parameters`, `ecs_parameters`, `sagemaker_pipeline_parameters` | `target.sqs`, `kinesis`, `event`, `ecs`, `sagemaker` |
| | `name_prefix` | Not used |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Targets of Amazon Inspector Classic | AWS has shut it down |
| `name_prefix`, `timeouts` | Names are fixed, and the time limits of the provider are enough |
| A group that exists already, and the group `default` | The role trusts one group, and the alarms watch one group. Both work only when the group belongs to this call |
| Scheduled rules (`aws_cloudwatch_event_rule` with `schedule_expression`) | Legacy. This module replaces them |

#### What this module cannot set

The Terraform provider cannot set this (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| A new Custom Event Bus as the target (`EventBridgePutEventsV2Parameters`, `EventBridgePutRawEventsParameters`) | AWS CLI, or send to the `default` bus and let a rule of `eventbridge/rules` pass it on to the new bus: target type `event-bus` with the ARN of the new bus and its key in `kms_key_arn` | The way with the rule. Without the key the new bus refuses the event |

#### What Terraform does not show

- If a run worked. Look at the alarms and at the dead-letter queue.
- Schedules that an app or a person added to the group. They are deleted with the group.

### Security & Compliance Guardrails

- **One role with rights only for the targets in `schedules`.** It trusts only this group, so no other schedule can use it.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **`input` is encrypted, but it is in the Terraform state.** Never write a secret there. Name, time and target are encrypted with a key of AWS.
- `iam_actions` of a universal target takes no `*`. `*` in `iam_resources` is possible, because some API calls know no resource.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by EventBridge Scheduler. Deleting the group deletes all its schedules |
| Backup and recovery | Not needed: the schedules are in this code. Not supported by AWS Backup |
| KMS encryption | Your key by default for `input`, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | Always HTTPS |
| Logs | Not supported by EventBridge Scheduler. The dead-letter queue has the errors, and CloudTrail the changes |
| Alarms and alerts | Five alarms for the group, off by default. No alerts: AWS sends no events about runs |
| IAM | One role with least privilege, with your policies and boundary, or your own role |
| Public access | Never. ECS tasks get no public address by default (`assign_public_ip`) |
| High availability | More than one zone, managed by AWS |
| Secrets | None |
| Cost | You pay for each run above the free ones of the month, and for what the target does. See [prices](https://aws.amazon.com/eventbridge/pricing/) |

#### Alarms

Off by default. AWS has metrics for the group, not for one schedule. All count in 5 minutes, and start above the threshold, which is 0.

| Alarm | Meaning |
| --- | --- |
| `dropped_invocations` | AWS gave up on a run, after all retries |
| `target_errors` | A target returned an error. AWS may still try again |
| `throttled_invocations` | More runs than the quota of the account |
| `dead_letter_messages` | A failed run is in the dead-letter queue. Only with a `dead_letter_queue` |
| `lost_runs` | The dead-letter queue refused a failed run. Only with a `dead_letter_queue` |

If one schedule matters more than the others, give it its own call: it then has its own group and alarms.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and EventBridge Scheduler was not in the AWS lists of retired services.

## Usage Examples

### Minimal Working Example

```hcl
module "nightly" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "nightly"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  schedules = {
    report = {
      expression = "cron(0 2 * * ? *)"
      timezone   = "Europe/Berlin"
      target     = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-report" }
    }
  }
}
```

### Complete Production Example

1. `housekeeping` has six schedules: a message every 15 minutes, a workflow at 6:00 in Berlin, a container at night, an API call that stops a
   test database, an event for every rule that wants it, and one run at a fixed time.
2. `partner_reports` uses the key of AWS and your own role, and sends to an event bus in another account.

`encryption = "aws_key"` cannot be combined with `kms_key_arn`, and `role` not with `managed_policy_arns` or
`permissions_boundary_arn`. All IDs are placeholders, and so
are the functions, workflows, tasks and roles.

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

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "schedules"

  service_principals = {
    scheduler = {
      service         = "scheduler.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }

    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "schedule-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:${local.account_id}:alarm:*" }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "jobs"
  kms_key_arn = module.kms.arn
}

module "failed_runs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "failed-runs"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }
}

module "housekeeping" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "housekeeping"
  tags        = { Team = "platform" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  schedules = {
    sync-stock = {
      description             = "Asks the warehouse for its stock."
      expression              = "rate(15 minutes)"
      start_date              = "2027-01-01T00:00:00Z"
      flexible_window_minutes = 5
      retry                   = { max_age_seconds = 900, max_attempts = 3 }
      dead_letter_queue       = { arn = module.failed_runs.arn, kms_key_arn = module.kms.arn }

      target = {
        type        = "sqs"
        arn         = module.jobs.arn
        kms_key_arn = module.kms.arn
        input       = jsonencode({ job = "sync-stock", planned = "<aws.scheduler.scheduled-time>" })
      }
    }

    daily-report = {
      description       = "Sales of the day before, at 6 in Berlin, in summer and winter."
      expression        = "cron(0 6 ? * MON-FRI *)"
      timezone          = "Europe/Berlin"
      dead_letter_queue = { arn = module.failed_runs.arn, kms_key_arn = module.kms.arn }

      target = {
        type  = "step-functions"
        arn   = "arn:aws:states:us-east-1:${local.account_id}:stateMachine:shop-prod-report"
        input = jsonencode({ kind = "day" })
      }
    }

    clean-up = {
      description = "Deletes old carts."
      expression  = "cron(30 2 * * ? *)"

      target = {
        type           = "ecs"
        arn            = "arn:aws:ecs:us-east-1:${local.account_id}:cluster/shop-prod"
        pass_role_arns = ["arn:aws:iam::${local.account_id}:role/shop-prod-clean-up-execution", "arn:aws:iam::${local.account_id}:role/shop-prod-clean-up-task"]
        input          = jsonencode({ containerOverrides = [{ name = "app", command = ["bin/clean-up", "--carts"] }] })

        ecs = {
          task_definition_arn = "arn:aws:ecs:us-east-1:${local.account_id}:task-definition/shop-prod-clean-up"
          task_count          = 1
          launch_type         = "FARGATE"
          platform_version    = "LATEST"
          propagate_tags      = true

          network = {
            subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
            security_group_ids = ["sg-0123456789abcdef0"]
          }
        }
      }
    }

    stop-test-database = {
      description = "Saves cost at night. Any AWS API call works like this."
      expression  = "cron(0 20 * * ? *)"

      target = {
        type  = "universal"
        input = jsonencode({ DbInstanceIdentifier = "shop-test" })

        universal = {
          service       = "rds"
          action        = "stopDBInstance"
          iam_actions   = ["rds:StopDBInstance"]
          iam_resources = ["arn:aws:rds:us-east-1:${local.account_id}:db:shop-test"]
        }
      }
    }

    day-started = {
      description = "An event for every rule that wants it."
      expression  = "cron(0 0 * * ? *)"

      target = {
        type  = "event-bus"
        arn   = "arn:aws:events:us-east-1:${local.account_id}:event-bus/default"
        event = { source = "shop.clock", detail_type = "Day started" }
        input = "{}"
      }
    }

    campaign = {
      description             = "One time only."
      expression              = "at(2027-11-26T00:00:00)"
      timezone                = "America/New_York"
      enabled                 = true
      delete_after_completion = false
      target                  = { type = "lambda", arn = "arn:aws:lambda:us-east-1:${local.account_id}:function:shop-prod-campaign:live", input = jsonencode({ start = true }) }
    }
  }

  managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/shop-boundary"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["throttled_invocations"]
    thresholds    = { target_errors = 5 }
  }
}

module "partner_reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reports"
  encryption  = "aws_key"
  role        = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-partner-reports" }

  schedules = {
    monthly = {
      expression = "cron(0 4 1 * ? *)"
      target     = { type = "event-bus", arn = "arn:aws:events:us-east-1:${local.partner_account}:event-bus/reports", event = { source = "shop.reports", detail_type = "Month closed" }, input = "{}" }
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. Only a label | `string` | **Required** | Yes |
| `name` | Last part of the name. The full name has at most 62 characters, and with the label of a schedule 64 | `string` | **Required** | Yes |
| `tags` | At most 46 more tags. A single schedule has no tags | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for `input` | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `schedules` | Label to `{ expression, timezone, target, ... }`, see [Fields of a schedule](#fields-of-a-schedule) | `map(object({...}))` | `{}` | No |
| `role` | `{ arn }` of your own role, which must trust `scheduler.amazonaws.com`. By default the module makes one | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary of the role of the module | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

Fields of `ecs`: `task_definition_arn`, `task_count` (1), `launch_type`, `platform_version`, `capacity_providers` (name to `weight` and `base`),
`network` (`subnet_ids`, `security_group_ids`, `assign_public_ip`), `group`, `reference_id`, `tags`, `propagate_tags`, `managed_tags`,
`execute_command`, `placement_constraints` and `placement_strategies`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the group | No |
| `arn` | ARN of the group. For the trust of your own role in `security/iam/role`, as `source_arns` | No |
| `schedule_arns` | Label to ARN. For `inline_policies` of `security/iam/role`, when an app may change a schedule | No |
| `role_arn` | Role of the schedules, or `null`. For the policy of a target or its key in another account | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | The group and all schedules are made again. A run in this moment is missed |
| Another label | That schedule is made again. `rate()` starts to count again |
| Every other field | In place. AWS needs a short time until a change works, so a run just after it can still use the old settings |
| `rate()` without `start_date` | The first run is at once |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `The execution role you provide must allow AWS EventBridge Scheduler to assume the role` | Your own role does not trust `scheduler.amazonaws.com`, or limits it to another group | Trust `arn` of this module as `aws:SourceArn`, never a single schedule |
| `TargetErrorCount` rises, and nothing happens at the target | A wrong `input`, a missing right, or a deleted target | Read `ERROR_MESSAGE` in the dead-letter queue |
| The dead-letter queue stays empty, but runs fail | The queue refuses the message | Add the key of the queue, see [Key policy](#key-policy) |
| An ECS task does not start | `pass_role_arns` is missing | Add both roles of the task |
| A run one hour early or late | `timezone` is not set | Set it: UTC has no summer time |

#### Quotas

500 groups and 10 million schedules for each Region, 500 or 1,000 runs a second, and 256 KB for `input` (fixed). A schedule with `at()` counts also
after its run. The rights of the role have at most 10,240 characters: for very many different targets, use more than one call. See
[the list](https://docs.aws.amazon.com/scheduler/latest/UserGuide/scheduler-quotas.html).

#### Sandbox test

`tests/sandbox` creates four schedules with your key: a queue every minute, a topic, the `default` event bus and a universal target. Then it goes back
to one schedule with the key of AWS. It does not test ECS, another account, or if the messages arrive. The KMS key stays for 7 days. How to run it:
[Run the sandbox test](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

### AWS references

- [Schedule types](https://docs.aws.amazon.com/scheduler/latest/UserGuide/schedule-types.html)
- [Templated targets](https://docs.aws.amazon.com/scheduler/latest/UserGuide/managing-targets-templated.html) and
  [universal targets](https://docs.aws.amazon.com/scheduler/latest/UserGuide/managing-targets-universal.html)
- [Trust of the role](https://docs.aws.amazon.com/scheduler/latest/UserGuide/cross-service-confused-deputy-prevention.html) and
  [encryption](https://docs.aws.amazon.com/scheduler/latest/UserGuide/encryption-rest.html)
- [Metrics](https://docs.aws.amazon.com/scheduler/latest/UserGuide/monitoring-cloudwatch.html) and
  [troubleshooting](https://docs.aws.amazon.com/scheduler/latest/UserGuide/troubleshooting.html)
