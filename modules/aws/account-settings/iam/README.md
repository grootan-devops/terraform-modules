# AWS IAM Account Module

Sets the IAM settings that exist once per AWS account: the sign-in alias, the password policy, the STS token version
and outbound identity federation. **Call it once per account.**

- For the management account of an organization, you can use `management_account_settings` of the `organization` module
  instead. It calls this module for you.
- For any other account, call this module with a provider for that account.

With only `application`, `environment` and `name` set, it applies a strong password policy and changes nothing else.

### Architecture & Managed Resources

```mermaid
flowchart LR
  alias["aws_iam_account_alias.this[0]"]
  password["aws_iam_account_password_policy.this[0]"]
  sts["aws_iam_security_token_service_preferences.this[0]"]
  outbound["aws_iam_outbound_web_identity_federation.this[0]"]

  aliasin[account_alias] --> alias
  passwordin[password_policy] --> password
  stsin[sts_token_version] --> sts
  outboundin[outbound_federation_enabled] --> outbound
  outbound -->|outbound_federation_issuer_url| external[Service outside AWS]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_iam_account_password_policy.this[0]` | By default | `password_policy` |
| `aws_iam_account_alias.this[0]` | When asked | `account_alias` |
| `aws_iam_security_token_service_preferences.this[0]` | When asked | `sts_token_version` |
| `aws_iam_outbound_web_identity_federation.this[0]` | When asked | `outbound_federation_enabled` |

These settings take no tags.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A readable sign-in URL | `account_alias = { enabled = true, name = "my-company-prod" }` |
| Passwords that expire | `password_policy = { max_age_days = 90 }` |
| To leave the password policy to another tool | `password_policy = { enabled = false }` |
| Credentials from the global STS endpoint to work in Regions you turned on yourself | `sts_token_version = "v2Token"` |
| Workloads in AWS to sign in to Azure, Google Cloud or a SaaS API without a stored key | `outbound_federation_enabled = true` |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. For the management account, the `organization` module can do it with `management_account_settings` |
| Use it from another account | Not supported by AWS: the settings belong to one account |
| Create it in another Region | Global: one call covers every Region |
| Copy it to other Regions | Not needed: IAM is global |

#### What this module cannot set

The Terraform provider has no resource for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Password and MFA of the root user | Console |
| Password policy of the root user | Fixed by AWS |

#### Argument coverage

Every argument of the four resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_iam_account_alias` | `account_alias` | `account_alias.name`, or `<application>-<environment>-<name>` |
| `aws_iam_account_password_policy` | `minimum_password_length` | `password_policy.minimum_length` |
| | `require_lowercase_characters`, `require_uppercase_characters` | `password_policy.require_lowercase`, `.require_uppercase` |
| | `require_numbers`, `require_symbols` | Same name in `password_policy` |
| | `password_reuse_prevention` | `password_policy.reuse_prevention` |
| | `max_password_age` | `password_policy.max_age_days` |
| | `hard_expiry` | `password_policy.admin_reset_when_expired` |
| | `allow_users_to_change_password` | `password_policy.users_can_change` |
| `aws_iam_security_token_service_preferences` | `global_endpoint_token_version` | `sts_token_version` |
| `aws_iam_outbound_web_identity_federation` | None | `outbound_federation_enabled` creates it |

### Security & Compliance Guardrails

#### Password policy

The defaults are at least 14 characters, with lower case, upper case, a number and a symbol, and none of the
last 24 passwords. 14 characters is what the CIS AWS Foundations Benchmark asks for (Security Hub control
IAM.15). Passwords do not expire unless you set `max_age_days`.

The policy covers IAM users only. People who sign in through `security/iam/identity-center` are not affected.

#### Outbound federation

This only turns the feature on. A role still needs `sts:GetWebIdentityToken` in its own policy, and the service
outside AWS must trust `outbound_federation_issuer_url`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported by IAM. There is no KMS input. |
| Deletion protection | IAM has no such switch. |
| Backup | Not supported by IAM. Applying again recreates everything, with new IDs. |
| High availability | IAM is global. |
| Logging | The module creates no log group. CloudTrail records IAM calls. |
| Alarms | None. IAM publishes no metric for this. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and IAM was on none of the AWS maintenance, sunset or
shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/iam?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "core"
}
```

### Complete Production Example

Every input. `my-company-prod` is a placeholder.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/iam?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "core"

  account_alias = {
    enabled = true
    name    = "my-company-prod"
  }

  password_policy = {
    enabled                  = true
    minimum_length           = 16
    require_lowercase        = true
    require_uppercase        = true
    require_numbers          = true
    require_symbols          = true
    reuse_prevention         = 24
    max_age_days             = 90
    admin_reset_when_expired = false
    users_can_change         = true
  }

  sts_token_version           = "v2Token"
  outbound_federation_enabled = true

}

output "issuer_url" {
  description = "Issuer URL for the service outside AWS to trust."
  value       = module.account.outbound_federation_issuer_url
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the default alias. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Second part of the default alias. | `string` | `**Required**` | Yes |
| `name` | Last part of the default alias. | `string` | `**Required**` | Yes |
| `account_alias` | `{ enabled = false, name = null }`. `name` replaces the default alias. | `object({...})` | `{}` | No |
| `password_policy` | `{ enabled = true, minimum_length = 14, require_lowercase = true, require_uppercase = true, require_numbers = true, require_symbols = true, reuse_prevention = 24, max_age_days = null, admin_reset_when_expired = false, users_can_change = true }`. | `object({...})` | `{}` | No |
| `sts_token_version` | `v1Token` or `v2Token`. Null leaves the account as it is. | `string` | `null` | No |
| `outbound_federation_enabled` | Let roles request signed tokens for services outside AWS. | `bool` | `false` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `outbound_federation_issuer_url` | Issuer URL for the service outside AWS. Null when the feature is off. | No |

There is no `id` or `arn` output: these settings have no ARN, and their ID is only the account ID.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `account_alias` name | Replaces the alias. The old sign-in URL stops working. |
| First apply of `password_policy` | **Overwrites the policy the account has now.** |
| `password_policy.enabled = false`, or destroy | Deletes the policy. The account falls back to the AWS default. |
| `sts_token_version` back to null, or destroy | Changes nothing in AWS. Set the other version to switch back. |
| `outbound_federation_enabled` off and on again | New signing keys. Services outside AWS may refuse tokens for a few hours. |

A stricter password policy applies when a user next changes the password. Setting `max_age_days` also expires
passwords that are already older.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `EntityAlreadyExists` for the alias | Another AWS customer has it | Choose another `account_alias.name` |
| Settings change back and forth | Two stacks call this module in one account | Keep one call |

### Sandbox test

`tests/sandbox` changes the account you are logged in to. How to run it: [module standard, file
07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It overwrites the account's password policy, and deletes it at the end.** Use an account where nobody
  relies on that policy or on outbound federation.
- It does not test the alias, which may already be in use, or the STS version, which a destroy cannot put back.
- It works in any Region.

## AWS References

- Password policy: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_passwords_account-policy.html
- Outbound federation: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_outbound.html
- STS token versions: https://docs.aws.amazon.com/IAM/latest/APIReference/API_SetSecurityTokenServicePreferences.html
