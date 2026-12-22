# AWS CloudWatch Composite Alarm Module

Creates CloudWatch composite alarms from a map of definitions. Each composite alarm combines the
states of child alarms that are owned elsewhere (metric alarms from the `alarm` module or a service
module, or composite alarms from an earlier call of this module) with a rule such as
`ALARM(errors) AND NOT ALARM(deploy)`. One call creates one composite alarm per `alarms` key. Use it
to page once per incident instead of once per metric, and to silence alerts during deployments.

### Architecture & Managed Resources

```text
caller (pattern or stack)
  |  application, environment, name, sns_topic_arn, alarms{key => rule, child_alarms{child key => name or ARN}}
  v
observability/cloudwatch/composite-alarm
  `-- aws_cloudwatch_composite_alarm.this[key]   <application>-<environment>-<name>-<key>
          alarm_rule  -> child keys rendered to "<child name or ARN>"
          alarm_actions / ok_actions -> sns_topic_arn (or the per-alarm override)
          actions_suppressor -> a literal alarm name or ARN (optional)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_cloudwatch_composite_alarm` | Owned, one per `alarms` key | Primary and only resource. |
| Child alarms (metric, PromQL or composite) | Referenced (`child_alarms`) | Created by `observability/cloudwatch/alarm`, a service module, or an earlier call of this module. |
| Suppressor alarm | Referenced (`actions_suppressor.alarm`) | Any alarm; often a "deployment in progress" metric alarm. |
| SNS topic, its policy, its KMS key | Referenced (`sns_topic_arn`) | Owned by the caller (`integration/sns`). |
| Lambda, SSM OpsItem, Incident Manager, AIOps action targets | Referenced (per-alarm action lists) | Owned by the caller. The module checks the ARN family only. |

Out of scope: child metric alarms (the `alarm` module), alarm mute rules (`aws_cloudwatch_alarm_mute_rule`
is not used here; composites use `actions_suppressor`), the SNS topic and its policies, log alarms
(`PutLogAlarm` has no provider resource at 6.75.0), and a rule that references another composite of
the same call (nest composites with two module calls, see Rule Syntax).

**Actions.** `alarm_actions` and `ok_actions` default to `[sns_topic_arn]`, or `[]` when
`sns_topic_arn` is null. `insufficient_data_actions` defaults to `[]`. A per-alarm list replaces the
default, so `ok_actions = []` turns OK notifications off for one composite.

**Alarm keys.** This module defines no alarm keys of its own and creates no default alarms: it is
the composite alarm engine. Keys come from the caller and are documented in the calling pattern or
stack. There is no `create` input; an empty `alarms` map creates nothing.

**Baseline items that do not apply** (standard 03):

| Item | Why |
| --- | --- |
| `kms_key_arn` (3.3) and the `kms_key_arn` output (04) | `aws_cloudwatch_composite_alarm` has no encryption-at-rest argument. Alarm configuration is stored by CloudWatch. |
| `alarms` object with `create`, `disabled`, `thresholds` (3.1) | The module is the alarm engine, not a service module; it has no default alarms. |
| `permissions_boundary_arn` (3.4) | The module creates no IAM role. |
| Backup (3.2) | Alarm configuration is Terraform state; recovery is a re-apply. |
| `ha` (3.5) | CloudWatch alarms are regional; there is no AZ setting. Run the module in each Region that needs composites. |
| Logging (3.7) | The module creates no log group. Alarm history is kept by CloudWatch. |
| Top-level `create` (02) | Not allowed; an empty `alarms` map creates nothing. |

**Outputs deviation (standard 04).** A multi-alarm module has no single primary resource, so the
keyed maps `alarm_arns` and `alarm_names` replace the singular `id`, `arn` and `name`. `id` is not
exported; it equals the alarm name.

### Security & Compliance Guardrails

- **No encryption setting.** The resource does not support a customer managed key. Do not put
  secrets in descriptions or child names: they are stored in plain text in CloudWatch and in
  Terraform state. No input is `sensitive`.
- **Silent composites.** With `sns_topic_arn = null` and no per-alarm actions, composites change
  state but notify nobody. The module allows this.
- **Duplicate notifications.** If the child alarms have actions too, one incident notifies twice.
  Create children with `alarm_actions = []` and `ok_actions = []` (see `examples/complete`), or
  accept both.
- **Actions are not verified.** CloudWatch does not test alarm actions, and this module checks only
  the ARN family: `alarm_actions` accepts `sns`, `lambda`, `ssm` (OpsItems), `ssm-incidents` and
  `aiops`; `ok_actions` and `insufficient_data_actions` accept `sns` and `lambda`. A missing topic
  policy, Lambda permission or key grant fails silently at notification time.
- **Policies the action owners add** (not written by this module):

  | Target | Effect | Principal | Action | Condition |
  | --- | --- | --- | --- | --- |
  | SNS topic (written by `integration/sns`) | Allow | `cloudwatch.amazonaws.com` | `SNS:Publish` | `ArnLike aws:SourceArn = arn:aws:cloudwatch:<region>:<account>:alarm:*` and `StringEquals aws:SourceAccount = <account>` |
  | Lambda function (caller or `compute/lambda`) | Allow | `lambda.alarms.cloudwatch.amazonaws.com` | `lambda:InvokeFunction` | `StringEquals AWS:SourceAccount = <account>`, optionally `AWS:SourceArn` = the composite ARN |
  | SSM OpsItem, Incident Manager, AIOps | Caller-owned | | | Not verified by this module |

- **KMS key policy for an encrypted SNS topic.** This module has no key. When an action topic is
  encrypted with a customer managed key, the caller adds this statement when it creates the key
  with `security/kms`, as one `service_principals` entry. `security/kms` accepts exact action names
  only, and SNS supports only symmetric keys (`SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`):

  ```hcl
  service_principals = {
    cloudwatch_alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
  ```

  The SNS key management guide lists `kms:GenerateDataKey*` and `kms:Decrypt` with `Resource: "*"`.
  Whether SNS honours `aws:SourceAccount` for this principal is not yet confirmed (spec OQ13).
- **Deployer IAM** (the identity that runs Terraform): `cloudwatch:PutCompositeAlarm`,
  `cloudwatch:DescribeAlarms`, `cloudwatch:DeleteAlarms`, `cloudwatch:TagResource`,
  `cloudwatch:UntagResource`, `cloudwatch:ListTagsForResource`, and `iam:CreateServiceLinkedRole`
  when a composite uses a Systems Manager OpsItem action (`arn:aws:ssm:...:opsitem:...` in
  `alarm_actions`, as in `examples/complete`): CloudWatch creates its Systems Manager service-linked
  role on the first such alarm (PutCompositeAlarm API reference).
  `PutCompositeAlarm` is granted on `*`, so an SCP that narrows it blocks creation.
- **Suppression and mute rules.** A mute rule that targets a composite takes precedence over its
  `actions_suppressor`. Replacing the suppressor alarm discards an active suppression period.
- **No guardrails, no environment logic.** No default or check reads `environment`.
- Security best practices: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| hashicorp/aws | `>= 6.75.0` |

Validated against `hashicorp/aws` 6.75.0 (argument names checked with
`terraform providers schema -json`). The module declares no provider block and no provider alias;
the calling stack's `aws` provider sets the Region. The unit tests target the latest Terraform
release (validated on 1.16.0).

## Usage Examples

### Minimal Working Example

```hcl
module "composite_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/composite-alarm?ref=<version>"

  application   = "orders"
  environment   = "dev"
  name          = "health"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"

  alarms = {
    api = {
      description = "The orders API is failing outside a deploy. Check the API logs, then the last change."
      alarm_rule  = "ALARM(errors) AND NOT ALARM(deploy)"
      child_alarms = {
        errors = "orders-dev-api-error_rate"
        deploy = "orders-dev-api-deploy_in_progress"
      }
    }
  }
}
```

### Complete Production Example

Child alarm ARNs come from the `alarm` module, so Terraform creates the children first.

```hcl
module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"

  alarms = {
    error_rate = {
      description         = "5xx responses on the orders load balancer. Composite input only."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "HTTPCode_ELB_5XX_Count"
      statistic           = "Sum"
      period              = 60
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      alarm_actions       = []
      ok_actions          = []
    }
    latency_p99 = {
      description         = "p99 latency above 2 seconds. Composite input only."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "TargetResponseTime"
      extended_statistic  = "p99"
      period              = 60
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
      threshold           = 2
      alarm_actions       = []
      ok_actions          = []
    }
    queue_depth = {
      description         = "Orders queue backlog. Composite input only."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 5
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1000
      alarm_actions       = []
      ok_actions          = []
    }
    deploy_in_progress = {
      description         = "A deployment is running. Used only to suppress composite actions."
      namespace           = "Orders/Deploy"
      metric_name         = "InProgress"
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      alarm_actions       = []
      ok_actions          = []
    }
  }
}

