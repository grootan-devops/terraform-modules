## 3. Baseline features

A feature is mandatory only where the AWS service supports it. If the service does not, leave it out:
no input, no workaround, one line in the module README (for example "Backup: not supported by SQS").
That is not a gap, and a review does not flag it.

| Feature | Rule where the service supports it | Section |
| --- | --- | --- |
| Encryption at rest | **Mandatory.** Customer managed key, no off switch | 3.3 |
| Encryption in transit, private by default | **Mandatory** | [08](08-design-considerations.md) section 8.3 |
| Least-privilege IAM | **Mandatory** when the module writes a role or policy | 3.4 |
| Names and tags | **Mandatory** | 3.6 |
| Log retention and encryption | **Mandatory** when the module creates a log group | 3.7 |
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
  default = {}
}
```

- Each alarm has a stable key, used in `for_each` and listed in the README. Renaming a key recreates
  the alarm.
- Default thresholds live in `locals`. An unknown key in `thresholds` or `disabled` fails validation.
- `alarm_description` says what to do when the alarm fires.

### 3.2 Backup and recovery

- **Native recovery is on by default**: point-in-time recovery, automated backups, snapshots or
  versioning, with a retention input.
- **No native recovery, but AWS Backup supports the resource**: offer a `backup` input, off by default,
  that calls `storage/backup`. The module creates no vault or plan of its own.
- **Neither**: exempt. The README names the retention control that exists, if any (for SQS, message
  retention).
- Copies to another Region are never on by default.

### 3.3 KMS

Every resource that supports a customer managed key is encrypted with the caller's key.

- The input is `kms_key_arn`: required, no default. A module whose resources do not support a customer
  managed key does not have it.
- There is no fallback to AWS owned or AWS managed encryption, and no switch to turn encryption off.
- A service module never creates a key, key policy, alias or grant. The caller creates the key with
  `security/kms` and passes its `arn`.
- The README lists the key policy statements the service needs: principal, actions and conditions.

```hcl
variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts every resource this module creates. Create it with security/kms and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}
```

**Inline key check.** The module checks the key in its `data.tf`. Set the allowed `key_spec` and
`key_usage` to what the service accepts; most accept only the values below. The check cannot see the
key policy.

```hcl
data "aws_caller_identity" "current" {}

data "aws_kms_key" "this" {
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
the README) and is encrypted with `kms_key_arn`. When logging is on by default is in
[08](08-design-considerations.md) section 8.3.

### 3.8 Deletion protection

Where AWS offers it on a resource that holds data (database, table, cluster, user directory), it is on
by default and the caller can turn it off. A final snapshot on destroy is also on by default where the
service supports one. Log groups are not covered.
