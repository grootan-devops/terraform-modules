## 3. Baseline features

Each module provides the following. A module that cannot support one states why in its README.

### 3.1 Alarms

```hcl
variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default = {}
}
```

- Alarms are off by default (`create = false`). A caller turns them on with `create = true`, and
  `disabled` skips single keys. `disabled = []` skips none.
- Each alarm has a stable key (for example `dlq_visible_messages`). Keys are documented in the
  module README. Renaming a key is a breaking change (the alarm is recreated).
- Default thresholds live in `locals`. A caller overrides one by key in `thresholds`.
- Unknown keys in `thresholds` or `disabled` fail validation.
- Alarms use `for_each` over the key set, not `count`.
- Each alarm's `alarm_description` says what to do when it fires.

Starting metrics per service are listed in section 8a and in the module README.

### 3.2 Backup and recovery

- Use native point-in-time recovery or versioning where the service has it: DynamoDB PITR, RDS
  automated backups, S3 versioning, EFS backup policy.
- Otherwise, if AWS Backup supports the resource type, create a plan and vault.
- Resource types AWS Backup does not support are exempt. SQS is one. The module creates no vault for
  them. Its README states the exemption and the retention control used instead, for SQS
  `dlq.message_retention_seconds` (default 7 days, maximum 14).
- `backup.vault = "create" | "existing"` and `backup.vault_arn` select the vault. The default is
  `"create"`.
- The vault uses the module's KMS key (see 3.3).
- Cross-region copy is an input (`backup.copy_to_vault_arn`). It is not on by default.

### 3.3 KMS

```hcl
variable "kms" {
  description = "Encryption. create = true (default) makes a dedicated key with rotation; key_id uses an existing key; create = false uses the service's own encryption where it has one."
  type = object({
    create                  = optional(bool, true)
    key_id                  = optional(string, null)
    administrator_arns      = optional(list(string), [])
    deletion_window_in_days = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.kms.create || var.kms.key_id == null
    error_message = "kms.key_id cannot be set when kms.create = false."
  }
}
```

- `create = true` and `key_id` unset makes a dedicated key with rotation on, a key policy that grants
  only the administrators, the service principals and the module's own roles, and an alias that
  follows the naming standard. `deletion_window_in_days` is 7 to 30, default 30.
- `key_id` set uses an existing key. A precondition checks that the key is enabled, customer managed and
  symmetric. No provider data source returns a key policy, so the module cannot verify that the key
  policy grants the service what it needs. The README lists the actions the service principal and
  the module's role must have, and the caller confirms them. The module does not change the existing
  key's policy.
- Shared keys are an option, not the default. A dedicated key per module limits blast radius.

### 3.4 Identity and access

- IAM roles are generated from integration inputs with no `*` in actions or resources unless the
  AWS API requires it, and the README names each such case.
- `permissions_boundary_arn = optional(string, null)` is accepted on every module that creates a
  role. It is optional, not a guardrail.

### 3.5 High availability

- Use the module's `ha` object (for example `ha.multi_az`) where the service supports it.
- The default is set per module and stated in its README. It does not depend on `environment`.

### 3.6 Tags and naming

Names and tags are defined in [12-naming-and-tagging.md](12-naming-and-tagging.md). That file is the
only place these rules live.


### 3.7 Logging

- Log groups have a retention default from `logging.retention_in_days`, set per module and stated in its
  README. It does not depend on `environment`.
- Log groups use the module's KMS key.
