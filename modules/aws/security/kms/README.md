# AWS KMS Key Module

Creates one customer managed AWS KMS key with its alias, key policy, grants and multi-Region replicas.
Call it at the root of a stack and pass its `arn` to the `kms_key_arn` input of other modules. Service
modules never call it; each one checks the key it is given (module standard 3.3).

With only `application`, `environment` and `name` set, you get an enabled symmetric key, rotated every
365 days, deleted only after a 30-day window, that trusts this AWS account and nothing outside it.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `any` |
| Create it | One for each app, environment and layer that keeps data. Never one key for two environments |
| Price while idle | Each key by the month |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `key_user_arns` | `security/iam/role` `arn` | Roles of this account that may encrypt and decrypt, when the policy must name them. For another account use `key_policy_statements` |
| `decrypt_only_arns` | `security/iam/role` `arn` | Roles that may only read |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | 164 inputs of other modules, such as `account-settings/bedrock` `kms_key_arn`, `account-settings/cloudwatch` `kms_key_arn`, `account-settings/data-catalog` `kms_key_arn`, `account-settings/data-catalog` `password_key.arn`, `account-settings/ec2` `kms_key_arn`, `account-settings/s3` `kms_key_arn`, `account-settings/s3` `s3_tables_catalog.lake_formation.kms_key_arns[*]`, `account-settings/sns` `kms_key_arn`. All are in `catalog.json` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `deletion_window_in_days` | `7` | `14` | `30` | `30` |

Rotation is on everywhere. For `alarms` give the number of requests that is normal for you: it has no default.

## Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph inputs[Inputs]
    names[application, environment, name]
    keyopts[key_usage, key_spec, rotation, enabled, multi_region, ...]
    presets[administrator_arns, key_user_arns, decrypt_only_arns, grant_user_arns]
    services[service_principals]
    awsservices[aws_services]
    custom[key_policy_statements]
    grantsin[grants]
    replicasin[replicas]
  end

  subgraph primary[Primary Region]
    key[aws_kms_key.this]
    alias[aws_kms_alias.this]
    policy[aws_kms_key_policy.this]
    grant["aws_kms_grant.this[name]"]
  end

  subgraph other[Each replica Region]
    rkey["aws_kms_replica_key.this[label]"]
    ralias["aws_kms_alias.replica[label]"]
  end

  subgraph outputs[Outputs]
    id[id]
    arn[arn]
    aliasout[alias]
  end

  names --> key
  names --> alias
  keyopts --> key
  presets --> policy
  services --> policy
  awsservices --> policy
  custom --> policy
  policy -->|key_id| key
  alias -->|target_key_id| key
  grantsin --> grant
  grant -->|key_id| key
  grant -.->|when replica is set| rkey
  replicasin --> rkey
  rkey -->|primary_key_arn| key
  policy -.->|same statements| rkey
  ralias -->|target_key_id| rkey

  key -->|requests| alarmsmod[module.alarms]
  key --> id
  key --> arn
  alias --> aliasout
  arn -->|kms_key_arn| consumer[S3, RDS, SQS and other modules]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_kms_key.this` | Always | The key inputs |
| `aws_kms_alias.this` | Always | `alias`; default `alias/<application>-<environment>-<name>` |
| `aws_kms_key_policy.this` | Always | The six principal inputs and `key_policy_statements` |
| `aws_kms_grant.this["<grant name>"]` | One per `grants` entry | `grants` |
| `aws_kms_replica_key.this["<label>"]` | One per `replicas` entry | `replicas` |
| `aws_kms_alias.replica["<label>"]` | One per `replicas` entry | Same alias name as the primary |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | When asked | `alarms` |

The module also reads the caller's account, partition and Region.

The key policy is its own resource, `aws_kms_key_policy.this`, not an argument of the key. Until it is
applied, the key has the AWS default policy, which trusts only the account root.

Not covered: importing your own key material (`aws_kms_external_key`), creating a custom key store
(pass the ID of an existing one), and `ENCAPSULATE_DECAPSULATE` keys.

### Choosing inputs

Follow these rules when you write a call to this module, by hand or with an AI assistant.

| You need to | Use |
| --- | --- |
| Encrypt data in S3, RDS, SQS and similar | The defaults. Do not set `key_usage` or `key_spec`. |
| Let a role in this account use the key | `key_user_arns` |
| Let a role in this account only read | `decrypt_only_arns` |
| Let a role manage the key | `administrator_arns` |
| Let a role hand the key to AWS services such as EBS | `grant_user_arns` |
| Let AWS services use the key, with little to write | `aws_services`, see [AWS services by name](#aws-services-by-name) |
| Let an AWS service use the key, and have the plan refuse an entry without a limit | `service_principals`, with `source_accounts` and `source_arns` |
| Let another account or the organization use the key | `key_policy_statements` |
| Deny something, or use a condition the other inputs lack | `key_policy_statements` |
| Give access to a role created by a module that takes this key's `arn` | `grants` |
| Limit access to one encryption context | `grants` with `constraints` |
| Use the key in another Region | `multi_region = true` and `replicas` |
| Sign data, or Route 53 DNSSEC | `key_usage = "SIGN_VERIFY"` and a matching `key_spec` |
| Stop all use of the key for now | `enabled = false` |
| A message when the key is used too much | `alarms`, see [Alarms](#alarms) |

1. Set `application`, `environment` and `name`. Add another input only when the table calls for it.
2. Pass `module.<label>.arn` to other modules, never the alias.
3. Use map keys that stay the same. A changed key in `grants` or `replicas` destroys the old object and
   creates a new one.
4. Do not put a role in `key_user_arns` or the other policy inputs if its module takes this key's `arn`:
   Terraform reports a cycle. Use `grants`, because the outputs do not wait for grants.
5. Decide `multi_region`, `key_usage`, `key_spec`, `custom_key_store_id` and `xks_key_id` up front.
   Changing any of them replaces the key, and data encrypted with the old key is lost once it is deleted.
6. For EventBridge messages to an encrypted SNS topic, use only
   `encryption_context = { "aws:sns:topicArn" = "<topic ARN>" }` in `service_principals`. AWS does not support
   `source_accounts` and `source_arns` there, and no message would arrive. The same is true for conditions in `aws_services`.
7. Leave `bypass_policy_lockout_safety_check` at `false`.
8. Replicas need no second provider. Add `providers = { aws = aws.<alias> }` only to create the primary
   key in another Region than your default provider, as a Route 53 DNSSEC key needs outside `us-east-1`.

### AWS services by name

`aws_services` writes the key policy for AWS services. Only `services` is required.

```hcl
aws_services = {
  app = { services = ["sns", "events", "cloudwatch", "logs"] }
}
```

Limited to your account, with fewer actions:

```hcl
aws_services = {
  files = {
    services   = ["s3", "scheduler"]
    actions    = ["kms:Decrypt", "kms:GenerateDataKey*"]
    conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
  }
}
```

Every action, for a service that you trust with the whole key:

```hcl
aws_services = {
  all = { services = ["sns"], actions = ["kms:*"] }
}
```

| Field | What it does |
| --- | --- |
| `services` | A short name gets `.amazonaws.com`: `sns`, `events`, `delivery.logs`. A full principal stays as it is |
| `actions` | Default: `kms:Decrypt`, `kms:DescribeKey`, `kms:Encrypt`, `kms:GenerateDataKey*`, `kms:ReEncrypt*`. `*` is allowed, also alone. For a signing or HMAC key, write the actions yourself |
| `resources` | Default `*`, which means this key only. Leave it: AWS documents no other value for a key policy. An ARN that is not this key gives no access, and the `arn` of this module here is a cycle |
| `conditions` | Default none. All conditions of an entry count for all its services and actions |
| `include_replicas` | `false` keeps the entry off the replica keys |

- **An entry without conditions does not limit the account.** If the service works for somebody in another account, it could use this key for them too.
  Add `aws:SourceAccount` in `conditions` to limit it to your account.
- **Not every service sends `aws:SourceAccount`.** With EventBridge to an encrypted SNS topic, no message would arrive. Leave the condition out, or
  use `StringEquals` on `kms:EncryptionContext:aws:sns:topicArn` with the ARN of the topic
  ([SNS](https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html)). For `logs`, use `ArnLike` on `kms:EncryptionContext:aws:logs:arn`
  ([CloudWatch Logs](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html)). Give each of them its own entry.
- **`kms:*` and `*` include changing the key policy and deleting the key.** Prefer the default actions.
- **Regions:** `logs` becomes `logs.<region>.amazonaws.com`, with the Region of each key, also on replicas and in China. It is the only regional
  name that the module knows. Write others in full, such as `codedeploy.<region>.amazonaws.com`. A service in an opt-in Region that calls a key in another
  Region is also regional, such as `s3.ap-east-1.amazonaws.com`
  ([service principals](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_elements_principal.html)). In China some services end in
  `.amazonaws.com.cn`, such as `ec2`: write them in full.
- **Grants:** `kms:CreateGrant` is not in the default, because a grant lets the service pass its rights on. Put it in its own entry with
  `conditions = [{ test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] }]`, next to an entry with the other actions. AWS does this for
  `dnssec-route53` ([Route 53](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/access-control-managing-permissions.html)). `service_principals`
  adds that condition by itself.
- **EBS and EC2 Auto Scaling use a role, not a service name.** Put the role, such as `AWSServiceRoleForAutoScaling`, in `key_user_arns` and `grant_user_arns`
  ([Auto Scaling](https://docs.aws.amazon.com/autoscaling/ec2/userguide/key-policy-requirements-EBS-encryption.html)).

### One for many, or one each?

Each key costs money every month, and one key can encrypt many things. Too many keys cost money, and one key for everything is a risk.

| Situation | Better |
| --- | --- |
| All resources in one layer of an app: its database and buckets, or its containers and logs | One key |
| Another layer of the same app, with its own state | Its own key, so that no layer needs the state of another one |
| Two environments | One each, always |
| Sensitive data, such as customer or payment data | Its own key, so that only a few roles can read it |
| Data that you share with another account | Its own key: the other account gets rights on everything that this key encrypts |

Whoever may decrypt with a key can read everything it encrypts, if they also have access to the resource. If a key is turned off or deleted, all of it stops.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `key_policy_statements`, or `grants` for a single role or user. With `key_policy_statements`, the other account must also allow its own role or user to use the key. It uses the key ARN, because an alias works only in its own account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. That makes a separate key |
| Copy it to other Regions | `multi_region = true` and `replicas`, without a second provider. The copies stay in the same account |

Choose `multi_region` at the start: changing it later replaces the key.

### Argument coverage

Every argument of the five resources in `hashicorp/aws` v6.75.0, and the input that sets it.

`aws_kms_key`

| Argument | Input |
| --- | --- |
| `description` | `description` |
| `key_usage` | `key_usage` |
| `customer_master_key_spec` | `key_spec` |
| `is_enabled` | `enabled` |
| `multi_region` | `multi_region` |
| `enable_key_rotation`, `rotation_period_in_days` | `rotation.enabled`, `rotation.period_in_days` |
| `deletion_window_in_days` | `deletion_window_in_days` |
| `custom_key_store_id` | `custom_key_store_id` |
| `xks_key_id` | `xks_key_id` |
| `bypass_policy_lockout_safety_check` | `bypass_policy_lockout_safety_check` |
| `tags` | `tags` plus the governance tags |
| `timeouts.create` | `create_timeout` |
| `policy` | Not set here; `aws_kms_key_policy` owns it |
| `region` | Not an input: the key is created in the provider's Region (module standard, file 06) |

`aws_kms_alias`

| Argument | Input |
| --- | --- |
| `name` | `alias.name`, or built from `application`, `environment` and `name` |
| `name_prefix` | `alias.name_prefix` |
| `target_key_id` | Set by the module |
| `region` | Provider Region; `replicas[*].region` for a replica's alias |

`aws_kms_key_policy`

| Argument | Input |
| --- | --- |
| `policy` | Built from the principal inputs and `key_policy_statements` |
| `key_id` | Set by the module |
| `bypass_policy_lockout_safety_check` | `bypass_policy_lockout_safety_check` |
| `region` | Provider Region |

`aws_kms_grant`

| Argument | Input |
| --- | --- |
| `name` | The `grants` map key |
| `key_id` | Set by the module; `grants[*].replica` selects a replica |
| `grantee_principal` | `grants[*].grantee_principal` |
| `operations` | `grants[*].operations` |
| `constraints` | `grants[*].constraints` |
| `retiring_principal` | `grants[*].retiring_principal` |
| `retire_on_delete` | `grants[*].retire_on_delete` |
| `grant_creation_tokens` | `grants[*].grant_creation_tokens` |
| `region` | Set by the module |

`aws_kms_replica_key`

| Argument | Input |
| --- | --- |
| `region` | `replicas[*].region` |
| `primary_key_arn` | Set by the module |
| `description` | `replicas[*].description`, or the primary's |
| `enabled` | `replicas[*].enabled` |
| `deletion_window_in_days` | `replicas[*].deletion_window_in_days` |
| `bypass_policy_lockout_safety_check` | `replicas[*].bypass_policy_lockout_safety_check` |
| `policy` | The primary's statements, with `replicas[*].service_principals` when set, and `logs` in `aws_services` for the Region of the replica |
| `tags` | `tags`, `replicas[*].tags` and the governance tags |

## Security & Compliance Guardrails

### Key policy

Statements appear in this order. `Resource = "*"` in a key policy means this key only.

| Sid | From | Grants |
| --- | --- | --- |
| `EnableRootAccountPermissions` | Always | `kms:*` to this account's root |
| `KeyAdministrators` | `administrator_arns` | The AWS default administrator actions, which use wildcards such as `kms:Create*` and `kms:Put*`, but never `kms:*` |
| `KeyUsers` | `key_user_arns` | The actions for the key type, below |
| `DecryptOnly` | `decrypt_only_arns` | `kms:Decrypt` |
| `GrantUsers` | `grant_user_arns` | Create, list and revoke grants, only for AWS resources |
| `Service-<label>` | `service_principals` | The listed actions, under the source or encryption context conditions |
| `Service-<label>-CreateGrant` | `service_principals` with `kms:CreateGrant` | `kms:CreateGrant`, only for AWS resources, or only for `grant_operations` when given |
| `AwsService-<label>` | `aws_services` | The listed actions, by default those for encrypting and decrypting. Only the conditions that you write |
| `Custom-<label>` | `key_policy_statements` | What you write |

The account root statement keeps the key manageable. It also means that any principal in the account
whose IAM policy allows KMS actions on the key can use it, so control access to the key in IAM too.

| Key type | Actions |
| --- | --- |
| Symmetric encryption (`SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` |
| Asymmetric encryption (`RSA_*`, `SM2` with `ENCRYPT_DECRYPT`) | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:DescribeKey`, `kms:GetPublicKey` |
| `SIGN_VERIFY` | `kms:DescribeKey`, `kms:GetPublicKey`, `kms:Sign`, `kms:Verify` |
| `GENERATE_VERIFY_MAC` | `kms:DescribeKey`, `kms:GenerateMac`, `kms:VerifyMac` |
| `KEY_AGREEMENT` | `kms:DescribeKey`, `kms:GetPublicKey`, `kms:DeriveSharedSecret` |