module "composite_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/composite-alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "health"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"

  tags = {
    Team = "payments"
  }

  alarms = {
    api = {
      description = "The orders API is degraded. Follow the orders runbook, section API degraded."
      alarm_rule  = "(ALARM(errors) OR ALARM(latency)) AND ALARM(backlog)"
      child_alarms = {
        errors  = module.alarms.alarm_arns["error_rate"]
        latency = module.alarms.alarm_arns["latency_p99"]
        backlog = module.alarms.alarm_arns["queue_depth"]
      }
      actions_suppressor = {
        alarm            = module.alarms.alarm_arns["deploy_in_progress"]
        wait_period      = 120
        extension_period = 300
      }
    }

    any_two = {
      description = "Two or more API signals are in ALARM. Check the orders dashboard first."
      alarm_rule  = "AT_LEAST(2, ALARM, (errors, latency, backlog))"
      child_alarms = {
        errors  = module.alarms.alarm_arns["error_rate"]
        latency = module.alarms.alarm_arns["latency_p99"]
        backlog = module.alarms.alarm_arns["queue_depth"]
      }
      ok_actions = []
    }
  }
}
```

`examples/complete` adds load balancer and queue dimensions on the children, an SSM OpsItem action
and an `insufficient_data_actions` override.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of every rendered name and the `Application` tag. Non-empty, no control characters. | `string` | `**Required**` | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | `**Required**` | Yes |
| `name` | Name of the composite alarm set. Non-empty, no control characters. Use a different `name` from the `alarm` call that owns the children. | `string` | `**Required**` | Yes |
| `tags` | Caller tags merged under the mandatory tags. At most 46; no key starting with `aws:`. | `map(string)` | `{}` | No |
| `sns_topic_arn` | SNS topic ARN used as the default alarm and OK action. | `string` | `null` | No |
| `alarms` | Composite alarms keyed by stable alarm key (fields below). | `map(object({...}))` | `{}` | No |

Keys of `alarms` match `^[a-z][a-z0-9_]{0,63}$`. The rendered name
`<application>-<environment>-<name>-<key>` is at most 255 characters (`AlarmName` limit); it is not
truncated.

**`alarms` entry fields** (`description` and `alarm_rule` are required):

| Field | Type | Default | Maps to |
| --- | --- | --- | --- |
| `description` | `string` | `**Required**` | `alarm_description`. Say what to do when the alarm fires (put the runbook link here). |
| `alarm_rule` | `string` | `**Required**` | `alarm_rule`, after child keys are rendered (see Rule Syntax) |
| `child_alarms` | `map(string)`: child key to alarm name or ARN | `{}` | Resolved into `alarm_rule` |
| `actions_enabled` | `bool` | `true` | `actions_enabled` (ForceNew) |
| `alarm_actions` | `list(string)` | `null` (uses `[sns_topic_arn]`) | `alarm_actions` |
| `ok_actions` | `list(string)` | `null` (uses `[sns_topic_arn]`) | `ok_actions` |
| `insufficient_data_actions` | `list(string)` | `null` (uses `[]`) | `insufficient_data_actions` |
| `actions_suppressor` | `object({...})` | `null` (no block) | `actions_suppressor` block |
| `actions_suppressor.alarm` | `string` | `**Required**` in the object | `actions_suppressor.alarm`: a literal alarm name or ARN, not a `child_alarms` key |
| `actions_suppressor.wait_period` | `number` | `60` | `actions_suppressor.wait_period` (seconds) |
| `actions_suppressor.extension_period` | `number` | `60` | `actions_suppressor.extension_period` (seconds) |

The suppressor default of 60 seconds follows the AWS recommendation on the alarm suppression page.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `alarm_arns` | Map of alarm key to composite alarm ARN. `{}` when `alarms` is empty. | No |
| `alarm_names` | Map of alarm key to composite alarm name, read from the resource so a consumer gets a dependency on it. `{}` when `alarms` is empty. | No |

## Rule Syntax

`alarm_rule` is the AWS composite alarm expression with each alarm reference written as a **bare
child key** of the same alarm's `child_alarms`, never as a quoted name. The module renders each key
as `"<child value>"` and keeps the caller's whitespace.

```text
alarm_rule   = "ALARM(errors) AND NOT ALARM(deploy)"
child_alarms = { errors = "orders-prod-api-error_rate", deploy = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-prod-api-deploy" }
rendered     = ALARM("orders-prod-api-error_rate") AND NOT ALARM("arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-prod-api-deploy")
```

| Token | Meaning |
| --- | --- |
| `ALARM(key)`, `OK(key)`, `INSUFFICIENT_DATA(key)` | True when the child is in that state |
| `TRUE`, `FALSE` | Constants. `FALSE` is the recovery value for a broken composite (see Operations) |
| `AT_LEAST(M, STATE, (key, key, ...))` | True when at least `M` children (integer, or a percentage such as `50%`) are in `STATE`: `ALARM`, `OK`, `INSUFFICIENT_DATA`, `NOT ALARM`, `NOT OK` or `NOT INSUFFICIENT_DATA` |
| `AND`, `OR`, `NOT`, `(`, `)` | Operators and grouping |

Keywords are upper case and keys are lower case, so a key can never be read as a keyword. Writing
keys instead of names lets the module check the rule at plan time even when child ARNs are only
known after apply.

**Nesting composites.** A rule cannot reference another composite of the same call. Call the
module twice and pass the first call's `alarm_arns` into the second call's `child_alarms`.

**Prefer ARNs over names** in `child_alarms`. An ARN from another module's output gives Terraform a
dependency edge, so the child is created first and destroyed last. A literal name does not.

## Plan-time Validation

Every rule below fails at plan with a message that names the key, the value given and the allowed
values (standard 08 section 8.9). Each has a negative run in `tests/unit.tftest.hcl`.

| ID | Input | Rule |
| --- | --- | --- |
| V02 | `application`, `name` | Non-empty; no ASCII control characters |
| | `environment` | `dev`, `staging` or `prod` |
| | `tags` | At most 46 entries; no key starting with `aws:` (any casing) |
| | `sns_topic_arn` | Null or `^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\.fifo)?$` |
| V05 | `alarms` keys | `^[a-z][a-z0-9_]{0,63}$` |
| V06 | Rendered name | `<application>-<environment>-<name>-<key>` at most 255 characters |
| V08 | `description` | Non-empty, at most 1024 characters |
| V09 | `alarm_rule` | 1 to 10240 characters in key form; no leading or trailing whitespace |
| V10 | `alarm_rule` | Only rule tokens: no quotes, `$`, `-`, `.` or other characters ("write child keys, not names") |
| V11 | `alarm_rule` | Every word is a keyword or a key of this alarm's `child_alarms` |
| V12 | `child_alarms` | Every key is used in the rule |
| V13 | `child_alarms` | Keys match `^[a-z][a-z0-9_]{0,63}$`; at most 100 entries |
| V14 | `child_alarms` values | An alarm name (1 to 255 characters, no `"`, `\` or control characters) or an alarm ARN `^arn:aws[a-z-]*:cloudwatch:<region>:<account>:alarm:<name>` of at most 1600 characters. Values unknown at plan are checked by AWS at apply |
| V15 | `alarm_rule` | Grammar: an atom or `)` is followed by `AND`, `OR`, `)` or the end; `AND`, `OR`, `NOT` and `(` by an atom, `NOT` or `(`. `AT_LEAST` needs an integer or percentage, a valid state and a parenthesised key list |
| V16 | `alarm_rule` | Parentheses balanced; depth never negative |
| V17 | `alarm_rule` | At most 500 elements: child references, `TRUE`, `FALSE` and every `(` and `)` (function parentheses included; an inference, spec OQ8) |
| V18 | Action lists | At most 5 distinct ARNs each |
| V19 | Action lists | Each ARN at most 1024 characters. `alarm_actions`: `sns`, `lambda`, `ssm`, `ssm-incidents`, `aiops`. `ok_actions`, `insufficient_data_actions`: `sns`, `lambda` |
| V20 | `actions_suppressor.alarm` | Name or ARN, as V14 |
| V21 | `actions_suppressor` periods | Whole seconds >= 0 (AWS documents no bounds, spec OQ4) |
| P1 | Rendered rule | At most 10240 characters (`lifecycle.precondition`): at plan when every child value is known, at apply otherwise |

