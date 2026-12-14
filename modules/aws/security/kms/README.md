# AWS KMS Key Module

Creates one customer managed AWS KMS key with an inline key policy built from typed inputs, an alias
`alias/<application>-<environment>-<name>`, and optionally one multi-Region replica key with its own
alias. The caller uses it at the root of its stack and passes the key `arn` to service modules.
Service modules do not call it; each one validates the key it is given inline (module standard 3.3).

### Architecture & Managed Resources

| Resource | Owned | When |
| --- | --- | --- |
| `aws_kms_key.this` | Yes | Always |
| `aws_kms_alias.this` | Yes | Always, `alias/<rendered_name>` |
| `aws_kms_replica_key.this[0]` | Yes | `replica.create = true` (requires `multi_region = true`), through the `aws.replica` provider |
| `aws_kms_alias.replica[0]` | Yes | With the replica, same alias name in the replica Region |
| `data.aws_caller_identity.current`, `data.aws_partition.current` | Read | Always: root principal and the same-account check |
| `data.aws_region.primary[0]`, `data.aws_region.replica[0]` | Read | With the replica: the two Regions must differ |
| IAM roles, service resources | Referenced | ARNs passed in through `administrator_arns`, `key_user_arns`, `decrypt_only_arns`, `grant_user_arns`, `service_principals` |

Out of scope: `aws_kms_grant` (`grant_user_arns` only writes the policy statement), imported key
material, external and custom key stores, `is_enabled`, cross-account principals, a second replica
Region per module call, a `region` input, and changing an existing key's policy.

Rotation is on by default for symmetric `ENCRYPT_DECRYPT` keys (365 days, `rotation.period_in_days`
90 to 2560). It is off for asymmetric, HMAC and key-agreement keys, because AWS does not rotate them.
When rotation is off the module passes `null` for both rotation arguments.

Baseline features (standard section 3):

| Feature | Behaviour |
| --- | --- |
| Alarms | None. `SuccessfulRequest` has no meaningful threshold, `SecondsUntilKeyMaterialExpiration` applies to imported key material only, and the CloudHSM and XKS metrics apply to custom key stores only. None of these are in scope. |
| Backup | Exempt. Recovery comes from the 7 to 30 day deletion window (`deletion_window_in_days`, default 30) and the optional replica. A scheduled deletion can be cancelled within the window. |
| KMS | This module is the key. Flat inputs replace the `kms` object. |
| HA | `multi_region` plus `replica.create`. KMS is Regional; the replica is the failover path. No `ha` object. |
| Logging | None. CloudTrail records KMS API calls. |

### Security & Compliance Guardrails

#### Key policy

Statements are rendered in this fixed order with `jsonencode`. Every statement uses
`Resource = "*"`, which in a key policy means "this key". KMS requires it.

1. `EnableRootAccountPermissions`: the account root (`arn:<partition>:iam::<account>:root`) gets
   `kms:*`. Always present.
2. `KeyAdministrators` (when `administrator_arns` is not empty): the AWS default administrator
   actions, with AWS's wildcards: `kms:Create*`, `kms:Describe*`, `kms:Enable*`, `kms:List*`,
   `kms:Put*`, `kms:Update*`, `kms:Revoke*`, `kms:Disable*`, `kms:Get*`, `kms:Delete*`,
   `kms:TagResource`, `kms:UntagResource`, `kms:ScheduleKeyDeletion`, `kms:CancelKeyDeletion`,
   `kms:RotateKeyOnDemand`. With `multi_region = true`, also `kms:ReplicateKey` and
   `kms:UpdatePrimaryRegion`.
3. `KeyUsers` (when `key_user_arns` is not empty): the action set for the key type (table below).
4. `DecryptOnly` (when `decrypt_only_arns` is not empty): `kms:Decrypt`. Only for `ENCRYPT_DECRYPT` keys.
5. `GrantUsers` (when `grant_user_arns` is not empty): `kms:CreateGrant`, `kms:ListGrants`,
   `kms:RevokeGrant` with `Bool kms:GrantIsForAWSResource = "true"`.
