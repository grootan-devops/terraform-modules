# AWS IAM User Module

Creates one IAM user with its groups, policies and optional credentials. **Use it only for a tool that cannot use
a role.** People sign in through `security/identity-center`; workloads use `security/iam/role`.

With only `application`, `environment` and `name` set, you get a user with no permissions and no way to sign in.

### Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph what[What the user may do]
    groupsin[groups]
    inlinein[inline_policies]
    arnsin[managed_policy_arns]
  end

  subgraph signin[How the user signs in]
    loginin[login_profile]
    servicein[service_credentials]
    sshin[ssh_public_keys]
    certin[signing_certificates]
  end

  user[aws_iam_user.this]
  inline["aws_iam_user_policy.this[name]"]
  attached["aws_iam_user_policy_attachment.this[label]"]
  service["aws_iam_service_specific_credential.this[label]"]

  groupsin --> membership["aws_iam_user_group_membership.this[0]"] --> user
  inlinein --> inline --> user
  arnsin --> attached --> user
  inline --> guardinline["aws_iam_user_policies_exclusive.this[0]"]
  attached --> guardattached["aws_iam_user_policy_attachments_exclusive.this[0]"]
  loginin --> login["aws_iam_user_login_profile.this[0]"] --> user
  servicein --> service --> user
  sshin --> ssh["aws_iam_user_ssh_key.this[label]"] --> user
  certin --> cert["aws_iam_signing_certificate.this[label]"] --> user
  service -->|service_credentials| secrets[security/secrets-manager]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_iam_user.this` | Always | The user settings |
| `aws_iam_user_group_membership.this[0]` | With `groups` | `groups` |
| `aws_iam_user_policy.this["<name>"]` | One per `inline_policies` entry | `inline_policies` |
| `aws_iam_user_policy_attachment.this["<label>"]` | One per `managed_policy_arns` entry | `managed_policy_arns` |
| `aws_iam_user_policies_exclusive.this[0]` | By default | `remove_unlisted_inline_policies`, `keep_inline_policy_names` |
| `aws_iam_user_policy_attachments_exclusive.this[0]` | By default | `remove_unlisted_policy_attachments`, `keep_policy_arns` |
| `aws_iam_user_login_profile.this[0]` | When asked | `login_profile` |
| `aws_iam_service_specific_credential.this["<label>"]` | One per `service_credentials` entry | `service_credentials` |
| `aws_iam_user_ssh_key.this["<label>"]` | One per `ssh_public_keys` entry | `ssh_public_keys` |
| `aws_iam_signing_certificate.this["<label>"]` | One per `signing_certificates` entry | `signing_certificates` |

The user is named `<application>-<environment>-<name>`. Above 64 characters it is cut to 58 and ends in `-` and a
5-character hash; the `Name` tag keeps the full name.

Not covered: access keys (`aws_iam_access_key`), which would put a permanent AWS key in the state, MFA devices,
and creating a standalone policy, which `managed_policies` in `security/iam/role` does.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Permissions shared by several users | `groups`, with `security/iam/group` |
| Permissions for this user only | `inline_policies` or `managed_policy_arns` |
| An API key for Bedrock, Claude Platform on AWS, CloudWatch or CloudWatch Logs | `service_credentials` with `expires_in_days` |
| A user name and password for Amazon Keyspaces or CodeCommit over HTTPS | `service_credentials` |
| CodeCommit over SSH | `ssh_public_keys` |
| Console sign-in for a user that cannot use `identity-center` | `login_profile` |
| To replace a credential without downtime | Add a second entry, move the tool to it, then remove the first |
| To block a credential now | `active = false` on its entry |

An API key works only if the user also has permissions. For Bedrock, attach
`arn:aws:iam::aws:policy/AmazonBedrockLimitedAccess` in `managed_policy_arns`; otherwise the guard also detaches it
if something else attached it.

#### Argument coverage

Every argument of the ten resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_iam_user` | `name` | Built from `application`, `environment` and `name` |
| | `path`, `force_destroy` | Same name |
| | `permissions_boundary` | `permissions_boundary_arn` |
| | `tags` | `tags` plus the governance tags |
| `aws_iam_user_group_membership` | `groups` | `groups` |
| `aws_iam_user_policy` | `name`, `policy` | The `inline_policies` key and entry |
| | `name_prefix` | Not an input: names follow the module standard, file 12 |
| `aws_iam_user_policy_attachment` | `policy_arn` | `managed_policy_arns` |
| `aws_iam_user_policies_exclusive` | `policy_names` | The `inline_policies` keys plus `keep_inline_policy_names` |
| `aws_iam_user_policy_attachments_exclusive` | `policy_arns` | `managed_policy_arns` plus `keep_policy_arns` |
| `aws_iam_user_login_profile` | `pgp_key`, `password_length`, `password_reset_required` | Same name in `login_profile` |
| `aws_iam_service_specific_credential` | `service_name` | `service_credentials[*].service_name` |
| | `credential_age_days` | `service_credentials[*].expires_in_days` |
| | `status` | `service_credentials[*].active` |
| `aws_iam_user_ssh_key` | `public_key`, `status` | `ssh_public_keys[*].public_key`, `.active` |
| | `encoding` | Set from the format of the key |
| `aws_iam_signing_certificate` | `certificate_body`, `status` | `signing_certificates[*].certificate_body`, `.active` |

