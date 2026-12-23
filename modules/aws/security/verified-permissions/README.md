# AWS Verified Permissions Module

Creates a policy store in Amazon Verified Permissions. It keeps the rules of **your own app**, such as "customers see
only their own orders", outside the code of the app. The app asks "may Jane view order 1?" and gets allow or deny. The
rules are written in [Cedar](https://docs.cedarpolicy.com).

It does not control who may use AWS: that is IAM. It does not sign anybody in: that is Cognito or another provider.

### Architecture & Managed Resources

```mermaid
flowchart LR
  settings[description, validate_policies, deletion_protection] --> store[Policy store]
  kms[security/kms] -->|kms_key_arn| store
  schemain[schema_json] --> schema[aws_verifiedpermissions_schema.this]
  policiesin[policies] --> policy["aws_verifiedpermissions_policy.this[label]"]
  templatesin[policy_templates] --> template["aws_verifiedpermissions_policy_template.this[label]"]
  templatesin -->|grants| grant["aws_verifiedpermissions_policy.grant[template/label]"]
  identityin[identity_source] --> identity[aws_verifiedpermissions_identity_source.this]
  schema --> store
  policy -->|checked against| schema
  template -->|checked against| schema
  grant -->|policy_template_id| template
  identity --> store
  store -->|id| app[Your app]
  store -->|arn| role[security/iam/role]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudcontrolapi_resource.store[0]` | By default: the store with your key | `kms_key_arn`, `description`, `validate_policies`, `deletion_protection` |
| `terraform_data.kms_key` | Always. Creates a new store when the key changes | `kms_key_arn` |
| `aws_verifiedpermissions_policy_store.this[0]` | With `encryption = "aws_key"`: the store with the AWS key | `description`, `validate_policies`, `deletion_protection` |
| `aws_verifiedpermissions_schema.this[0]` | When set | `schema_json` |
| `aws_verifiedpermissions_policy.this["<label>"]` | One per entry | `policies` |
| `aws_verifiedpermissions_policy_template.this["<label>"]` | One per entry | `policy_templates` |
| `aws_verifiedpermissions_policy.grant["<template>/<label>"]` | One per grant | `policy_templates[*].grants` |
| `aws_verifiedpermissions_identity_source.this[0]` | When set | `identity_source` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Your own KMS key, the default | `kms_key_arn`, see [Key policy](#key-policy) |
| No key to manage | `encryption = "aws_key"` |
| A rule for everybody or for a group | `policies` |
| The same rule for one user and one thing, many times | `policy_templates` with `grants` |
| Users who share things while the app runs | `policy_templates` without grants. The app adds them, with `policy_template_ids` |
| Users who sign in with Cognito | `identity_source` with `cognito` |
| Users who sign in with Okta, Entra ID or another OIDC provider | `identity_source` with `oidc` |

For a few fixed roles, such as admin and user, Cognito groups alone are simpler.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported directly: a store has no policy of its own. The other account takes a role in this one, with `trusted_principals` of `security/iam/role` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region with the same inputs. Grants that the app added are not copied |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_verifiedpermissions_policy_store` and, with your key, `AWS::VerifiedPermissions::PolicyStore` | `description` | `description` |
| | `deletion_protection` | `deletion_protection` |
| | `validation_settings` | `validate_policies` |
| | `tags` | `tags` plus the governance tags |
| | `EncryptionSettings` | `encryption` and `kms_key_arn` |
| `aws_verifiedpermissions_schema` | `definition` | `schema_json` |
| `aws_verifiedpermissions_policy` | `definition.static` | `policies` |
| | `definition.template_linked` | `policy_templates[*].grants` |
| `aws_verifiedpermissions_policy_template` | `statement`, `description` | Same name in `policy_templates` |
| `aws_verifiedpermissions_identity_source` | `principal_entity_type` | `identity_source.user_type` |
| | `cognito_user_pool_configuration` | `identity_source.cognito` |
| | `open_id_connect_configuration` | `identity_source.oidc` |
| All | `region` | Not an input: the provider's Region |

#### Why the store has two resources

`aws_verifiedpermissions_policy_store` has no argument for a KMS key. With your key, the module creates the store with
`aws_cloudcontrolapi_resource`, which can set it. Everything else is the same. Terraform then needs
`cloudformation:DescribeType` and `cloudformation:*Resource*` in addition to its normal permissions.

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| More encryption context for your key | Only when the store is created, with the AWS CLI | Not needed: AWS always adds the ARN of the store |
| Another name for the store (alias) | Console or AWS CLI | |

#### What Terraform does not show

- **With your key: changes made by hand to the store.** Cloud Control does not compare them.
- Grants that the app added while it runs. They are not in the plan, and destroying the store deletes them.
- An old policy that no longer fits a new schema. AWS checks a policy only when the policy changes.

### Security & Compliance Guardrails

- **No answer without a rule:** Cedar says deny unless a `permit` matches, and a `forbid` always wins.
- **Mistakes fail early.** `validate_policies` refuses a policy with a misspelled action or type.
- **Tokens of other apps are refused.** `identity_source` needs `client_ids` or `audiences`.
- `deletion_protection` is on. Without the store, the app gets no answers.

#### Key policy

The key must allow Verified Permissions, or creating the store fails. The [complete example](#complete-production-example)
has the statement, for `key_policy_statements` of `security/kms`.

- **The role of the app needs `kms:Decrypt` on the key too.** Without it, every question fails.
- The role that runs Terraform needs the six actions of the statement.
- Do not disable or delete the key while the store is in use: answers become wrong or stop.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | On by default with your key. `encryption = "aws_key"` uses a key that AWS owns. There is no `off`: AWS always encrypts. |
| Deletion protection | On by default. |
| Backup | AWS Backup does not support it. The code recreates everything except the grants that the app added; save those in the app, or export them with `aws verifiedpermissions list-policies`. |
| High availability | Verified Permissions is Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail can record each question as a data event, when you turn that on. |
| Alarms | None. Verified Permissions publishes no CloudWatch metric. Count errors and denied requests in the app. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each question of the app. Nothing grows. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and Verified Permissions was on none of the AWS maintenance,
sunset or shutdown lists.

AWS charges for each question that the app asks. Your own key adds the normal KMS price.

## Usage Examples

### Minimal Working Example

```hcl
module "authz" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"

  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  schema_json = jsonencode({
    Shop = {
      entityTypes = {
        User  = { memberOfTypes = ["Group"] }
        Group = {}
        Order = {
          shape = {
            type       = "Record"
            attributes = { owner = { type = "Entity", name = "User" } }
          }
        }
      }
      actions = {
        ViewOrder = {
          appliesTo = { principalTypes = ["User"], resourceTypes = ["Order"] }
        }
      }
    }
  })

  policies = {
    own-orders = {
      statement = "permit(principal is Shop::User, action == Shop::Action::\"ViewOrder\", resource is Shop::Order) when { resource.owner == principal };"
    }
  }
}
```

### Complete Production Example

A shop whose users sign in with Cognito, and a role for its API. All IDs are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"

  key_policy_statements = {
    policy-store = {
      principals = { Service = ["verifiedpermissions.amazonaws.com"] }
      actions = [
        "kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncryptFrom", "kms:ReEncryptTo",
      ]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:verifiedpermissions::111122223333:policy-store/*"] },
      ]
    }
  }
}

module "authz" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"
  tags        = { Team = "shop" }

  description         = "Who may do what in the shop."
  validate_policies   = true
  deletion_protection = true
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn

  schema_json = jsonencode({
    Shop = {
      entityTypes = {
        User  = { memberOfTypes = ["Group"] }
        Group = {}
        Order = {
          shape = {
            type       = "Record"
            attributes = { owner = { type = "Entity", name = "User" } }
          }
        }
      }
      actions = {
        ViewOrder = {
          appliesTo = { principalTypes = ["User"], resourceTypes = ["Order"] }
        }
      }
    }
  })

  policies = {
    own-orders = {
      description = "Customers see their own orders."
      statement   = "permit(principal is Shop::User, action == Shop::Action::\"ViewOrder\", resource is Shop::Order) when { resource.owner == principal };"
    }

    support = {
      description = "Support sees every order."
      statement   = "permit(principal in Shop::Group::\"support\", action == Shop::Action::\"ViewOrder\", resource is Shop::Order);"
    }
  }

  policy_templates = {
    shared-order = {
      description = "One user may see one order of somebody else."
      statement   = "permit(principal == ?principal, action == Shop::Action::\"ViewOrder\", resource == ?resource);"

      grants = {
        jane-order-1 = {
          principal = { type = "Shop::User", id = "jane" }
          resource  = { type = "Shop::Order", id = "1" }
        }
      }
    }
  }

  identity_source = {
    user_type = "Shop::User"

    cognito = {
      user_pool_arn = "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_EXAMPLE"
      client_ids    = ["1example23456789"]
      group_type    = "Shop::Group"
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "api"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    ask = {
      statements = {
        Ask = {
          actions   = ["verifiedpermissions:IsAuthorizedWithToken"]
          resources = [module.authz.arn]
        }

        ReadKey = {
          actions   = ["kms:Decrypt"]
          resources = [module.kms.arn]
        }
      }
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `description` | At most 150 characters. | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key, in the same account and Region. Needed with `customer_key`, not allowed with `aws_key`. | `string` | `null` | No |
| `schema_json` | Cedar schema as JSON. Needed for policies unless `validate_policies` is false. | `string` | `null` | No |
| `validate_policies` | AWS refuses a policy that does not fit the schema. | `bool` | `true` | No |
| `deletion_protection` | AWS refuses to delete the store. | `bool` | `true` | No |
| `policies` | Label to `{ statement, description = null }`. | `map(object({...}))` | `{}` | No |
| `policy_templates` | Label to `{ statement, description = null, grants = {} }`. A grant is `{ principal, resource }`, each `{ type, id }`. At most 40. | `map(object({...}))` | `{}` | No |
| `identity_source` | `{ user_type = null }` and either `cognito = { user_pool_arn, client_ids, group_type = null }` or `oidc = { issuer, audiences, token = "access", user_claim = "sub", user_prefix = null, group_claim = null, group_type = null }`. | `object({...})` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the store. The app sends it with every question. | No |
| `arn` | ARN of the store. Used in `inline_policies` of `security/iam/role`. | No |
| `policy_template_ids` | Label to ID. An app that adds grants while it runs needs it. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Destroying the store | Fails while `deletion_protection` is true. Set `false` and apply first. **Deletes all policies and grants.** |
| `encryption`, `kms_key_arn` | **Replaces the store and everything in it, with a new `id`.** AWS cannot change the key of a store. Fails while `deletion_protection` is true |
| `schema_json`, `description`, `tags` | In place |
| A grant, or a label | Replaces that policy. The user has no access for a moment |
| Removing a template | Deletes its grants, also those that the app added |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ValidationException` for a policy | It does not fit the schema | Compare types and actions with `schema_json` |
| `AccessDeniedException` with KMS in the text | The key policy does not allow Verified Permissions, or the caller has no `kms:Decrypt` | See [Key policy](#key-policy) |
| A tag is missing after a change, with your key | Cloud Control changes tags by position, and AWS may keep another order | `aws verifiedpermissions tag-resource` |
| Every answer is deny | The app sends other type names than the policies use, or no policy matches | Use the test bench in the console |
| Groups do not work | `group_type` is missing, or `User` has no `memberOfTypes` in the schema | Add both |

### Sandbox test

`tests/sandbox` creates a real store with the AWS key, then one with a new KMS key, a schema, a policy, a template and a
grant, and changes its description and tags. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs almost nothing and works in any Region with Verified Permissions.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test `identity_source`, which needs a user pool or provider.

## AWS References

- Your own key: https://docs.aws.amazon.com/verifiedpermissions/latest/userguide/security-data-protection-cmk.html
- Policies: https://docs.aws.amazon.com/verifiedpermissions/latest/userguide/policies.html
- Quotas: https://docs.aws.amazon.com/verifiedpermissions/latest/userguide/quotas.html
