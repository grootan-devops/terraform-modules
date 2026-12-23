# AWS IAM Identity Center Module

Controls who in your company gets into which AWS account, and what they may do there. It manages users, groups,
permission sets, account access, your own applications, and the settings of the Identity Center instance. **Call it
once per organization.**

With only `application`, `environment` and `name` set, it creates nothing.

You use **names** everywhere. If a group, user or permission set is not created here, the module looks it up by name.
So it works with groups that come from Okta or Entra ID, and with permission sets that exist already.

### Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph who[Who]
    group["aws_identitystore_group.this[name]"]
    user["aws_identitystore_user.this[name]"]
    lookup[Groups and users that exist already]
  end
  subgraph what[What]
    set["aws_ssoadmin_permission_set.this[name]"]
    policies[Managed, own and inline policies, boundary]
  end

  user -->|membership| group
  policies --> set
  group --> access["aws_ssoadmin_account_assignment.this[...]"]
  user --> access
  lookup --> access
  set --> access
  access --> accounts[AWS accounts]
  group --> app["aws_ssoadmin_application.this[label]"]
  issuer["aws_ssoadmin_trusted_token_issuer.this[label]"] -.-> app
  ad[Active Directory sync] -->|errors| export["module.log_export[0]"] --> logs["module.log_group[0]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_identitystore_group.this["<name>"]` | One per entry | `groups` |
| `aws_identitystore_user.this["<user name>"]` | One per entry | `users` |
| `aws_identitystore_group_membership.this["<group>/<user>"]` | One per group of a user | `users[*].groups` |
| `aws_ssoadmin_permission_set.this["<name>"]` | One per entry | `permission_sets` |
| `aws_ssoadmin_managed_policy_attachment.this["<set>/<arn>"]` | One per AWS policy | `permission_sets[*].managed_policy_arns` |
| `aws_ssoadmin_customer_managed_policy_attachment.this["<set>/<name>"]` | One per own policy | `permission_sets[*].customer_managed_policies` |
| `aws_ssoadmin_permission_set_inline_policy.this["<set>"]` | With `statements` or `json` | `permission_sets` |
| `aws_ssoadmin_permissions_boundary_attachment.this["<set>"]` | With a boundary | `permission_sets[*].permissions_boundary` |
| `aws_ssoadmin_account_assignment.this["<account>/<set>/<group or user>/<name>"]` | One per combination | `account_access` |
| `aws_ssoadmin_application.this["<label>"]` | One per entry | `applications` |
| `aws_ssoadmin_application_assignment_configuration.this["<label>"]` | One per application | `applications[*].assignment_required` |
| `aws_ssoadmin_application_assignment.this["<label>/<group or user>/<name>"]` | One per group and user | `applications[*].groups`, `.users` |
| `aws_ssoadmin_application_access_scope.this["<label>/<scope>"]` | One per scope | `applications[*].access_scopes` |
| `aws_ssoadmin_trusted_token_issuer.this["<label>"]` | One per entry | `trusted_token_issuers` |
| `aws_ssoadmin_instance_access_control_attributes.this[0]` | When asked | `access_control_attributes` |
| `aws_ssoadmin_region.this["<Region>"]` | One per Region | `additional_regions` |
| `module.log_group[0]` (`observability/cloudwatch/log-group`) and `module.log_export[0]` (`observability/cloudwatch/export`) | When asked | `sync_error_logs` |

Not covered: the settings under [What this module cannot set](#what-this-module-cannot-set). The two `_exclusive`
resources are left out:
the module does not remove what someone adds by hand.

#### Choosing inputs

| You need | Use |
| --- | --- |
| To give a team access to accounts | `account_access`, with `groups` |
| To define what they may do | `permission_sets` |
| New people or groups, without Okta or Entra ID | `users` and `groups` |
| People from Okta, Entra ID or another provider with SCIM | Only their group names in `account_access`; leave `users` and `groups` empty |
| A permission set that exists already | Its name in `account_access` |
| Your own application with Identity Center sign-in | `applications` |
| Applications that get tokens from another provider | `trusted_token_issuers` |
| To see why Active Directory users are missing | `sync_error_logs`. Find the profile with `aws logs describe-delivery-sources` after you added a log delivery once in the console |
| Rules by department or team, such as `aws:PrincipalTag/Department` | `access_control_attributes`. Terraform cannot set a department on a user; it comes from your provider or the console. |
| People to land on one page after sign-in | `permission_sets[*].relay_state`, a console URL |
| Identity Center to survive the loss of a Region | `additional_regions` |

1. Give access to groups, not to single users.
2. Pass `module.organization.account_ids` as `accounts`, and use the labels in `account_access`.
3. Keep admin sessions short: `session_hours = 1`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | Not needed: there is one instance for the organization. One call gives access to many accounts with `accounts` and `account_access` |
| Use it from another account | People sign in to every account in `account_access`; nothing to set up there, except that `customer_managed_policies` and an own permissions boundary must exist in each account. To run this module from another account, make it a delegated administrator |
| Create it in another Region | Not possible: an organization has one instance, in the Region where you switched it on. The provider must use that Region |
| Copy it to other Regions | `additional_regions`. Needs a multi-Region KMS key of your own on the instance, and an external identity provider or the Identity Center directory: Active Directory does not work |

#### Where your users come from

You choose the **identity source** once in the console, under Settings. AWS has no Terraform resource for it.

| Your users are in | Set up in the console | In this module |
| --- | --- | --- |
| Nowhere yet | Nothing: the Identity Center directory is the default | `users` and `groups` |
| Okta, Entra ID, Google Workspace, Ping or another SAML provider, with SCIM | External identity provider, and automatic provisioning | Only the group names, in `account_access` |
| The same, without SCIM | External identity provider | `users` and `groups`, with the same user names as in your provider |
| Active Directory, on AWS or your own | Active Directory, through AWS Managed Microsoft AD or AD Connector | Only the group names, in `account_access` |
| Another LDAP directory | Not possible directly. Connect it to a SAML provider, and that provider to Identity Center. | Only the group names |

- **SCIM** copies users and groups from your provider to Identity Center. Switch it on in the console, and put the
  endpoint and the token it shows into your provider. Do not put the token in Terraform.
- **There is no just-in-time creation.** A user must be in Identity Center before the first sign-in, through SCIM or
  created by hand. If your provider has no SCIM, create the users with `users`, with the same user name as there.
- With SCIM or Active Directory, leave `users` and `groups` empty. Two owners of one user overwrite each other.
- **Switching to SCIM later:** if this module created the users and groups, do not just empty the two inputs, because
  Terraform would delete them. Take them out of the state first, with
  `terraform state rm 'module.<module>.aws_identitystore_user.this' 'module.<module>.aws_identitystore_group.this' 'module.<module>.aws_identitystore_group_membership.this'`.
  Then test the synchronization with one user.
- **Changing the source to Active Directory deletes all users, groups and access.** Changing from it keeps them.

#### What this module cannot set

The Terraform provider has no resource for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Switching Identity Center on | Console, in the management account | Choose the Region with care: it is the one your provider must use |
| Identity source and provider | Console | Choose it before you give anybody access |
| Automatic provisioning (SCIM) | Console, and in your provider | On, if your provider supports it. Renew the token before it expires. |
| SAML certificate of your provider | Console | Import the new one before the old one expires, or nobody can sign in |
| Require user re-authentication | Console | Your choice |
| Session duration of the access portal | Console | 8 to 12 hours. This is not `session_hours`, which limits the session in one account. |
| MFA, and "Send email OTP" for new users | Console | On, when the Identity Center directory is the source. With another provider, MFA is set there. |
| Password and MFA devices of a user | Console, or your provider | See [New users and their password](#new-users-and-their-password) |
| Department and other company fields of a user | Console, or your provider | Needed for `access_control_attributes` such as `enterprise.department` |
| SAML applications | Console | `applications` creates OAuth 2.0 applications only |
| Trusted identity propagation, simplified setup | Console | Off, unless a service such as Amazon Redshift needs it |
| Encryption key | Console or `aws sso-admin update-instance` | Your own multi-Region key from `security/kms` if you need `additional_regions`; otherwise the AWS owned key is enough |
| Grants and sign-in method of an application, needed before it can exchange tokens | `aws sso-admin put-application-grant` and `put-application-authentication-method` | Required for `trusted_token_issuers` to have an effect |
| Limits on the networks that may reach Identity Center | `aws sso-admin update-instance` | Optional |
| Instance name and tags | Console, `aws sso-admin update-instance` or `tag-resource` | Optional |

The `organization` module covers these:

| Setting | Input there |
| --- | --- |
| Trusted access for Identity Center | `trusted_services = ["sso.amazonaws.com"]` |
| Delegated administrator | `delegated_administrators = { <account> = ["sso.amazonaws.com"] }` |
| No separate Identity Center in member accounts | An SCP in `policies` that denies `sso:CreateInstance` |

#### What Terraform does not show

Terraform checks only what it created. If somebody adds one of these in the console, `terraform plan` stays silent:
a user, a group, a permission set, another policy on a permission set, or access to an account. Look them up in the
console or in CloudTrail.

#### Argument coverage

The main arguments of the 16 resources in `hashicorp/aws` v6.75.0, and the input that sets them.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_identitystore_group` | `display_name`, `description` | The `groups` key, `.description` |
| `aws_identitystore_user` | `user_name`, `emails` | The `users` key, `.email` |
| | `name`, `phone_numbers`, `addresses` | `.given_name`, `.family_name` and the other name fields, `.phone_number`, `.address` |
| | The other details | Same name in `users` |
| | `formatted` and `type` of a name, email, phone number or address | Not an input |
| `aws_ssoadmin_permission_set` | `name`, `description`, `relay_state`, `tags` | The `permission_sets` key and fields |
| | `session_duration` | `permission_sets[*].session_hours` |
| `aws_ssoadmin_permission_set_inline_policy` | `inline_policy` | `permission_sets[*].statements` or `.json` |
| `aws_ssoadmin_account_assignment` | `principal_id`, `permission_set_arn`, `target_id` | Found from the names in `account_access` |
| `aws_ssoadmin_application` | `name`, `description`, `status`, `portal_options` | `applications[*].name`, `.description`, `.enabled`, `.url` |
| | `application_provider_arn` | Always the provider for your own applications, the only one AWS allows here |
| | `client_token` | Not an input |
| `aws_ssoadmin_application_access_scope` | `scope`, `authorized_targets` | `applications[*].access_scopes` |
| `aws_ssoadmin_trusted_token_issuer` | `oidc_jwt_configuration` | `trusted_token_issuers` |
| `aws_ssoadmin_instance_access_control_attributes` | `attribute` | `access_control_attributes` |
| `aws_ssoadmin_region` | `region_name` | `additional_regions` |
| Most | `region`, `timeouts` | Not an input: the provider's Region and the defaults |

### Security & Compliance Guardrails

#### Checks at plan

- A name that is neither created here nor exists in Identity Center stops the plan, so a typing error cannot leave
  somebody without access.
- `managed_policy_arns` takes AWS managed policies only. AWS does not accept the ARN of your own policy in a permission
  set; use `customer_managed_policies`.
- In `statements`, an `Allow` takes exact action names; only a `Deny` may use wildcards. **`json` and managed policies
  are not checked for wildcards**, so review those yourself.
- The inline policy and the number of policies fit the AWS limits.
- There is exactly one Identity Center instance in this account and Region.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Of the instance: set in the console, the provider has no resource for it. `kms_key_arn` is only for the log group of `sync_error_logs`. |
| Deletion protection | None. Read the plan: a removed `account_access` entry takes the access away at once. |
| Backup | Not supported. Applying again recreates everything, but new users must set a new password. |
| High availability | `additional_regions` copies the instance to other Regions. |
| Logging | `sync_error_logs` for Active Directory, off by default, for 3 days. CloudTrail records every change and sign-in. |
| Alarms | None. Identity Center publishes no metrics for this. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `permission_sets` with your own statements, policies and boundary. |
| Public access | Not public. |
| Secrets | None. Users set their own password. |
| Cost | Free, except the log group of `sync_error_logs`, which keeps 3 days. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The provider must use the Region of Identity Center, in the management account or the delegated administrator account.
A delegated administrator cannot change access to the management account.

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, the module used none of their deprecated arguments, and IAM Identity
Center was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

The group `developers` must exist, or come from your identity provider.

```hcl
module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"

  permission_sets = {
    ReadOnly = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  account_access = {
    developers = {
      groups          = ["developers"]
      permission_sets = ["ReadOnly"]
      accounts        = ["111122223333"]
    }
  }
}
```

### Complete Production Example

Every input. Names, addresses and account IDs are placeholders. The own policies must exist in each account.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "logs_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso-logs"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/identity-center/platform-prod-sso/sync-errors"] },
      ]
    }
  }
}

module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"
  tags        = { Team = "platform" }

  groups = {
    admins     = { description = "Run the platform." }
    developers = { description = "Build the products." }
  }

  users = {
    "jane@example.com" = {
      given_name  = "Jane"
      family_name = "Doe"
      title       = "Engineer"
      groups      = ["developers"]
    }

    sam = {
      given_name         = "Sam"
      middle_name        = "Lee"
      family_name        = "Carter"
      honorific_prefix   = "Dr."
      honorific_suffix   = "Jr."
      display_name       = "Sam Carter (Ops)"
      nickname           = "Sammy"
      email              = "sam@example.com"
      phone_number       = "+1 555 0100"
      title              = "Operations lead"
      user_type          = "Employee"
      locale             = "en-US"
      preferred_language = "en"
      timezone           = "America/New_York"
      profile_url        = "https://people.example.com/sam"
      groups             = ["admins", "developers"]

      address = {
        street_address = "1 Main Street"
        locality       = "Springfield"
        region         = "NY"
        postal_code    = "10001"
        country        = "US"
      }
    }
  }

  permission_sets = {
    Admin = {
      description         = "Full access. Short sessions."
      session_hours       = 1
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }

    Developer = {
      description               = "Daily work."
      session_hours             = 8
      relay_state               = "https://us-east-1.console.aws.amazon.com/ecs/v2/clusters"
      managed_policy_arns       = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
      customer_managed_policies = [{ name = "developer-extra", path = "/teams/" }]
      tags                      = { Owner = "platform" }

      statements = {
        RestartServices = {
          actions   = ["ecs:UpdateService"]
          resources = ["*"]
          conditions = [
            { test = "StringEquals", variable = "aws:ResourceTag/Department", values = ["$${aws:PrincipalTag/Department}"] },
          ]
        }
      }

      permissions_boundary = {
        customer_managed_policy = { name = "developer-boundary" }
      }
    }
  }

  accounts = {
    orders-dev  = "111122223333"
    orders-prod = "444455556666"
  }

  account_access = {
    admins = {
      groups          = ["admins"]
      permission_sets = ["Admin"]
      accounts        = ["orders-dev", "orders-prod"]
    }

    developers = {
      groups          = ["developers"]
      permission_sets = ["Developer"]
      accounts        = ["orders-dev"]
    }

    jane-in-production = {
      users           = ["jane@example.com"]
      permission_sets = ["Developer"]
      accounts        = ["orders-prod"]
    }
  }

  applications = {
    portal = {
      name                = "Internal portal"
      description         = "Our own portal."
      url                 = "https://portal.example.com"
      enabled             = true
      assignment_required = true
      groups              = ["developers"]
      access_scopes       = { "sso:account:access" = [] }
    }
  }

  trusted_token_issuers = {
    okta = {
      issuer_url               = "https://example.okta.com"
      claim                    = "email"
      identity_store_attribute = "emails.value"
    }
  }

  access_control_attributes = {
    Department = "enterprise.department"
  }

  additional_regions = ["eu-west-1"]

  sync_error_logs = {
    create            = true
    sync_profile_arn  = "arn:aws:identity-sync:us-east-1:111122223333:profile/example-com"
    retention_in_days = 30
  }

  encryption  = "customer_key"
  kms_key_arn = module.logs_key.arn
}
```

#### Together with the organization module

```hcl
module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"
  accounts    = module.organization.account_ids

  account_access = {
    admins = {
      groups          = ["admins"]
      permission_sets = ["AdministratorAccess"]
      accounts        = ["orders-dev", "orders-prod"]
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | `Application` tag. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Only a tag here. | `string` | `**Required**` | Yes |
| `name` | Label for this call, in the `Name` tag. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `groups` | Name to `{ description = null }`. | `map(object({...}))` | `{}` | No |
| `users` | User name to `{ given_name, family_name, email = <user name>, display_name = <full name>, groups = [] }`, and optionally `middle_name`, `honorific_prefix`, `honorific_suffix`, `nickname`, `title`, `user_type`, `phone_number`, `locale`, `preferred_language`, `timezone`, `profile_url` and `address = { street_address, locality, region, postal_code, country }`. | `map(object({...}))` | `{}` | No |
| `permission_sets` | Name to `{ description = null, session_hours = 1, relay_state = null, managed_policy_arns = [], customer_managed_policies = [], statements or json, permissions_boundary = null, tags = {} }`. An own policy is `{ name, path = "/" }`. `statements` is Sid to `{ effect = "Allow", actions, resources, conditions = [] }`. A boundary is `{ managed_policy_arn }` or `{ customer_managed_policy }`. | `map(object({...}))` | `{}` | No |
| `accounts` | Label to account ID. | `map(string)` | `{}` | No |
| `account_access` | Label to `{ groups = [], users = [], permission_sets, accounts }`. Everybody listed gets every set in every account. | `map(object({...}))` | `{}` | No |
| `applications` | Label to `{ name = <label>, description = null, url = null, enabled = true, assignment_required = true, groups = [], users = [], access_scopes = {} }`. With `url` it appears in the access portal. | `map(object({...}))` | `{}` | No |
| `trusted_token_issuers` | Label to `{ issuer_url, claim = "email", identity_store_attribute = "emails.value" }`. At most 10. | `map(object({...}))` | `{}` | No |
| `access_control_attributes` | Session tag to user attribute, for example `Department` to `enterprise.department`. | `map(string)` | `{}` | No |
| `additional_regions` | More Regions for the instance. At most 5. | `set(string)` | `[]` | No |
| `sync_error_logs` | `{ create = false, sync_profile_arn = null, retention_in_days = 3 }`. **Costs money** for each GB. | `object({...})` | `{}` | No |
| `encryption` | Key of the log group: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed exactly when `sync_error_logs.create` is true and `encryption` is `customer_key`. | `string` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `instance_arn` | ARN of the Identity Center instance. For services that connect to it, such as Amazon Redshift. | No |
| `identity_store_id` | ID of the identity store. For services that look up users. | No |
| `group_ids` | Group name to ID, also for groups that were looked up. | No |
| `permission_set_arns` | Permission set name to ARN, also for sets that were looked up. | No |
| `application_arns` | Label to ARN. For `access_scopes` of another application. | No |
| `trusted_token_issuer_arns` | Label to ARN. For the grant of an application. | No |
| `log_group_name` | Log group with the sync errors, or null. | No |

There is no `id` or `arn` output, because the module has no single main resource.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Name of a permission set | **Replaces it and every access that uses it.** People lose access until the apply is done. |
| User name | **Creates another user**, who must set a new password |
| Policies of a permission set | In place. AWS updates the role in every account, which takes a while with many accounts. |
| Label of an `account_access` entry | Nothing: access is tracked by account, set and name |
| Label of an account in `accounts` | Replaces the access to that account |
| Moving a group or set between "created here" and "looked up" | Creates or **deletes** it. Import it first, or remove it from the state. |

### New users and their password

A user that Terraform creates gets **no invitation**. Turn on **Settings, Authentication, Standard authentication, Send
email OTP** once in the console. The user then opens the access portal, enters the user name, and gets an email to set a
password. Without it, an administrator resets the password for each new user.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| "Found 0 Identity Center instances" | Wrong Region or account, or it is not switched on | Use a provider in the Region of the instance |
| The plan finds no group or user | The name does not exist, or is written differently | Copy it from the console; for Okta, check that the group is synchronized |
| `ConflictException` for a user or group | It exists already | Remove it here and only use its name, or import it |
| Access fails with a missing policy | An own policy or boundary does not exist in that account | Create it in every account first, with the same name and path |
| `AccessDeniedException` for the management account | A delegated administrator runs Terraform | Run that part in the management account |
| Adding a Region fails | Two Regions at once, or no multi-Region KMS key on the instance | Apply with `-parallelism=1`; see the AWS page below |

### Quotas

[Source](https://docs.aws.amazon.com/singlesignon/latest/userguide/limits.html).

| Quota | Value |
| --- | --- |
| Managed policies in a permission set | 25. Above 20, also raise "Managed policies per role" in each account. |
| Inline policy | 10,240 characters without white space, 32,768 with it |
| Groups with one permission set in one account | 100 |
| Trusted token issuers | 10 |
| External identity providers | 3 |
| Permission sets | 3,500, more on request |

### Sandbox test

`tests/sandbox` creates a real user, group, permission set and application, and deletes them at the end. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It needs an organization with Identity Center, and the Identity Center directory as the identity source.
- It gives nobody access to an account.
- It does not test account access, Regions or attributes, because those change the real instance, and no `sync_error_logs`, which need Active Directory.

## AWS References

- Permission sets: https://docs.aws.amazon.com/singlesignon/latest/userguide/permissionsetsconcept.html
- Passwords for users created by an API: https://docs.aws.amazon.com/singlesignon/latest/userguide/userswithoutpwd.html
- Identity sources: https://docs.aws.amazon.com/singlesignon/latest/userguide/manage-your-identity-source.html
- SCIM: https://docs.aws.amazon.com/singlesignon/latest/userguide/provision-automatically.html
- Attributes for access control: https://docs.aws.amazon.com/singlesignon/latest/userguide/attributesforaccesscontrol.html
- More than one Region: https://docs.aws.amazon.com/singlesignon/latest/userguide/multi-region-iam-identity-center.html
- Quotas: https://docs.aws.amazon.com/singlesignon/latest/userguide/limits.html