V11 overlaps V15: an unknown word also breaks the grammar, so both messages appear. V11 names the
word. Not checkable at plan: child existence and same account and Region, name uniqueness, cycles
across calls, the 150-composites-per-child limit, `AT_LEAST` bounds against the list length, action
target existence and resource policies.

## Quotas and Limits

| Limit | Value | Source |
| --- | --- | --- |
| `PutCompositeAlarm` request rate | 3 requests per second per Region (adjustable). Large maps can throttle; lower `terraform apply -parallelism` if they do. | CloudWatch service quotas |
| Children per composite | 100 (V13) | Alarm limits |
| Composites per child alarm | 150 | Alarm limits |
| Rule length | 10240 characters, 500 elements | `PutCompositeAlarm` API reference |
| Actions | 5 per list | `PutCompositeAlarm` API reference |
| Tags per alarm | 50, including provider `default_tags`; the module uses 4 | Tagging limits |
| Composite alarm count | No separate count quota documented; the API lists `LimitExceeded` | <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_limits.html> |

No nesting depth limit is documented.

## Operations and Caveats

- **Recreation.** `alarm_name` and `actions_enabled` are ForceNew. Renaming a key or flipping
  `actions_enabled` recreates the composite, which starts in `INSUFFICIENT_DATA`. There are no
  `moved` blocks; record such changes in `CHANGELOG.md` (standard 05).
