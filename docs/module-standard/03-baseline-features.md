## 3. Baseline features

Each module provides the following. A module that cannot support one states why in its README.

### 3.1 Alarms

```hcl
variable "alarms" {
  description = "CloudWatch alarms. Set create = false to skip them all, or list alarm keys in disabled to skip single ones."
  type = object({
    create        = optional(bool, true)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default = {}
}
```

- Each alarm has a stable key (for example `dlq_visible_messages`). Keys are documented in the
  module README and never renamed without a `moved` block.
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
  them, and its README states the exemption and the retention control used instead.
- `backup.vault = "create" | "existing"` and `backup.vault_arn` select the vault. The default is
  `"create"`.
- The vault uses the module's KMS key (see 3.3).
- Cross-region copy is an input (`backup.copy_to_vault_arn`). It is not on by default.

### 3.3 KMS

```hcl
variable "kms" {
  description = "Encryption key. mode = \"create\" makes a dedicated key with rotation; mode = \"existing\" uses key_arn."
  type = object({
    mode    = optional(string, "create")
    key_arn = optional(string, null)
  })
  default = {}
  validation {
    condition     = contains(["create", "existing"], var.kms.mode)
    error_message = "kms.mode must be \"create\" or \"existing\"."
  }
}
```

- `create` makes a dedicated key with rotation on, a key policy that grants only the service
  principal and the module's own role, and an alias that follows the naming standard.
- `existing` requires `key_arn`. A precondition checks that the key is enabled, customer managed and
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
- In prod, the default is on and a precondition rejects `false`. In dev, the default is off.

### 3.6 Tags and naming

**Mandatory tags.** Every module applies these four to every resource that accepts `tags`:

| Tag | Value | Notes |
| --- | --- | --- |
| `Application` | `var.application` | Required input |
| `Environment` | `var.environment` | Validated: `dev`, `staging` or `prod` |
| `Name` | Rendered name, or the sub-resource name | A sub-resource overrides only `Name` |
| `ManagedBy` | `"Terraform"` | Literal, never overridable |

Organization tags such as cost centre or owner are not module inputs. They come from the stack's
provider `default_tags`, and an SCP or tag policy enforces them. That is the one place they are set.

**Additional tags.** Every module takes `tags = optional(map(string), {})` for caller metadata.
Consumer tags are merged first and governance tags last, so a caller cannot overwrite a mandatory tag:

```hcl
locals {
  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }
  tags = merge(var.tags, local.governance_tags)
}
```

- Apply `local.tags` to every resource whose provider schema has a `tags` argument. Do not force
  tags onto a resource that has none.
- Support for additional tags is required on every supported resource, including alarms, KMS keys,
  queues, policies and roles where the provider accepts `tags`.
- The provider's `default_tags` merge with module tags. If a key collides, the module tag wins.

**Names.** Each module renders its names from `application`, `environment` and `name`, using the
pattern `{application}-{environment}-{name}`. Sub-resources append a suffix such as `-dlq`. A module
truncates or validates a name that exceeds the service's length limit, and it fails at plan time
rather than at apply.

### 3.7 Logging

- Log groups have a retention default from `logging.retention_in_days`. Dev defaults to 30 days,
  prod to 365.
- Log groups use the module's KMS key.
