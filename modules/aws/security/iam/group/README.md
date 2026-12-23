# AWS IAM Group Module

Creates one IAM group with its inline policies and attached policies. Users join it through the `groups` input of
`security/iam/user`.

With only `application`, `environment` and `name` set, you get a group with no permissions.

### Architecture & Managed Resources

```mermaid
flowchart LR
  inlinein[inline_policies] --> inline["aws_iam_group_policy.this[name]"]
  arnsin[managed_policy_arns] --> attached["aws_iam_group_policy_attachment.this[number]"]
  inline --> group[aws_iam_group.this]
  attached --> group
  group -->|id| user[security/iam/user]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_iam_group.this` | Always | `application`, `environment`, `name`, `path` |
| `aws_iam_group_policy.this["<name>"]` | One per `inline_policies` entry | `inline_policies` |
| `aws_iam_group_policy_attachment.this[<number>]` | One per `managed_policy_arns` entry | `managed_policy_arns` |

The group is named `<application>-<environment>-<name>`. Above 128 characters it is cut to 122 and ends in `-`
and a 5-character hash. IAM groups take no tags.

Not covered, on purpose:

- **Who is in the group.** Each user lists its own groups. `aws_iam_group_membership` would remove users that
  another stack adds.
- **Creating a standalone policy.** `managed_policies` in `security/iam/role` does that.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Access for people in your company | `security/iam/identity-center`, not an IAM group |
| Permissions for this group only | `inline_policies` |
| A policy that already exists | `managed_policy_arns` |
| More than 5,120 characters of policy | `managed_policy_arns` |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: a policy cannot name a group as principal. To let its members work in another account, allow `sts:AssumeRole` in the group's policy, and create a role there with `trusted_principals` of `security/iam/role` |
| Create it in another Region | Global: one call covers every Region |
| Copy it to other Regions | Not needed: IAM is global |

For people who need many accounts, use `security/iam/identity-center` instead.

#### Argument coverage

Every argument of the three resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_iam_group` | `name` | Built from `application`, `environment` and `name` |
| | `path` | `path` |
| `aws_iam_group_policy` | `name`, `policy` | The `inline_policies` key and entry |
| | `name_prefix` | Not an input: names follow the module standard, file 12 |
| `aws_iam_group_policy_attachment` | `policy_arn` | `managed_policy_arns` |

`group` and `group_name` are always set by the module.

### Security & Compliance Guardrails

#### Checks at plan

- In `statements`, an `Allow` takes exact action names; only a `Deny` may use wildcards. **`json` and
  `managed_policy_arns` are not checked for wildcards**, so review those yourself.
- Inline policies fit 5,120 characters together, not counting white space.
- At most 10 managed policies, which IAM does not raise.
- Every ARN is in the partition of the provider.

#### MFA

The module does not require MFA. If people with a console password are in the group, add the `DenyWithoutMfa`
statement of the complete example, with the actions you want to protect.

Scanner rule skipped: `AWS-0123` on `aws_iam_group.this`, which wants that for every group. It would lock out tools
that use an API key, because they cannot use MFA.

#### Changes made outside Terraform

A policy that someone adds by hand, for example in the console, stays, and `terraform plan` does not show it.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported by IAM. There is no KMS input. |
| Deletion protection | IAM has no such switch. A group that still has users is not destroyed. |
| Backup | Not supported by IAM. Applying again recreates everything, with new IDs. |
| High availability | IAM is global. |
| Logging | The module creates no log group. CloudTrail records IAM calls. |
| Alarms | None. IAM publishes no metric for this. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `inline_policies` and `managed_policy_arns`. |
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
module "group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "support"

  managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
}
```

### Complete Production Example

Every input, with a user in the group. Bucket and policy names are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

module "group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "support"
  path        = "/orders/"

  inline_policies = {
    read-exports = {
      statements = {
        ReadExports = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::my-orders-exports/*"]
          conditions = [
            { test = "StringEquals", variable = "aws:ResourceAccount", values = [data.aws_caller_identity.current.account_id] },
          ]
        }

        DenyWithoutMfa = {
          effect    = "Deny"
          actions   = ["s3:*"]
          resources = ["*"]
          conditions = [
            { test = "BoolIfExists", variable = "aws:MultiFactorAuthPresent", values = ["false"] },
          ]
        }
      }
    }
  }

  managed_policy_arns = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]

}

module "user" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/user?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "support-tool"
  groups      = [module.group.id]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ + = . @ -`. | `string` | `**Required**` | Yes |
| `path` | IAM path. Changes the ARN. | `string` | `"/"` | No |
| `inline_policies` | Policy name to `{ json }` or `{ statements }`. `statements` is Sid to `{ effect = "Allow", actions, resources, conditions = [] }`; a condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |
| `managed_policy_arns` | ARNs of existing policies to attach, at most 10, also one created in the same apply. | `list(string)` | `[]` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Group ID, which is the group name. Used by `groups` of `security/iam/user`. | No |
| `arn` | Group ARN. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | Renames the group in place and replaces its policies, so access stops briefly. The ARN changes. |
| `path` | In place. The ARN changes. |
| A key in `inline_policies` | Replaces that policy |

- Removing an entry from the middle of `managed_policy_arns` detaches the policies after it and attaches them
  again in the same apply, so access stops for a moment. Add new ones at the end.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `DeleteConflict` on destroy | The group still has users, or a policy from outside | Remove the users and that policy, then destroy again |
| `EntityAlreadyExists` | The name is taken; IAM ignores upper and lower case | Change `name` |

An account can have 300 groups, up to 500 on request
([quotas](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html)).

### Sandbox test

`tests/sandbox` creates a real group with two policies. It costs nothing and leaves nothing behind. It works in
any Region, in the standard partition only. How to run it: [module standard, file
07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

## AWS References

- IAM groups: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_groups.html
- Inline or managed policies: https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_managed-vs-inline.html