6. `Service-<key>` per `service_principals` entry: `Principal.Service`, the listed actions, and the
   conditions `StringEquals aws:SourceAccount`, `ArnLike aws:SourceArn` and
   `StringEquals kms:EncryptionContext:<key>`. Each entry must set at least one of them.
   `kms:CreateGrant` is moved into `Service-<key>-CreateGrant` with the same conditions plus
   `Bool kms:GrantIsForAWSResource = "true"`. The split compares case-insensitively, and actions
   are exact names (wildcards are rejected), so no wildcard can carry `kms:CreateGrant` past it.

Key-user actions by key type:

| Key type | Actions |
| --- | --- |
| Symmetric encryption (`SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` |
| Asymmetric encryption (`RSA_*`, `SM2` with `ENCRYPT_DECRYPT`) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:DescribeKey`, `kms:GetPublicKey` |
| `SIGN_VERIFY` | `kms:DescribeKey`, `kms:GetPublicKey`, `kms:Sign`, `kms:Verify` |
| `GENERATE_VERIFY_MAC` | `kms:DescribeKey`, `kms:GenerateMac`, `kms:VerifyMac` |
| `KEY_AGREEMENT` | `kms:DescribeKey`, `kms:GetPublicKey`, `kms:DeriveSharedSecret` |

#### Key policy rule (standard 3.3)

This module implements the key policy that standard 3.3 sets for every dedicated key:

- **Account root, always.** `arn:<partition>:iam::<account>:root` gets `kms:*`. The key stays
  manageable when `administrator_arns` is empty, and the root statement satisfies the KMS
  policy-lockout safety check (`bypass_policy_lockout_safety_check` is always `false`). So a caller
  that is not in `administrator_arns` can still create the key.
- **Administrators, listed explicitly.** `administrator_arns` (may be empty) get the AWS default
  key-administrator actions listed above, never `kms:*`. `kms:ReplicateKey` and
  `kms:UpdatePrimaryRegion` are added only for multi-Region keys.
- **Service principals, listed explicitly.** Each `service_principals` entry gets only the exact
  actions it names, scoped by `aws:SourceAccount`, `aws:SourceArn` or an encryption-context
  condition. Wildcards and administrator or root-only actions are rejected (see below).
- **Roles, listed explicitly.** `key_user_arns`, `decrypt_only_arns` and `grant_user_arns` get the
  fixed action sets above.

Consequence of the root statement: any IAM principal in the account whose IAM policy allows KMS
actions on the key can use or administer it. Isolation of the key depends on IAM policies in the
account.

#### Other controls

- Role ARNs in every principal input must be IAM role ARNs. A precondition on `aws_kms_key.this`
  rejects any ARN outside the caller's account or partition. Cross-account principals are not
  supported.
- Service principals must match `^[a-z0-9.-]+\.amazonaws\.com(\.cn)?$`. Service actions must be
  exact names matching `^kms:[A-Za-z0-9]+$`. Wildcards are rejected (`kms:*`, `kms:Create*`,
  `kms:GenerateDataKey*` and so on): a wildcard could grant the root-only or administrator actions,
  or hide `kms:CreateGrant` from the grant split. `kms:CreateGrant` must be spelled exactly so;
  another casing such as `kms:creategrant` is rejected. Administrator and root-only actions are
  also rejected for services, in any casing: `kms:PutKeyPolicy`, `kms:ScheduleKeyDeletion`,
  `kms:DisableKey`, `kms:CancelKeyDeletion`, `kms:ReplicateKey`, `kms:UpdatePrimaryRegion`.
  `kms:CreateGrant` is allowed, and only ever granted through the split statement with
  `kms:GrantIsForAWSResource = "true"`. The same rules apply to `replica.service_principals`, and
  each error names the failing map keys.
- The key policy and `description` are stored in Terraform state and in CloudTrail. Do not put
  secrets in either. The module handles no key material.
- **IAM eventual consistency.** If a role and this key are created in the same apply, KMS can reject
  the policy with an invalid-principal error, because the new role is not yet visible to KMS. Rerun
  the apply. Where possible, create roles in an earlier apply.

#### Provider passing (`aws.replica`)

The module declares `configuration_aliases = [aws.replica]`, so every caller passes both providers.
Without a replica, map the default provider:

```hcl
providers = {
  aws         = aws
  aws.replica = aws
}
```

With a replica, map an aliased provider for the replica Region. The replica Region must differ from
the primary Region (a precondition checks it). A caller that omits `aws.replica` fails at
`terraform init` with "Missing required provider configuration".

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.9.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0`, configuration aliases: `aws.replica` |

Validated against `hashicorp/aws` v6.75.0. The module has no `provider` block and no `region` input.

## Usage Examples

### Minimal Working Example

```hcl
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "data"
}
```

### Complete Production Example

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "orders"
  environment = "prod"
  name        = "data"
  description = "Encrypts order events and order records."

  tags = {
    Team = "payments"
  }

  deletion_window_in_days = 30
  multi_region            = true

  rotation = {
    period_in_days = 365
  }

  administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]

  key_user_arns = {
    api    = "arn:aws:iam::111122223333:role/orders-api"
    worker = "arn:aws:iam::111122223333:role/orders-worker"
  }

  decrypt_only_arns = {
    reporting = "arn:aws:iam::111122223333:role/orders-reporting"
  }

  grant_user_arns = {
    batch = "arn:aws:iam::111122223333:role/orders-batch"
  }

  service_principals = {
    sns = {
      service         = "sns.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:sns:us-east-1:111122223333:orders-events"]
    }
  }

  replica = {
    create                  = true
    deletion_window_in_days = 30
  }
}
```

Route 53 DNSSEC signing key (the key must be in `us-east-1`):

```hcl
module "dnssec_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "edge"
  environment = "prod"
  name        = "dnssec"
  key_usage   = "SIGN_VERIFY"
  key_spec    = "ECC_NIST_P256"

  service_principals = {
    dnssec = {
      service         = "dnssec-route53.amazonaws.com"
      actions         = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:CreateGrant"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:route53:::hostedzone/*"]
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | `**Required**` | Yes |
| `name` | Key name. `alias/<application>-<environment>-<name>` must match `^alias/[a-zA-Z0-9/_-]+$`, be at most 256 characters, and not begin with `alias/aws/`. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. Governance tags win. | `map(string)` | `{}` | No |
| `description` | Key description, at most 8192 characters. No secrets. | `string` | `null` (renders `KMS key <rendered_name>`) | No |
| `key_usage` | `ENCRYPT_DECRYPT`, `SIGN_VERIFY`, `GENERATE_VERIFY_MAC` or `KEY_AGREEMENT`. Replaces the key on change. | `string` | `"ENCRYPT_DECRYPT"` | No |
| `key_spec` | `SYMMETRIC_DEFAULT`, `RSA_2048/3072/4096`, `HMAC_224/256/384/512`, `ECC_NIST_P256/P384/P521`, `ECC_SECG_P256K1`, `ML_DSA_44/65/87`, `SM2` (China Regions), `ECC_NIST_EDWARDS25519`. Replaces the key on change. | `string` | `"SYMMETRIC_DEFAULT"` | No |
| `multi_region` | Multi-Region primary key. Replaces the key on change. | `bool` | `false` | No |
| `rotation` | `enabled` (`null` = on for symmetric encryption keys, off otherwise; `true` only for symmetric encryption keys) and `period_in_days` (90 to 2560). | `object({...})` | `{}` (`enabled = null`, `period_in_days = 365`) | No |
| `deletion_window_in_days` | 7 to 30. | `number` | `30` | No |
| `administrator_arns` | IAM role ARNs in this account. May be empty. | `list(string)` | `[]` | No |
| `key_user_arns` | Label to IAM role ARN; key-user actions for the key type. | `map(string)` | `{}` | No |
| `decrypt_only_arns` | Label to IAM role ARN; `kms:Decrypt` only. `ENCRYPT_DECRYPT` keys only. | `map(string)` | `{}` | No |
| `grant_user_arns` | Label to IAM role ARN; grant actions for AWS resources only. | `map(string)` | `{}` | No |
| `service_principals` | Label to `{ service, actions, source_accounts = [], source_arns = [], encryption_context = {} }`. Actions are exact `kms:` names: no wildcards, no administrator or root-only actions. At least one condition; `encryption_context` only on symmetric encryption keys. | `map(object({...}))` | `{}` | No |
| `replica` | `{ create = false, deletion_window_in_days = 30, description = null, service_principals = null }`. `create = true` needs `multi_region = true`, and `<rendered_name>-replica` (the replica `Name` tag) must be at most 256 characters. `service_principals = null` reuses the primary's. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Key ID of the primary key. | No |
| `arn` | Key ARN. Consumers reference this, not the alias. | No |
| `name` | Alias name `alias/<rendered_name>`. | No |
| `alias_arn` | Alias ARN. | No |
| `replica_arn` | Replica key ARN; `null` unless `replica.create = true`. | No |
| `replica_id` | Replica key ID; `null` unless `replica.create = true`. | No |
| `replica_alias_arn` | Replica alias ARN; `null` unless `replica.create = true`. | No |

`id`, `arn` and `name` are the file 04 baseline. `alias_arn` and the three replica outputs are
module-specific. The module creates no role, alarm or backup plan, so `role_arn`, `alarm_arns`,
`backup_plan_arn` and `kms_key_arn` are not exported.

## Lifecycle and Recreation

- `key_spec`, `key_usage` and `multi_region` replace the key. The old key enters its deletion window.
- The alias `name` is ForceNew. Changing `application`, `environment` or `name` recreates the alias,
  not the key, and leaves a short gap with no alias. Consumers reference `arn`, not the alias.
- A replica's `primary_key_arn` is ForceNew, so replacing the primary also replaces the replica.
- Destroying the key schedules deletion after `deletion_window_in_days` (7 to 30, default 30).
- To remove a replica, set `replica.create = false` and apply first. Remove the `aws.replica`
  mapping or the aliased provider only after that apply. Removing the provider while the replica
  exists leaves Terraform unable to destroy it.
- One replica Region per module call: the provider alias is static.

## Known Caveats

- KMS limits the number of tags per key. The four governance tags, caller `tags` and the provider's
  `default_tags` all count against that limit.
- The module checks the account and partition of role ARNs, not that the roles exist. A role that
  is deleted and recreated with the same name is a new principal to KMS; check the key policy after
  recreating a role.
- Key policies are limited in size by KMS. Very large principal or service maps can exceed it, and
  that fails at apply.

## AWS References

- Default key policy: https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-default.html
- Key policy conditions (`kms:GrantIsForAWSResource`, `kms:EncryptionContext:`): https://docs.aws.amazon.com/kms/latest/developerguide/conditions-kms.html
- Key rotation: https://docs.aws.amazon.com/kms/latest/developerguide/rotate-keys.html
- Multi-Region keys: https://docs.aws.amazon.com/kms/latest/developerguide/multi-region-keys-overview.html
- CreateKey and ReplicateKey API: https://docs.aws.amazon.com/kms/latest/APIReference/API_CreateKey.html, https://docs.aws.amazon.com/kms/latest/APIReference/API_ReplicateKey.html
- CreateAlias API (alias rules): https://docs.aws.amazon.com/kms/latest/APIReference/API_CreateAlias.html
- Quotas: https://docs.aws.amazon.com/kms/latest/developerguide/limits.html
- Route 53 DNSSEC key requirements: https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-configuring-dnssec-cmk-requirements.html
