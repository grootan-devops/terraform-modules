# AWS IAM Role Module

Creates one IAM role with everything that belongs to it: who may assume it, its inline policies, new
standalone policies, attached existing policies, and an instance profile for EC2. Two guards remove
policies that someone adds outside Terraform.

With only `application`, `environment`, `name` and one trust input set, you get a role with no
permissions, one-hour sessions, and both guards on.

### Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph who[Who may assume the role]
    services[trusted_services, trust_conditions]
    principals[trusted_principals]
    oidc[trusted_oidc]
    saml[trusted_saml]
  end

  subgraph what[What the role may do]
    inlinein[inline_policies]
    managedin[managed_policies]
    arnsin[managed_policy_arns]
  end

  role[aws_iam_role.this]
  inline["aws_iam_role_policy.this[name]"]
  policy["aws_iam_policy.this[key]"]
  created["aws_iam_role_policy_attachment.created[key]"]
  attached["aws_iam_role_policy_attachment.this[key]"]
  guardinline["aws_iam_role_policies_exclusive.this[0]"]
  guardattached["aws_iam_role_policy_attachments_exclusive.this[0]"]
  profile["aws_iam_instance_profile.this[0]"]

  services --> role
  principals --> role
  oidc --> role
  saml --> role
  inlinein --> inline --> role
  managedin --> policy --> created --> role
  arnsin --> attached --> role
  inline --> guardinline
  created --> guardattached
  attached --> guardattached
  role --> profile
  role -->|arn| consumer[Lambda, ECS, EKS and other services]
  profile -->|instance_profile_name| ec2[EC2 instance]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_iam_role.this` | Always | The trust inputs and role settings |
| `aws_iam_role_policy.this["<name>"]` | One per `inline_policies` entry | `inline_policies` |
| `aws_iam_policy.this["<key>"]` | One per `managed_policies` entry | `managed_policies` |
| `aws_iam_role_policy_attachment.created["<key>"]` | One per `managed_policies` entry | Attaches the policy above |
| `aws_iam_role_policy_attachment.this["<key>"]` | One per `managed_policy_arns` entry | `managed_policy_arns` |
| `aws_iam_role_policies_exclusive.this[0]` | By default | `remove_unlisted_inline_policies`, `keep_inline_policy_names` |
| `aws_iam_role_policy_attachments_exclusive.this[0]` | By default | `remove_unlisted_policy_attachments`, `keep_policy_arns` |
| `aws_iam_instance_profile.this[0]` | When asked | `create_instance_profile` |

The role is named `<application>-<environment>-<name>`. Above 64 characters it is cut to 58 and ends in
`-` and a 5-character hash; the `Name` tag keeps the full name.

Not covered: service-linked roles, users, groups, and the OIDC and SAML providers themselves, which
`security/iam/identity-provider` creates.

#### Choosing inputs

Follow these rules when you write a call to this module, by hand or with an AI assistant.

Who may assume the role:

| Who | Use |
| --- | --- |
| An AWS service such as Lambda, ECS tasks or EC2 | `trusted_services` |
| A service, but only for your account or one resource | `trusted_services` with `trust_conditions` |
| An EKS pod through Pod Identity | `trusted_services = ["pods.eks.amazonaws.com"]` |
| Another account, a role or a user | `trusted_principals` |
| Every account in your organization | `trusted_principals` with `organization_id` |
| A company outside your organization | `trusted_principals` with `third_party = true` and `external_id` |
| GitHub Actions, GitLab, or an EKS service account (IRSA) | `trusted_oidc` |
| People who sign in through a SAML provider such as Okta | `trusted_saml` |

What the role may do:

| You need | Use |
| --- | --- |
| Permissions for this role only | `inline_policies` |
| A policy that other roles use too, or one too long for inline | `managed_policies` |
| A policy that already exists, AWS managed or your own | `managed_policy_arns` |
| A cap on what the role can ever do | `permissions_boundary_arn` |
| To use the role on an EC2 instance | `create_instance_profile = true` |
| Another stack or tool to keep its policy on this role | `keep_inline_policy_names` or `keep_policy_arns` |

1. Write policies with `statements`. Use `json` only for a document that another module gives you, or for
   something `statements` cannot express, such as `NotAction`.
2. Give each policy the exact actions and resource ARNs it needs.
3. Use map keys that stay the same. A changed key destroys the old policy or attachment and creates a new
   one.
4. Pass `module.<label>.arn` to the service that uses the role. EC2 takes `instance_profile_name` instead.
5. Leave both guards on. Turn one off only when another stack manages policies on this role and you cannot
   list them.

#### Argument coverage

Every argument of the seven resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_iam_role` | `name` | Built from `application`, `environment` and `name` |
| | `assume_role_policy` | Built from the trust inputs |
| | `description`, `path`, `max_session_duration`, `force_detach_policies` | Same name |
| | `permissions_boundary` | `permissions_boundary_arn` |
| | `tags` | `tags` plus the governance tags |
| | `inline_policy`, `managed_policy_arns` | Not used: deprecated in the provider |
| `aws_iam_role_policy` | `name`, `policy` | The `inline_policies` key and entry |
| `aws_iam_policy` | `name` | The role's full name plus the `managed_policies` key |
| | `policy`, `description`, `path` | `managed_policies[*]` |
| | `tags` | Same as the role, with its own `Name` |
| | `delay_after_policy_creation_in_ms` | Not an input: it only slows down policy updates |
| `aws_iam_role_policy_attachment` | `policy_arn` | `managed_policies` and `managed_policy_arns` |
| `aws_iam_role_policies_exclusive` | `policy_names` | The `inline_policies` keys plus `keep_inline_policy_names` |
| `aws_iam_role_policy_attachments_exclusive` | `policy_arns` | Every attached policy plus `keep_policy_arns` |
| `aws_iam_instance_profile` | `name`, `path`, `role`, `tags` | Same as the role |
| All | `name_prefix` | Not an input: names follow the module standard, file 12 |