- **Removing a child (two-stage update).** A child alarm cannot be deleted while a composite rule
  references it. First remove the key from the rule and `child_alarms` and apply; then delete the
  child alarm and apply again. ARN-based `child_alarms` give Terraform the ordering within one
  stack; across stacks, apply the composite stack first.
- **Cycles.** A same-call reference is impossible and cross-call cycles are blocked by Terraform's
  graph. If a cycle exists outside Terraform, set one composite's rule to `FALSE`, apply, then
  delete or fix the other.
- **Name collisions.** Composite names use the same `<application>-<environment>-<name>-<key>`
  pattern as the `alarm` module, and alarm names are unique per account and Region across both
  kinds. Use a different `name` for this call than for the call that owns the children, or keep the
  keys disjoint.
- **Tags on update.** The API ignores `Tags` on an existing alarm; whether a tag-only change reaches
  AWS is checked by the `update_tags` sandbox run (not yet run).
- **Failure modes.** A child name that does not exist makes the composite stay in
  `INSUFFICIENT_DATA`; a missing topic policy, Lambda permission or key grant drops notifications
  without an error. Test a notification with `aws cloudwatch set-alarm-state` on a child in a
  non-production account.
- **Recovery.** Re-apply the configuration. Alarm history is not restored.

## Testing