`user`, `user_name` and `username` are always set by the module.

### Security & Compliance Guardrails

#### What ends up in the Terraform state

| Credential | In the state |
| --- | --- |
| Console password | Encrypted. `pgp_key` is required, and only the holder of the private key can read it. |
| **Service credentials and API keys** | **Plain text.** AWS offers no encrypted form. Anyone who can read the state can use them. |
| SSH keys and signing certificates | Public part only. The module refuses a private key. |

If you use `service_credentials`, limit who can read the state, encrypt it, and copy the secret to
`security/secrets-manager` for the tool that needs it.

#### Checks at plan

- An API key must have an expiry, because AWS otherwise creates one that never ends. Use the shortest that works.
- A console password has at least 14 characters.
- In `statements`, an `Allow` takes exact action names; only a `Deny` may use wildcards. **`json` and
  `managed_policy_arns` are not checked for wildcards**, so review those yourself.
- The IAM quotas for groups, policies, keys and certificates.
- Every ARN is in the partition of the provider.

Scanner rule skipped: `AWS-0143` on `aws_iam_user.this`, which refuses policies directly on a user. A single tool
with its own permissions needs no group. Prefer `groups` when several users share the same permissions.

The module cannot require MFA. For a user with a console password, add a policy that denies actions without it;
the complete example of `security/iam/group` has one.

#### The two guards

Both compare the user with your inputs on every apply:

| Someone adds outside Terraform | Guard | Next apply |
| --- | --- | --- |
| An inline policy | `remove_unlisted_inline_policies` | Deletes it |
| An attached policy | `remove_unlisted_policy_attachments` | Detaches it; the policy itself stays |

They act only when Terraform applies. If another stack manages a policy on this user, list it in
`keep_inline_policy_names` or `keep_policy_arns`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported by IAM. There is no KMS input. |
| Deletion protection | IAM has no such switch. With `force_destroy = false`, a user with credentials from outside is not destroyed. |
| Backup | Not supported by IAM. Applying again recreates everything, with new IDs. |
| High availability | IAM is global. |
| Logging | The module creates no log group. CloudTrail records IAM calls. |
| Alarms | None. IAM publishes no metric for this. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0. On 2026-12-23 none of the resources or arguments was
deprecated in the provider, and IAM was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "user" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/user?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "legacy-tool"
  groups      = ["orders-prod-support"]
}
```

### Complete Production Example

Every input. Bucket, group and policy names are placeholders; the group and the boundary policy must exist.

```hcl
provider "aws" {
  region = "us-east-1"
}

variable "pgp_public_key" {
  description = "Base64 PGP public key of the person who receives the console password."
  type        = string
}

variable "ssh_public_key" {
  description = "ssh-rsa public key for CodeCommit."
  type        = string
}

variable "signing_certificate" {
  description = "PEM certificate, without its private key."
  type        = string
}

data "aws_caller_identity" "current" {}