### Checks at plan

- An `Allow` in `key_policy_statements` needs exact action names. `*` as principal is accepted only
  with a condition that limits it to named accounts or an organization, so the key is never public.
- `aws_services` is checked only for mistakes: an empty list, a wrong form of a service, action, resource or condition, and the same condition twice.
  It does not ask for a condition, and it accepts `*` and administrator actions. The next two rules are for the strict inputs, `service_principals` and
  `key_policy_statements`.
- An `Allow` for an AWS service needs a source account, source ARN, organization or encryption context
  condition, and cannot include administrator actions.
- A service needs a source condition such as `aws:SourceAccount`. Only for a service that sends none, such as the mail archive of SES, write
  `Bool` on `aws:PrincipalIsAWSService` with `true`. **This does not limit the account.**
- The four role inputs accept only roles in this account and partition. Use `key_policy_statements`
  for another account.
- A grant cannot go to an account root or a wildcard, its operations must suit the key type, and
  `constraints` must set exactly one kind of encryption context.
- `key_usage` and `key_spec` must be a pair that KMS allows, below.

These checks do not catch a `Deny` that locks out your own administrators. The KMS lockout check
refuses a policy that would stop the caller from changing it again.

### Allowed key types

`variables.tf` must match this table. `SM2` exists only in China Regions. Source:
[Key spec reference](https://docs.aws.amazon.com/kms/latest/developerguide/symm-asymm-choose-key-spec.html).

| `key_usage` | Allowed `key_spec` |
| --- | --- |
| `ENCRYPT_DECRYPT` | `SYMMETRIC_DEFAULT`, `RSA_2048`, `RSA_3072`, `RSA_4096`, `SM2` |
| `SIGN_VERIFY` | `RSA_2048`, `RSA_3072`, `RSA_4096`, `ECC_NIST_P256`, `ECC_NIST_P384`, `ECC_NIST_P521`, `ECC_SECG_P256K1`, `ECC_NIST_EDWARDS25519`, `ML_DSA_44`, `ML_DSA_65`, `ML_DSA_87`, `SM2` |
| `GENERATE_VERIFY_MAC` | `HMAC_224`, `HMAC_256`, `HMAC_384`, `HMAC_512` |
| `KEY_AGREEMENT` | `ECC_NIST_P256`, `ECC_NIST_P384`, `ECC_NIST_P521`, `SM2` |

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Rotation | On for symmetric encryption keys, every 365 days. Off for other key types and custom key stores, where KMS does not rotate automatically. |
| Deletion protection | KMS has no such switch. The deletion window (30 days by default) is the safeguard. |
| Backup | Not supported by KMS. See [Restore](#restore) below. |
| High availability | KMS is Regional and spans Availability Zones by design. `replicas` covers the loss of a Region. |
| Logging | The module creates no log group. CloudTrail records KMS API calls. |
| Alarms | One, off by default: too many requests. See [Alarms](#alarms). KMS has no metric for the health of a normal key. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `key_policy_statements` and grants add who may use the key. |
| Public access | Only your account by default. Others need their own entry. |
| Secrets | None. |
| Cost | Each key and each copy costs money every month. Nothing grows. |

Never put secrets in `description`, tags or encryption context: they appear in plain text in state and
CloudTrail.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

One default `aws` provider is enough, including for replicas.

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-22 none of
the resources or arguments was deprecated in the provider, and AWS KMS was on none of the AWS maintenance, sunset or
shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `kms`: every input except the two below. It has an alarm with its topic. The topic is encrypted with the same key. The
   organization ID is a placeholder.
2. `external_key`: a key in an external key store, with `custom_key_store_id` and `xks_key_id`, which do not work with
   `multi_region`. The key store must exist and be connected.

### Use the key in another module

```hcl
module "queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn
}
```

### Use a replica in another Region

A replica has the primary's key ID and account, so only the Region in the ARN differs. `arn` waits for
the replicas, so the replica exists before anything uses this value:

```hcl
locals {
  replica_key_arn = replace(module.kms.arn, "us-east-1", "us-west-2")
}
```

### Route 53 DNSSEC signing key

The key must be in `us-east-1`. If your default provider is in another Region, add
`providers = { aws = aws.<us-east-1 alias> }`.

```hcl
module "dnssec_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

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
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits, `/`, `_` and `-`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `description` | Key description. | `string` | `null` (`KMS key <application>-<environment>-<name>`) | No |
| `key_usage` | `ENCRYPT_DECRYPT`, `SIGN_VERIFY`, `GENERATE_VERIFY_MAC` or `KEY_AGREEMENT`. Replaces the key. | `string` | `"ENCRYPT_DECRYPT"` | No |
| `key_spec` | Key type; must suit `key_usage`. Replaces the key. | `string` | `"SYMMETRIC_DEFAULT"` | No |
| `multi_region` | Multi-Region primary key. Needed for `replicas`. Replaces the key. | `bool` | `false` | No |
| `rotation` | `{ enabled, period_in_days }`. `enabled = null` means on where KMS supports it. Period 90 to 2560. | `object({...})` | `{}` (on where supported, 365 days) | No |
| `deletion_window_in_days` | Days before a destroyed key is deleted, 7 to 30. | `number` | `30` | No |
| `enabled` | `false` blocks all use of the primary key. | `bool` | `true` | No |
| `custom_key_store_id` | Existing CloudHSM or external key store. Symmetric, single-Region keys only. Replaces the key. | `string` | `null` | No |
| `xks_key_id` | Key ID in an external key store. Needs `custom_key_store_id`. Replaces the key. | `string` | `null` | No |
| `bypass_policy_lockout_safety_check` | Skip the KMS lockout check. Keep `false`. | `bool` | `false` | No |
| `create_timeout` | How long to wait for the key to be created. | `string` | `"2m"` | No |
| `alias` | `{ name, name_prefix }`, without `alias/`. Set at most one. | `object({...})` | `{}` | No |
| `administrator_arns` | Roles that manage the key. | `list(string)` | `[]` | No |
| `key_user_arns` | Label to role ARN: use the key. | `map(string)` | `{}` | No |
| `decrypt_only_arns` | Label to role ARN: decrypt only. | `map(string)` | `{}` | No |
| `grant_user_arns` | Label to role ARN: manage grants for AWS resources. | `map(string)` | `{}` | No |
| `service_principals` | Label to `{ service, actions, source_accounts, source_arns, encryption_context, grant_operations }`. At least one of the three before the last. `source_arns` may have a `*`. `encryption_context` must match exactly: for a pattern such as `log-group:/aws/ecs/*` use `key_policy_statements` with `ArnLike`. `grant_operations` is for Fargate, see `compute/ecs`. | `map(object({...}))` | `{}` | No |
| `aws_services` | Label to `{ services, actions = [...], resources = ["*"], conditions = [], include_replicas = true }`. Default actions: those for encrypting and decrypting. See [AWS services by name](#aws-services-by-name). | `map(object({...}))` | `{}` | No |
| `key_policy_statements` | Label to `{ effect = "Allow", principals, actions, conditions = [], include_replicas = true }`. `principals` is `{ AWS = [...], Service = [...] }`; a condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |
| `grants` | Grant name to `{ grantee_principal, operations, constraints = null, retiring_principal = null, retire_on_delete = false, grant_creation_tokens = null, replica = null }`. `constraints` is `{ encryption_context_equals }` or `{ encryption_context_subset }`. | `map(object({...}))` | `{}` | No |
| `replicas` | Label to `{ region, description = null, enabled = true, deletion_window_in_days = 30, bypass_policy_lockout_safety_check = false, tags = {}, service_principals = null }`. Null `service_principals` reuses the primary's. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Key ID. | No |
| `arn` | Key ARN. Used by the `kms_key_arn` input of other modules. | No |
| `alias` | Alias name, including `alias/`. For application code that names the key in SDK calls, for example through an environment variable. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

`id` and `arn` are ready only after the key policy and the replicas are applied.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `key_usage`, `key_spec`, `multi_region`, `custom_key_store_id`, `xks_key_id` | **Replaces the key.** The old one is scheduled for deletion, and after the window its data cannot be read. |
| `application`, `environment`, `name`, `alias` | Replaces the alias, not the key |
| Anything in a `grants` entry, or its name | Replaces the grant, so access stops briefly |
| The label or `region` of a `replicas` entry | Replaces the replica key |
| `enabled = false` | Stops all use of the primary key until you set it back |

- By default a destroyed grant is revoked. `retire_on_delete = true` retires it instead, which works
  only if Terraform runs as a principal that may retire it.
- Disabling the primary key does not disable its replicas. Set `enabled` on each one.
- KMS does not create grants on a disabled key. Add grants before you set `enabled = false`.
- Rotation is set on the primary key and applies to its replicas.

### Restore

To undo a deletion inside the window:

1. Cancel it with `aws kms cancel-key-deletion --key-id <id>`. The key comes back disabled.
2. Turn it on with `aws kms enable-key --key-id <id>`.
3. If Terraform already removed the key from state, bring it back with
   `terraform import 'module.kms.aws_kms_key.this' <id>`, then apply.

After the window nobody can recover the key or the data it encrypted, AWS included.

### Alarms

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `requests` | The key gets this many requests in 5 minutes, three times in a row | **None: you must give one** |

```hcl
alarms = {
  create        = true
  sns_topic_arn = module.alerts.arn
  thresholds    = { requests = 100000 }
}
```

- It finds a loop or a missing S3 Bucket Key before the bill does. Look at the metric `SuccessfulRequest` for a week, then
  choose.
- Turn it off with `create = false` or `disabled = ["requests"]`.
- The topic and its KMS key must allow `cloudwatch.amazonaws.com`, as in the [complete
  example](examples/main.tf).
- `ReEncrypt` and requests to replicas are not counted.
- **Nobody is told when a key is scheduled for deletion.** Only CloudTrail knows it, so that alarm belongs with your trail.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Apply fails with an invalid principal | A role created in the same apply is not visible to KMS yet | Apply again |
| `Cycle` error at plan | A role from a module that takes this key's `arn` is in a policy input | Give it access through `grants` |
| `AccessDenied` for a role that was recreated | A recreated role is a new principal to KMS | Apply again |
| `DisabledException` | The key is disabled or was scheduled for deletion | Set `enabled = true`, or restore it |
| `ThrottlingException` | The account's KMS request quota | Use data key caching or S3 Bucket Keys, or request more |

### Cost and quotas

- AWS charges for each key every month, and **each replica is a key of its own**. The first two rotations cost
  extra, and so do requests ([pricing](https://aws.amazon.com/kms/pricing/)).
- Default quotas: 100,000 keys per Region, 50 aliases and 50,000 grants per key. All can be raised
  ([quotas](https://docs.aws.amazon.com/kms/latest/developerguide/resource-limits.html)).

### Sandbox test

`tests/sandbox` creates real, paid keys in the account you are logged in to. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Use any Region except `us-west-2`: the test puts its replica there.
- It tries `*` as an action and an ARN as a resource in `aws_services`. The AWS docs do not say if a key policy accepts these two.
- Its keys stay in "Pending deletion" for 7 days. The multi-Region primary takes longer, because its 7
  days start once the replica is gone.

## Known Caveats

- A key policy can be at most 32 KB. Use grants for many principals.
- `SM2` keys exist only in China Regions. The module does not check the Region for you.

## AWS References

- Key policies: <https://docs.aws.amazon.com/kms/latest/developerguide/key-policies.html>
- Default key policy: <https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-default.html>
- KMS condition keys: <https://docs.aws.amazon.com/kms/latest/developerguide/conditions-kms.html>
- Grants: <https://docs.aws.amazon.com/kms/latest/developerguide/grants.html>
- Multi-Region keys: <https://docs.aws.amazon.com/kms/latest/developerguide/multi-region-keys-overview.html>
- Key rotation: <https://docs.aws.amazon.com/kms/latest/developerguide/rotate-keys.html>
- Quotas: <https://docs.aws.amazon.com/kms/latest/developerguide/limits.html>