`role` and `role_name` are always set by the module.

### Security & Compliance Guardrails

#### Trust policy

| From | Action | Conditions |
| --- | --- | --- |
| `trusted_services` | `sts:AssumeRole` | `aws:SourceAccount` and `aws:SourceArn` from `trust_conditions` |
| `trusted_services` with `pods.eks.amazonaws.com` | `sts:AssumeRole`, `sts:TagSession` | The same |
| `trusted_principals` | `sts:AssumeRole` | `aws:PrincipalOrgID`, `sts:ExternalId`, `aws:MultiFactorAuthPresent`, when set |
| `trusted_oidc` | `sts:AssumeRoleWithWebIdentity` | `aud` equals one of `audiences`, and `sub` is like one of `subjects` |
| `trusted_saml` | `sts:AssumeRoleWithSAML` | `SAML:aud` equals one of `audiences` |

- Set `trust_conditions` for each service that sends these keys: it stops the service from using your role
  for another customer. Services that do not send them, such as EC2, cannot assume the role with the
  condition in place.
- Trusting an account means that its administrators decide which of its users get in. Name roles in `arns`
  to be stricter.
- The only `*` principal the module writes is for `organization_id` alone, limited to that organization by
  its condition.

#### Checks at plan

- At least one trust input is set, so there is never a role that nobody can use.
- An OIDC subject must name its owner. `*`, `repo:*` and `repo:my-org*/app:*` are refused, because
  strangers could match them.
- `third_party = true` needs an `external_id`.
- In `statements`, an `Allow` takes exact action names; only a `Deny` may use wildcards. **`json` and
  `managed_policy_arns` are not checked for wildcards**, so review those yourself.
- Inline policies fit 10,240 characters together and each managed policy fits 6,144, not counting white
  space.
- Every ARN is in the partition of the provider.
- `create_instance_profile` needs EC2 in `trusted_services`.

#### The two guards

Both compare the role with your inputs on every apply:

| Someone adds outside Terraform | Guard | Next apply |
| --- | --- | --- |
| An inline policy, for example in the console | `remove_unlisted_inline_policies` | Deletes it |
| An attached policy | `remove_unlisted_policy_attachments` | Detaches it; the policy itself stays |

