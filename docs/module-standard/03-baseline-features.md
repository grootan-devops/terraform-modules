## 3. Baseline features

A feature is mandatory only where the AWS service supports it. If the service does not, leave it out:
no input, no workaround, one line in the module README (for example "Backup: not supported by SQS").
That is not a gap, and a review does not flag it.

| Feature | Rule where the service supports it | Section |
| --- | --- | --- |
| Encryption in transit, private by default | **Mandatory** | [08](08-design-considerations.md) section 8.3 |
| Least-privilege IAM | **Mandatory** when the module writes a role or policy | 3.4 |
| Names and tags | **Mandatory** | 3.6 |
| Log retention and encryption | **Mandatory** when the module creates a log group | 3.7 |
| Encryption at rest | **On by default** with the caller's key; the caller can choose the AWS key or turn it off | 3.3 |
| Native backup or recovery | **On by default**, caller can change it | 3.2 |
| Deletion protection | **On by default** for resources that hold data | 3.8 |
| Alarms | Offered, off by default | 3.1 |
| AWS Backup | Offered where there is no native recovery, off by default | 3.2 |
| High availability | Offered, default stated in the README | 3.5 |

### 3.1 Alarms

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
- If AWS does not document every dimension, use a Metrics Insights query with the dimensions that are known.
- **No metric, but events:** if the service only sends events to EventBridge, such as Security Hub, offer `alerts` instead: a map
  that is empty by default, with `sns_topic_arn`, filters and `enabled` for each entry. The rule is on the `default` bus.
- **EventBridge and an encrypted topic:** the key policy takes only `kms:EncryptionContext:aws:sns:topicArn` as the condition. AWS
  does not support `aws:SourceAccount` and `aws:SourceArn` there, and messages would not arrive.

### 3.2 Backup and recovery

- **Native recovery is on by default**: point-in-time recovery, automated backups, snapshots or
  versioning, with a retention input.
- **No native recovery, but AWS Backup supports the resource**: offer a `backup` input, off by default,
  that calls `storage/backup`. The module creates no vault or plan of its own.
- **Neither**: exempt. The README names the retention control that exists, if any (for SQS, message
  retention).
- Copies to another Region are never on by default.

### 3.3 KMS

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

### 3.4 Identity and access

- Roles and policies are built from the module's inputs. No `*` in actions or resources unless the AWS
  API requires it, and the README names each case.
- A module that creates a role accepts `permissions_boundary_arn` (optional, default `null`).
- Modules create no SCP, RCP or account-wide deny.

### 3.5 High availability

Where the service has a setting for it, expose it in the `ha` object (for example `ha.multi_az`) and
state the default in the README. A service that is Regional by design has no `ha` input.

### 3.6 Tags and naming

See [12-naming-and-tagging.md](12-naming-and-tagging.md).

### 3.7 Logging

A log group the module creates always has a retention period (`logging.retention_in_days`, default in
the README) and is encrypted as `encryption` says (section 3.3). When logging is on by default is in
[08](08-design-considerations.md) section 8.3.

### 3.8 Deletion protection

Where AWS offers it on a resource that holds data (database, table, cluster, user directory), it is on
by default and the caller can turn it off. A final snapshot on destroy is also on by default where the
service supports one. Log groups are not covered.