- **Unit tests** (`tests/unit.tftest.hcl`): mock provider only, plan only, no AWS access. A plain
  `terraform test` in the module directory runs only this file, because Terraform reads test files
  from the top level of `tests/` and does not descend into subdirectories.
- **Sandbox integration test** (`tests/sandbox/integration.tftest.hcl`): creates real child alarms
  with the sibling `alarm` module and real composites, and destroys them at the end of the run. It
  sits in `tests/sandbox/` as standard 07 item 7 requires, so that a plain `terraform test` and CI
  never reach AWS. Run it only in the sandbox account, from
  the module directory, with that account's credentials and Region set:

  ```bash
  terraform init -backend=false -test-directory=tests/sandbox
  terraform test -test-directory=tests/sandbox
  ```

  It checks the composite ARN form (spec OQ14), quoted ARNs inside `AT_LEAST` (OQ7), a tag-only
  update (OQ16), the two-stage child removal (risk 2) and an `ssm-incidents` action (OQ6). It has
  not been run.

## Deviations from the Spec

| Spec item | Module behaviour | Why |
| --- | --- | --- |
| V02, V14, V20 "no ASCII control characters" | DEL (`0x7f`) counts as a control character in names, child values and the suppressor alarm, including the ARN pattern. | DEL is an ASCII control character; the spec's ARN pattern listed only `0x00` to `0x1f`. |
| V13, V19 | Each is two validation blocks (key pattern and count; `alarm_actions` and the other two lists). | Clearer error messages. |
| V18 "counted on `toset(...)`" | Counted with `distinct(...)`. | Same count; does not error on a null entry, which V19 then rejects. |
| `tags` | Keys starting with `aws:` are rejected. | Standard 08 section 8.9; AWS reserves the prefix. Same as the `alarm` module. |

## Open Items

- Spec OQ1 (rules in key form), OQ2 (no mute rules here), OQ3 (the `alarm` module's `alarm_names`
  read from the resource) and OQ5 (shared name pattern) are user decisions. The module follows the
  spec's recommendation for each.
- **Example lock files (spec section 7 risk 12).** The repository `.gitignore` ignores lock files;
  the examples ship without one until that is decided.

## References

- PutCompositeAlarm: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/APIReference/API_PutCompositeAlarm.html>
- Combining alarms: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-combining.html>
- Creating a composite alarm: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Create_Composite_Alarm.html>
- Alarm suppression: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-suppression.html>
- Alarm mute rules: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarm-mute-rules.html>
- Notifying users on alarm changes: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Notify_Users_Alarm_Changes.html>
- Lambda alarm actions: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/alarms-and-actions-Lambda.html>
- SNS key management: <https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html>
- Service quotas: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch_limits.html>
- Provider docs (v6.75.0): `website/docs/r/cloudwatch_composite_alarm.html.markdown`