module "user" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/user?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "legacy-tool"
  tags        = { Team = "payments" }

  path                     = "/tools/"
  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/workload-boundary"
  force_destroy            = false
  groups                   = ["orders-prod-support"]

  inline_policies = {
    read-exports = {
      statements = {
        ReadExports = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::my-orders-exports/*"]
        }
      }
    }
  }

  managed_policy_arns = {
    bedrock = "arn:aws:iam::aws:policy/AmazonBedrockLimitedAccess"
  }

  remove_unlisted_inline_policies    = true
  keep_inline_policy_names           = ["security-scanner"]
  remove_unlisted_policy_attachments = true
  keep_policy_arns                   = ["arn:aws:iam::aws:policy/SecurityAudit"]

  login_profile = {
    pgp_key                 = var.pgp_public_key
    password_length         = 24
    password_reset_required = true
  }

  service_credentials = {
    bedrock = {
      service_name    = "bedrock.amazonaws.com"
      expires_in_days = 30
    }

    git = {
      service_name = "codecommit.amazonaws.com"
      active       = true
    }
  }

  ssh_public_keys = {
    build-server = {
      public_key = var.ssh_public_key
      active     = true
    }
  }

  signing_certificates = {
    current = {
      certificate_body = var.signing_certificate
      active           = true
    }
  }
}

output "encrypted_password" {
  description = "Console password, encrypted for the owner of the PGP key."
  value       = module.user.encrypted_password
}
```

To read the console password, its owner runs:

```sh
terraform output -raw encrypted_password | base64 --decode | gpg --decrypt
```

#### Store an API key in Secrets Manager

```hcl
resource "aws_secretsmanager_secret_version" "bedrock" {
  secret_id     = module.secret.id
  secret_string = module.user.service_credentials["bedrock"].secret
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ + = . @ -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `path` | IAM path. Changes the ARN. | `string` | `"/"` | No |
| `permissions_boundary_arn` | Policy that caps what the user can do. | `string` | `null` | No |
| `force_destroy` | Destroy the user with credentials from outside, instead of failing. | `bool` | `false` | No |
| `groups` | Names of the user's groups, at most 10. Groups added elsewhere are left alone. | `set(string)` | `[]` | No |
| `inline_policies` | Policy name to `{ json }` or `{ statements }`. `statements` is Sid to `{ effect = "Allow", actions, resources, conditions = [] }`; a condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |
| `managed_policy_arns` | Label to the ARN of an existing policy. At most 20 with `keep_policy_arns`. | `map(string)` | `{}` | No |
| `remove_unlisted_inline_policies` | Guard for inline policies. | `bool` | `true` | No |
| `remove_unlisted_policy_attachments` | Guard for attached policies. | `bool` | `true` | No |
| `keep_inline_policy_names` | Inline policies from another stack that the guard leaves alone. | `set(string)` | `[]` | No |
| `keep_policy_arns` | Policies attached by another stack that the guard leaves attached. It attaches a listed policy that is missing. | `set(string)` | `[]` | No |
| `login_profile` | `{ pgp_key, password_length = 20, password_reset_required = true }`. `pgp_key` is `keybase:<username>` or a base64 public key. | `object({...})` | `null` | No |
| `service_credentials` | Label to `{ service_name, active = true, expires_in_days = null }`. Two per service. | `map(object({...}))` | `{}` | No |
| `ssh_public_keys` | Label to `{ public_key, active = true }`. RSA, at most five. | `map(object({...}))` | `{}` | No |
| `signing_certificates` | Label to `{ certificate_body, active = true }`. PEM, at most two. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | User ID, which is the user name. | No |
| `arn` | User ARN. Used by `trusted_principals` of `security/iam/role`. | No |
| `encrypted_password` | Console password, encrypted with `pgp_key`. For its owner. | No |
| `service_credentials` | Label to `{ username, secret }`. For `security/secrets-manager`. | Yes |
| `ssh_key_ids` | Label to key ID. It is the SSH user name for CodeCommit. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | Renames the user in place, and **replaces its policies and every credential** |
| `path` | In place. The ARN changes. |
| Any field of `login_profile` | Creates a new password |
| `service_name` or `expires_in_days` | Replaces the credential. The old one stops working. |
| `active` | In place |
| `public_key`, `certificate_body`, or any map key | Replaces that object |

- An API key that has expired is not renewed. Add a new entry, then remove the old one.
- An imported login profile or credential has no password in the state: AWS shows it only once.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `DeleteConflict` on destroy | The user has an access key, MFA device or password from outside | Set `force_destroy = true`, apply, then destroy |
| `EntityAlreadyExists` | The name is taken; IAM ignores upper and lower case | Change `name` |
| `NoSuchEntity` for a group | A name in `groups` does not exist | Create it first, or pass `module.<group>.id` |
| `PasswordPolicyViolation` | The account's password policy is longer than `password_length` | Raise `password_length` |
| `DuplicateCertificate` | Another user in the account has the same certificate | Give each user its own |

### Quotas

[Source](https://docs.aws.amazon.com/general/latest/gr/iam-service.html). All are checked at plan except the last.

| Quota | Value |
| --- | --- |
| Inline policies of a user, together | 2,048 characters, not counting white space |
| Managed policies on a user | 10, up to 20 on request. The module accepts 20. |
| Groups of a user | 10 |
| Credentials for one service | 2 |
| SSH public keys / signing certificates | 5 / 2 |
| Users in an account | 5,000 |

### Sandbox test

`tests/sandbox` creates a real user, a group and two service credentials that are switched off. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs nothing and leaves nothing behind. While it runs, the secrets are in the memory of Terraform only.
- It works in any Region, in the standard partition only.
- It does not test the console password, SSH keys or certificates: they need a real key from you.

## AWS References

- When to use an IAM user: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_users.html
- API keys: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_api_keys_for_aws_services.html
- Service-specific credentials: https://docs.aws.amazon.com/IAM/latest/APIReference/API_CreateServiceSpecificCredential.html
- Security best practices: https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html
