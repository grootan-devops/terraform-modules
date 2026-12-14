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
- The vault is encrypted with `kms_key_arn` (see 3.3).
- Cross-region copy is an input (`backup.copy_to_vault_arn`). It is not on by default.

### 3.3 KMS

Encryption at rest is mandatory for every resource the module creates that supports it. The caller
supplies the key; a service module never creates one.

```hcl
variable "kms_key_arn" {
  description = "ARN (or key ID, where the service accepts only that form) of the customer managed KMS key that encrypts every resource this module creates. Required. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}
```

- `kms_key_arn` is a flat, required input with no default. There is no `kms` object (no
  `create` or `key_id` field), and no fallback to service-owned, AWS owned or AWS managed
  encryption (for example no `sqs_managed_sse_enabled`, no `alias/aws/<service>`). Every resource
  that supports encryption at rest is encrypted with this key. Where the service accepts an alias,
  the module still requires the key ARN or key ID. Use the ID or ARN form the service supports, and
  state it in the variable description.
- A service module never creates a key, a key policy, an alias or a grant, and never calls
  `security/kms`. A dedicated key per module is not a module concern: the caller decides whether
  one key serves one module or several.
- The module checks the supplied key inline, in its `data.tf` (where all data sources live,
  section 8.8). It calls no child module for this. This is the single place the pattern is written;
  other documents point here:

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

  The five checks are: (1) `key_state == "Enabled"` and `enabled`; (2) `key_manager == "CUSTOMER"`;
  (3) `key_spec` in the module's allowed list, which the module states (a symmetric-only service
  lists only `SYMMETRIC_DEFAULT`); (4) `key_usage == "ENCRYPT_DECRYPT"`, or the usage the service
  needs; (5) `aws_account_id` equals `data.aws_caller_identity.current.account_id`. The
  `kms_key_arn` validation above accepts only the key ARN or key ID form, never an alias. No
  provider data source returns a key policy, so the module cannot verify that the policy grants
  the service what it needs.
- The caller creates the key with `security/kms` at the root of its stack and passes its `arn` to
  each service module. The key policy statements a service needs (`service_principals`,
  `key_user_arns`, `decrypt_only_arns`) are the caller's responsibility when it creates the key.
  Each service module README lists the exact key actions and principal conditions the caller must
  put in the key policy (service principal, actions, `aws:SourceAccount`, `aws:SourceArn` or
  encryption-context conditions, and the module's own roles that need key-user or decrypt-only
  actions), so the caller can build the statements. The module does not change the key's policy.
- The `security/kms` module itself (not a service module) builds key policies with these rules:
  - The account root (`arn:<partition>:iam::<account>:root`) gets `kms:*`, always. This keeps the key
    manageable when `administrator_arns` is empty and satisfies the KMS policy-lockout check. Any
    principal whose IAM policy allows KMS actions on the key can then use it, so isolation of the
    key depends on IAM. The module README states this.
  - Administrators (`administrator_arns`, may be empty) get the AWS default key-administrator
    actions with AWS's wildcards (`kms:Create*`, `kms:Describe*`, `kms:Enable*`, `kms:List*`,
    `kms:Put*`, `kms:Update*`, `kms:Revoke*`, `kms:Disable*`, `kms:Get*`, `kms:Delete*`,
    `kms:TagResource`, `kms:UntagResource`, `kms:ScheduleKeyDeletion`, `kms:CancelKeyDeletion`,
    `kms:RotateKeyOnDemand`; plus `kms:ReplicateKey` and `kms:UpdatePrimaryRegion` for multi-Region
    keys), never `kms:*`.
  - Service principals get only the exact actions the service needs, each scoped by
    `aws:SourceAccount`, `aws:SourceArn` or an encryption-context condition. Key users and
    decrypt-only principals get the key-user or decrypt-only actions.
  - Rotation is on, the alias follows the naming standard, and `deletion_window_in_days` is 7 to
    30, default 30.
  - `key_usage` and `key_spec` must form an allowed pair, checked at plan time (section 8.9). This
    table is the single place the pairs are written; `security/kms` `variables.tf` must match it,
    and the implementation and validation agents check that it does. Source:
    the [Key spec reference](https://docs.aws.amazon.com/kms/latest/developerguide/symm-asymm-choose-key-spec.html)
    and the `KeySpec` and `KeyUsage` parameters of
    [CreateKey](https://docs.aws.amazon.com/kms/latest/APIReference/API_CreateKey.html) (the key
    usage list per key type).

    | `key_usage` | Allowed `key_spec` |
    | --- | --- |
    | `ENCRYPT_DECRYPT` | `SYMMETRIC_DEFAULT`, `RSA_2048`, `RSA_3072`, `RSA_4096`, `SM2` (China Regions only) |
    | `SIGN_VERIFY` | `RSA_2048`, `RSA_3072`, `RSA_4096`, `ECC_NIST_P256`, `ECC_NIST_P384`, `ECC_NIST_P521`, `ECC_SECG_P256K1`, `ECC_NIST_EDWARDS25519`, `ML_DSA_44`, `ML_DSA_65`, `ML_DSA_87`, `SM2` (China Regions only) |
    | `GENERATE_VERIFY_MAC` | `HMAC_224`, `HMAC_256`, `HMAC_384`, `HMAC_512` |
    | `KEY_AGREEMENT` | `ECC_NIST_P256`, `ECC_NIST_P384`, `ECC_NIST_P521`, `SM2` (China Regions only) |

    AWS also has `ENCAPSULATE_DECAPSULATE` with `ML_KEM_512`, `ML_KEM_768` and `ML_KEM_1024`
    (not in China Regions). `security/kms` does not accept that usage.
- The `kms_key_arn` output is defined in section 4.

### 3.4 Identity and access

- IAM roles are generated from integration inputs with no `*` in actions or resources unless the
  AWS API requires it, and the README names each such case.
- `permissions_boundary_arn = optional(string, null)` is accepted on every module that creates a
  role. It is optional, not a guardrail.
- No guardrails inside modules: no SCP, RCP or IAM deny-bans.

### 3.5 High availability

- Use the module's `ha` object (for example `ha.multi_az`) where the service supports it.
- The default is set per module and stated in its README (environment rule: section 2).

### 3.6 Tags and naming

Names and tags are defined in [12-naming-and-tagging.md](12-naming-and-tagging.md). That file is the
only place these rules live.


### 3.7 Logging

- Log groups have a retention default from `logging.retention_in_days`, set per module and stated in its
  README (environment rule: section 2).
- Log groups are encrypted with `kms_key_arn` (see 3.3).
