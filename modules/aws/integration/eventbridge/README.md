# AWS EventBridge Module

The `eventbridge` module provisions custom Amazon EventBridge event buses with KMS encryption, event routing rules, dead-letter queue (DLQ) integration, and cross-service invocation targets.

## Architecture & Managed Resources

- `aws_cloudwatch_event_bus.this`: Primary custom event bus.
- `aws_cloudwatch_event_rule.this`: Pattern-matching and scheduled event rules.
- `aws_cloudwatch_event_target.this`: Invocation targets (Lambda, SQS, Batch, Step Functions).
- `aws_cloudwatch_event_bus_policy.this`: Resource policy on the custom bus this module creates (only when `bus_policy` is set and `create_bus = true`).
- `aws_cloudwatch_log_group.this`: Optional log group `/aws/events/<rendered name>` (only when `cloudwatch_logs` is set).
- `aws_cloudwatch_event_archive.this`: Optional archives on the custom bus, one per `archives` key, named `<rendered name>-<key>`.
- `aws_scheduler_schedule.this`: Optional EventBridge Scheduler schedules in the `default` group, one per `schedules` key, named `<rendered name>-<key>`.
- `data.aws_kms_key.this` and `data.aws_caller_identity.current`: inline check of `kms_key_arn` (standard 03 section 3.3). No key is created.

When `create_bus = false`, rules and targets attach to the default event bus. The module does not
create, change or write a policy on that bus.

### Security & Compliance Guardrails

- **Mandatory KMS CMK**: Custom event bus encryption at rest is strictly required (`kms_key_arn`).
- **Dead-Letter Resiliency**: Supports dead-letter queue routing for unprocessed events.
- **Bus policy on the module's own bus only**: `bus_policy` requires `create_bus = true`. A plan with
  `bus_policy` set and `create_bus = false` fails validation.

### Region-wide and account-wide policies are the caller's responsibility

This module manages no Region-wide or account-wide policy:

- **Default event bus policy**: the default event bus is one per Region and shared by the whole
  account. Manage its `aws_cloudwatch_event_bus_policy` in the caller stack that owns the account
  baseline, not through this module.
- **CloudWatch Logs resource policy**: the module writes no `aws_cloudwatch_log_resource_policy`.
  An account-wide CloudWatch Logs resource policy is limited per Region and shared by every
  service in the account. If a rule targets the log group from `cloudwatch_logs`, the caller grants
  `events.amazonaws.com` `logs:CreateLogStream` and `logs:PutLogEvents` on
  `<log_group_arn>:*`, for example through a per-log-group policy from
  `observability/cloudwatch/log-group` or the account's own resource policy.

---

## Requirements & Providers

| Requirement | Version |
| --- | --- |
| `terraform` | `>= 1.17.0` |
| `aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` 6.75.0. Schedules are created with the `default` group; schedule
groups, API destinations, Pipes and Schema Registry are not in this module.

---

## Usage Examples

### Minimal Working Example

```hcl
module "eventbridge" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "bus"
  kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/bc4465aa-1234-5678-abcd-0123456789ab"
}
```

### Complete Production Example

```hcl
module "eventbridge" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/bc4465aa-1234-5678-abcd-0123456789ab"
  create_bus  = true

  rules = {
    order_created = {
      description   = "Route newly created order events"
      event_pattern = jsonencode({
        "source"      = ["app.orders"]
        "detail-type" = ["OrderCreated"]
      })
    }
  }

  targets = {
    dispatch_queue = {
      rule_name       = "order_created"
      arn             = "arn:aws:sqs:us-west-2:111122223333:order-queue"
      dead_letter_arn = "arn:aws:sqs:us-west-2:111122223333:order-dlq"
      retry_policy = {
        maximum_event_age_in_seconds = 86400
        maximum_retry_attempts       = 5
      }
    }
  }

  tags = {
    Messaging = "EnterpriseBus"
  }
}
```

---

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | The name of the application. | `string` | **Required** | Yes |
| `environment` | Deployment environment label: one of dev, staging, prod. | `string` | **Required** | Yes |
| `name` | Name suffix; rendered as `<application>-<environment>-<name>` (1 to 40 lowercase letters, digits, hyphens). | `string` | **Required** | Yes |
| `create_bus` | Controls whether to create a custom event bus. If false, rules and targets attach to the default event bus and bus_policy must be null. | `bool` | `true` | No |
| `bus_name` | The name of the event bus to create (required if create_bus is true). | `string` | `""` | No |
| `kms_key_arn` | ARN or key ID of the customer managed key that encrypts the bus, archives and schedules. Aliases rejected. Checked inline: enabled, customer managed, SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT, same account. | `string` | **Required** | Yes |
| `archives` | Map of archives on the custom bus (`description`, `event_pattern`, `retention_days` 0 to 3653). Requires `create_bus = true`. | `map(object({...}))` | `{}` | No |
| `schedules` | Map of Scheduler schedules (`schedule_expression`, `schedule_expression_timezone`, `description`, `state`, `target_arn`, `role_arn`, `input`). | `map(object({...}))` | `{}` | No |
| `bus_tags` | A map of tags to assign to the event bus. | `map(string)` | `{}` | No |
| `rules` | Map of EventBridge rules to create. The key is the rule name. | `map(object({...}))` | `{}` | No |
| `targets` | Map of targets to associate with the EventBridge rules. | `map(object({...}))` | `{}` | No |
| `bus_policy` | JSON resource policy for the custom event bus this module creates. Requires create_bus = true; the module never writes a policy on the default bus or on a bus it does not create. | `string` | `null` | No |
| `tags` | Common tags to apply to all resources. | `map(string)` | `{}` | No |
| `cloudwatch_logs` | Creates a log group named /aws/events/<rendered name>. The module writes no CloudWatch Logs resource policy; the caller grants EventBridge write access. | `object({...})` | `null` | No |

---

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `event_rules` | Map of created EventBridge rules containing their ARNs. | No |
| `bus_arn` | The ARN of the EventBridge bus. | No |
| `bus_name` | The name of the EventBridge bus. | No |
| `log_group_arn` | ARN of the log group created when cloudwatch_logs is set, or null. Use it to scope the caller's CloudWatch Logs resource policy. | No |
| `archive_arns` | Map of archive key to archive ARN. | No |
| `schedule_arns` | Map of schedule key to schedule ARN. | No |

## Caller key policy

The key passed as `kms_key_arn` must let `events.amazonaws.com` (event bus, archives) and
`scheduler.amazonaws.com` (schedules) call `kms:GenerateDataKey` and `kms:Decrypt`, and the
schedule's role must be allowed to use the key for its target. The module does not change the
key policy; build those statements in the stack that calls `security/kms`.

## Deferred

API destinations and connections, Pipes, Schema Registry, global endpoints, schedule groups, and
the EventBridge CloudWatch Logs resource policy (caller owns it, see above).

Standard 09 names `aws_eventbridgev2_event_bus` as the current bus resource. This module still uses
`aws_cloudwatch_event_bus`: switching would recreate the bus, so it is a separate, breaking change.