They act only when Terraform applies; they do not block the change when it happens. `terraform plan` shows
it.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported by IAM. There is no KMS input. |
| Deletion protection | IAM has no such switch. With `force_detach_policies = false`, a role with policies from outside is not destroyed. |
| Backup | Not supported by IAM. Applying again recreates the role with a new `unique_id`. |
| High availability | IAM is global. |
| Logging | The module creates no log group. CloudTrail records IAM and STS calls. |
| Alarms | None. A role has no metric. |

Never put secrets in policies, tags or `external_id`: they are plain text in state and CloudTrail.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0. On 2026-12-22 none of the seven resources was deprecated
in the provider, the module used none of their deprecated arguments, and IAM was on none of the AWS
maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "dev"
  name             = "worker"
  trusted_services = ["lambda.amazonaws.com"]
}
```

### Complete Production Example

Every input. The partner account, external ID, GitHub repository, bucket and policy names are placeholders;
the OIDC and SAML providers and the boundary policy must exist.

```hcl
provider "aws" {
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
}

module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "worker"
  description = "Orders worker on EC2."
  tags        = { Team = "payments" }

  path                     = "/orders/"
  max_session_duration     = 7200
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"
  force_detach_policies    = false

  trusted_services = ["ec2.amazonaws.com", "scheduler.amazonaws.com"]
  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:aws:scheduler:us-east-1:${local.account_id}:schedule-group/orders"]
    }
  }

  trusted_principals = {
    operators = {
      account_ids = [local.account_id]
      require_mfa = true
    }

    partner = {
      account_ids = ["444455556666"]
      third_party = true
      external_id = "orders-7f3a9c"
    }
  }

  trusted_oidc = {
    github = {
      provider_arn = "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:my-org/orders:ref:refs/heads/main"]
    }
  }

  trusted_saml = {
    okta = {
      provider_arn = "arn:aws:iam::${local.account_id}:saml-provider/okta"
    }
  }

  inline_policies = {
    consume-queue = {
      statements = {
        ConsumeQueue = {
          actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
          resources = ["arn:aws:sqs:us-east-1:${local.account_id}:orders"]
        }
      }
    }
  }

  managed_policies = {
    read-files = {
      description = "Read the files of the orders bucket."

      statements = {
        ReadFiles = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::my-orders-bucket/*"]
          conditions = [
            { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
          ]
        }

        DenyPlainHttp = {
          effect    = "Deny"
          actions   = ["s3:*"]
          resources = ["*"]
          conditions = [
            { test = "Bool", variable = "aws:SecureTransport", values = ["false"] },
          ]
        }
      }
    }
  }

  managed_policy_arns = {
    session_manager = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  }

  remove_unlisted_inline_policies    = true
  keep_inline_policy_names           = ["security-scanner"]
  remove_unlisted_policy_attachments = true
  keep_policy_arns                   = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]

  create_instance_profile = true
}
```

#### Use the instance profile

```hcl
resource "aws_instance" "worker" {
  ami                  = var.ami_id
  instance_type        = "t3.micro"
  iam_instance_profile = module.role.instance_profile_name
}
```

#### Use a policy from another module

```hcl
module "consumer_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "consumer"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { consume = { json = module.queue.consumer_policy_json } }
}
```

#### Share a created policy with a second role

```hcl
managed_policy_arns = { read_files = module.role.policy_arns["read-files"] }
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ + = . @ -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `description` | Role description, at most 1,000 characters. | `string` | `null` | No |
| `path` | IAM path of the role, its instance profile and its new policies. Replaces them. | `string` | `"/"` | No |
| `max_session_duration` | Longest CLI or API session, 3600 to 43200 seconds. Does not limit AWS services. | `number` | `3600` | No |
| `permissions_boundary_arn` | Policy that caps what the role can do. | `string` | `null` | No |
| `force_detach_policies` | Detach policies from outside when the role is destroyed, instead of failing. | `bool` | `false` | No |
| `trusted_services` | AWS services that may assume the role. | `set(string)` | `[]` | No |
| `trust_conditions` | Service to `{ source_accounts = [], source_arns = [] }`. At least one; both must match. | `map(object({...}))` | `{}` | No |
| `trusted_principals` | Label to `{ account_ids = [], arns = [], organization_id = null, external_id = null, third_party = false, require_mfa = false }`. At least one of the first three. | `map(object({...}))` | `{}` | No |
| `trusted_oidc` | Label to `{ provider_arn, audiences = ["sts.amazonaws.com"], subjects }`. | `map(object({...}))` | `{}` | No |
| `trusted_saml` | Label to `{ provider_arn, audiences = [] }`. Empty uses the global sign-in URL; China needs its own. | `map(object({...}))` | `{}` | No |
| `inline_policies` | Policy name to `{ json }` or `{ statements }`. `statements` is Sid to `{ effect = "Allow", actions, resources, conditions = [] }`; a condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |
| `managed_policies` | Name suffix to the same, plus `description = null` and `path = null` (the role's). Changing either replaces the policy. | `map(object({...}))` | `{}` | No |
| `managed_policy_arns` | Label to the ARN of an existing policy. | `map(string)` | `{}` | No |
| `remove_unlisted_inline_policies` | Guard for inline policies. | `bool` | `true` | No |
| `keep_inline_policy_names` | Inline policies from another stack that the guard leaves alone. | `set(string)` | `[]` | No |
| `remove_unlisted_policy_attachments` | Guard for attached policies. | `bool` | `true` | No |
| `keep_policy_arns` | Policies attached by another stack that the guard leaves attached. It attaches a listed policy that is missing. | `set(string)` | `[]` | No |
| `create_instance_profile` | Create an instance profile for EC2. | `bool` | `false` | No |

At least one of `trusted_services`, `trusted_principals`, `trusted_oidc` and `trusted_saml` is needed.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Role ID, which is the role name. | No |
| `arn` | Role ARN. Pass it to the service that uses the role. | No |
| `name` | Role name as created. | No |
| `unique_id` | `AROA...` ID. Changes when the role is replaced. | No |
| `policy_arns` | ARN of each `managed_policies` entry, by key. | No |
| `instance_profile_name` | For `iam_instance_profile` of an EC2 instance. Null without an instance profile. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `path` | **Replaces the role**, its policies and its instance profile. Whatever uses the old ARN stops working until it gets the new one. |
| `description` or `path` of a `managed_policies` entry | Replaces that policy |
| A key in `inline_policies`, `managed_policies` or `managed_policy_arns` | Replaces that policy or attachment |
| Anything else | In place |

- Moving an ARN to another `managed_policy_arns` key can leave the policy detached after one apply. Apply
  again and check that the plan is empty.
- Turning a guard off changes nothing on the role. It only stops the clean-up.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| A service "cannot assume" a role made in the same apply | IAM needs a few seconds to spread a new role | Apply again |
| Apply fails with an invalid principal in the trust policy | A role in `trusted_principals[*].arns` does not exist | Create that role first |
| `DeleteConflict` on destroy | A policy was attached outside Terraform | Apply, then destroy; or set `force_detach_policies = true` |
| The plan keeps adding an inline policy name | `keep_inline_policy_names` lists a policy that does not exist | Remove the name; the guard cannot create it |
| `EntityAlreadyExists` | The name is taken; IAM ignores upper and lower case | Change `name` |
| `LimitExceeded` | An IAM quota | See below |

### Quotas

IAM is free. The quotas that matter
([source](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html)):

| Quota | Value | Checked at plan |
| --- | --- | --- |
| Inline policies of a role, together | 10,240 characters | Yes |
| One managed policy | 6,144 characters | Yes |
| Trust policy | 2,048 characters, up to 8,192 on request | No |
| Managed policies on a role | 20, up to 25 on request | No |
| Roles in an account | 1,000, more on request | No |

### Sandbox test

`tests/sandbox` creates real IAM roles, a policy and an instance profile in the account you are logged in
to. They cost nothing. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It works in any Region, in the standard partition only.
- Nothing stays behind.
- It does not test SAML, or signing in through GitHub: both need a real provider.

## AWS References

- Trust policies: https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_elements_principal.html
- Confused deputy: https://docs.aws.amazon.com/IAM/latest/UserGuide/confused-deputy.html
- GitHub Actions: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_create_for-idp_oidc.html
- Inline or managed policies: https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_managed-vs-inline.html
- Permissions boundaries: https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html
- Instance profiles: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_switch-role-ec2_instance-profiles.html
