# 3. Baseline features

A feature is mandatory only where the AWS service supports it. If the service does not, leave it out:
no input, no workaround, one line in the module README (for example "Backup: not supported by SQS").
That is not a gap, and a review does not flag it.

| Feature | Rule where the service supports it | Section |
| --- | --- | --- |
| Encryption in transit, private by default | **Mandatory** | [08](08-design-considerations.md) section 8.3 |
| Least-privilege IAM | **Created by default** with only the permissions needed, and the caller can add more | 3.4 |
| Names and tags | **Mandatory** | 3.6 |
| Log retention and encryption | **Mandatory** when the module creates a log group | 3.7 |
| Encryption at rest | **On by default** with the caller's key; the caller can choose the AWS key or turn it off | 3.3 |
| Native backup or recovery | **On by default**, caller can change it | 3.2 |
| Deletion protection | **On by default**, caller can turn it off. Not for log groups | 3.8 |
| Alarms | Offered, off by default | 3.1 |
| AWS Backup | Offered where there is no native recovery, off by default | 3.2 |
| High availability | Offered, off until the caller asks, default stated in the README | 3.5 |

## 3.0 The eleven points of every module

Check every new or reworked module against all eleven points, in the code and not only in the README. The result is the table
"Baseline features" in the README of the module, with one line for each point.

| Point | What must be there, if the service supports it | Rule |
| --- | --- | --- |
| Deletion protection | On by default, with an input to turn it off. Not for log groups | 3.8 |
| Backup and recovery | Native recovery on by default, or a `backup` input with the ID of an existing plan, off by default | 3.2 |
| KMS encryption | The caller's key by default, the AWS key as a choice | 3.3 |
| Encryption in transit | Always on, newest TLS policy | [08](08-design-considerations.md) section 8.3 |
| Logs | Retention and the module's key, also for log groups that AWS would create | 3.7 |
| Alarms and alerts | Off by default, one switch for all and one for each, with thresholds; `alerts` for events without a metric | 3.1 |
| IAM | Only the permissions needed, and the caller can add policies and a boundary | 3.4 |
| Public access | Off, unless the caller asks for it with its own input | [08](08-design-considerations.md) section 8.3 |
| High availability | The module can run in more than one zone, when the caller asks; a copy in another Region is a choice | 3.5 |
| Secrets | Only the ARN of a secret of the caller. Never in the Terraform state, never created | [08](08-design-considerations.md) section 8.3 |
| Cost | Retention or a lifecycle rule for data that grows | [08](08-design-considerations.md) section 8.10 |

- Close a point with the modules of this repository (`kms`, `log-group`, `export`, `alarm`, `iam/role`, `sns`), never with a second way.
- A gap is named in the README of the module, under "What this module cannot set". Remove it there when it is built.
- "Not supported" needs a check in the AWS docs or the provider schema, not a guess.

**Only references.** A module never creates a KMS key, a secret or a backup plan, and never lets AWS create a secret in the
account. It takes the ARN or ID as an input: `kms_key_arn` with `encryption`, the ARN of a secret with an optional version, and
`backup`. Only `security/kms`, `security/secrets-manager` and `storage/backup` create these.

## 3.1 Alarms

Offered where the service publishes a metric worth acting on. Off by default.

```hcl
variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single alarm keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false
}
```

- Each alarm has a stable key, used in `for_each` and listed in the README. Renaming a key recreates
  the alarm.
- Default thresholds live in `locals`. An unknown key in `thresholds` or `disabled` fails validation.
- `alarm_description` says what to do when the alarm fires.
- **Every alarm has a threshold.** Where a good default exists, the module has it. Where only the caller knows what is normal,
  such as the number of requests, the alarm exists only with an entry in `thresholds`, and the README says so.
- The caller can turn off all alarms (`create = false`) or single ones (`disabled`), and `disabled` wins over `thresholds`.
- With several entries of a resource in one call, the key is `<label>_<alarm>`.
- **No guessed names.** A wrong metric, dimension or event field gives an alarm that stays silent for ever, and nobody notices. Look for proof in this order: the AWS page, the API reference, code of AWS (samples, CDK),
  recorded tests of public projects. Link the proof in the README.
- **No proof?** Then the alarm must not depend on the unclear name, or the README says it in one sentence. An alarm that rings too early is better than one that never rings.
- If AWS does not document every dimension, use a Metrics Insights query with the dimensions that are known. Only then: AWS allows 200 alarms with such a query
  in a Region, for all modules together, and does not raise it.
- **No metric, but events:** if the service only sends events to EventBridge, such as Security Hub, offer `alerts` instead: a map
  that is empty by default, with `sns_topic_arn`, filters and `enabled` for each entry. The rule is on the `default` bus.
- **Metrics and events:** if the service has both, offer both. An event such as a failed build has no metric that shows it.
- **Only the module's own resources.** An alarm, alert, log delivery or policy names what the module creates, never the whole account,
  unless the setting itself is for the account.
- **One event in an alert:** EventBridge knows `$or` only with two or more entries. With one entry the alert never comes, so write the
  pattern without `$or` then. Test an alert with one event. Example: `security/guardduty/alerts.tf`.
- **EventBridge and an encrypted topic:** the key policy takes only `kms:EncryptionContext:aws:sns:topicArn` as the condition. AWS
  does not support `aws:SourceAccount` and `aws:SourceArn` there, and messages would not arrive.

## 3.2 Backup and recovery

- **Native recovery is on by default**: point-in-time recovery, automated backups, snapshots or
  versioning, with a retention input.
- **Point-in-time recovery is on in every environment, also in dev**, for each service that has it. Dev may keep fewer days, but it is never off by default, and a blueprint never ties it to an environment.
- **The provider cannot turn it on?** Then the README says so at the top, with the command, and the guide of each blueprint has the command as a step.
- The README says how to restore: an input, or the exact commands.
- **No native recovery, but AWS Backup supports the resource**: offer a `backup` input, off by default. It takes the ID of an
  existing plan and the ARN of its role: `backup = { plan_id, role_arn }`. The module only adds its own resource to that plan.
  It never creates a vault, a plan or a role, and never calls `storage/backup`. The caller does that once.
- **Neither**: exempt. The README names the retention control that exists, if any (for SQS, message
  retention).
- Copies to another Region are never on by default.

## 3.3 KMS

Encryption at rest is on by default with the caller's own key. The caller can choose the AWS key instead,
or turn encryption off where the service allows it. Either one is a visible choice in the caller's code.

| `encryption` | Result | `kms_key_arn` |
| --- | --- | --- |
| `"customer_key"` (default) | Encrypted with the caller's key | Required |
| `"aws_key"` | Encrypted with the key AWS owns or manages for the service | Must be null |
| `"off"` | Not encrypted | Must be null |

- Leaving out `kms_key_arn` with the default fails at plan. The module never switches to the AWS key by
  itself.
- Offer only the values the service supports. Many services, such as S3 and DynamoDB, always encrypt, so
  they have no `"off"`. Say in the README which values exist.
- Accept a key ARN, and a key ID too when the resource takes one. Never an alias.
- A module whose resources do not support a customer managed key has neither input.
- A service module never creates a key, key policy, alias or grant. The caller creates the key with
  `security/kms` and passes its `arn`.
- The README lists the key policy statements the service needs: principal, actions and conditions. It also
  names each input that replaces the resource when `encryption` or the key changes.

```hcl
variable "encryption" {
  description = "Encryption at rest: customer_key uses kms_key_arn, aws_key uses the AWS key for the service, off stores data unencrypted."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key", "off"], var.encryption)
    error_message = "encryption is \"${var.encryption}\". Allowed: customer_key, aws_key, off."
  }
}

variable "kms_key_arn" {
  description = "ARN or ID of the customer managed KMS key. Required while encryption is customer_key. Create it with security/kms and pass its arn."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^(arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/)?(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\". Allowed: a KMS key ARN or key ID, not an alias."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\" and encryption is \"${var.encryption}\". Set kms_key_arn with customer_key, and leave it out with aws_key and off."
  }
}
```

**Inline key check.** The module checks the caller's key in its `data.tf`. Set the allowed `key_spec` and
`key_usage` to what the service accepts; most accept only the values below. The check cannot see the
key policy.

```hcl
data "aws_caller_identity" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn ${var.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
  }
}
```

How `security/kms` itself builds key policies, grants and rotation is in
[its README](../../modules/aws/security/kms/README.md).

## 3.4 Identity and access

- The permissions that the module needs are one inline policy on the role. Policies of the caller are attached with `managed_policy_arns`.
- Roles and policies are built from the module's inputs. No `*` in actions or resources unless the AWS
  API requires it, and the README names each case.
- **The caller can extend every role that a module creates**, also when the role is small:
  - `permissions_boundary_arn`, optional, default `null`
  - `managed_policy_arns`, a list of more policies to attach, default `[]`

  Pass both to `security/iam/role`. If the module creates several kinds of roles, put the role into the name, such as
  `canary_policy_arns`, or put both fields into the map entry that creates the role.
- Where the service takes a role ARN, the caller can also bring an own role, and the module then creates none.
- What the module writes is narrow. What the caller writes may be wide, when the input is made for that: `aws_services` of `security/kms` takes `*` and asks for no condition. Then the README says what that opens and how to limit it.
- Modules create no SCP, RCP or account-wide deny.

## 3.5 High availability

Where the service has a setting for it, expose it in the `ha` object (for example `ha.multi_az`) and
state the default in the README. A service that is Regional by design has no `ha` input.

A module must **support** more than one zone, and its default is off: one copy, no standby. See file 08 section 8.4.

## 3.6 Tags and naming

See [12-naming-and-tagging.md](12-naming-and-tagging.md).

## 3.7 Logging

A log group the module creates always has a retention period (`logging.retention_in_days`, 3 days by default) and is
encrypted as `encryption` says (section 3.3). Logging is off by default; the exception is in
[08](08-design-considerations.md) section 8.3.

**One switch for all, and one for each.** The same shape in every module:

| | All off (default) | All on | A single one off |
| --- | --- | --- | --- |
| `alarms` | `{}` | `create = true` | `disabled = ["<alarm key>"]` |
| `alerts` | `{}` | One entry for each message | `enabled = false` in the entry, or leave the event out of `events` |
| `<log>_logs` | `{}` | `create = true` | `types`, when the module has more than one log |

Off means that nothing is created, so it costs nothing.

Logs use the `encryption` and `kms_key_arn` of the module, never a second key input. Turning them off never changes the main resource.

**Log groups that AWS creates**, such as `/aws/lambda/<name>`, have no key and mostly no end date. If the name is known at plan,
the module creates the log group first, with `observability/cloudwatch/log-group`. If it is not known, the README says how to set the
retention and the key by hand.

## 3.8 Deletion protection

Where AWS offers it, it is **on by default** and the caller can turn it off with one input. A final snapshot on destroy is also on
by default where the service supports one.

- Log groups are the exception: off, because they keep only 3 days.
- Where AWS does not offer it, there is no input and no workaround. The README says so in the baseline table.
- **Ask at the end.** When a module is finished, list its deletion protection to the owner of the repository, and ask if the defaults are right.
