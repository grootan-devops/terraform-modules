# AWS Organization Module

One place for a whole AWS organization: the organization itself, the OU tree, the member accounts, every kind of
organization policy (SCP, RCP, tag, backup and more), trusted services, delegated administrators, and central root
access. **Call it once, in the management account.**

With only `application`, `environment` and `name` set, it creates an empty organization.

> **You already have an organization?** Import it first, see [Start with an existing
> organization](#start-with-an-existing-organization). Otherwise the apply fails.

### Architecture & Managed Resources

```mermaid
flowchart TB
  org["aws_organizations_organization.this[0]"]
  subgraph tree[Structure]
    ou["aws_organizations_organizational_unit.level_1 to level_5"]
    account["aws_organizations_account.this[label]"]
  end
  subgraph rules[Rules]
    policy["aws_organizations_policy.this[name]"]
    attachment["aws_organizations_policy_attachment.this[name/target]"]
  end
  subgraph control[Central control]
    delegated["aws_organizations_delegated_administrator.this[account/service]"]
    features["aws_iam_organizations_features.this[0]"]
    settings[module.management_account_settings]
  end

  units[organizational_units] --> ou --> org
  accounts[accounts] --> account --> ou
  policies[policies] --> policy --> attachment
  attachment --> org
  attachment --> ou
  attachment --> account
  admins[delegated_administrators] --> delegated --> account
  root[root_access_features] --> features --> org
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_organizations_organization.this[0]` | By default | `create_organization`, `trusted_services` and the policy types in use |
| `aws_organizations_organizational_unit.level_<1-5>["<path>"]` | One per path | `organizational_units` |
| `aws_organizations_account.this["<label>"]` | One per entry | `accounts` |
| `aws_organizations_policy.this["<name>"]` | One per entry | `policies` |
| `aws_organizations_policy_attachment.this["<name>/<target>"]` | One per target | `root`, `ous` and `accounts` of a policy |
| `aws_organizations_delegated_administrator.this["<account>/<service>"]` | One per service | `delegated_administrators` |
| `aws_organizations_aws_service_access.this["<service>"]` | Only with `create_organization = false` | `trusted_services` |
| `aws_organizations_resource_policy.this[0]` | When asked | `resource_policy_json` |
| `aws_organizations_tag.root["<key>"]` | One per tag | `root_tags` |
| `aws_iam_organizations_features.this[0]` | When asked | `root_access_features` |
| `module.management_account_settings[0]` | When asked | `management_account_settings`, through `security/iam/account` |

An OU has one resource per level, because Terraform cannot let a resource point at another copy of itself.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A folder for accounts | `organizational_units`, as a path: `workloads/prod` |
| A new AWS account | `accounts` |
| To limit what people and roles in an account can do | `policies` (an SCP, the default type) |
| To limit who can reach the resources in an account | `policies` with `type = "RESOURCE_CONTROL_POLICY"` |
| Rules for tags, backups, AI opt-out and so on | `policies` with that `type`, and `json` |
| To let IAM Identity Center or CloudTrail work in every account | `trusted_services` |
| A security account that runs GuardDuty for everyone | `delegated_administrators` |
| A security account for Inspector or Detective | `trusted_services` here, and `delegated_admin_account_id` of `security/inspector` or `security/detective` |
| No root passwords in member accounts | `root_access_features` |
| A password policy or alias for the management account | `management_account_settings` |
| The same for a member account | Call `security/iam/account` with a provider for that account |

1. Attach policies to OUs, not to accounts, and try a new one on a test OU before `workloads`. An SCP works the moment
   it is attached.
2. Use `root = true` with care: it reaches every member account at once.
3. Keep labels and paths the same. A new label for an account means **another account**.
4. Run no workloads in the management account. SCPs and RCPs do not limit it.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for the whole organization, with the provider of the management account. It creates member accounts with `accounts`, but nothing inside them |
| Use it from another account | `delegated_administrators` lets a member account manage a service, and `resource_policy_json` lets it manage parts of the organization. A role or user there needs its own permission too |
| Create it in another Region | Global: one call covers every Region |
| Copy it to other Regions | Not needed: Organizations is global |

To set up something inside a member account, such as its password policy, call that module with a provider for the
account.

#### From the console to Terraform

| Page in the AWS Organizations console | Input |
| --- | --- |
| AWS accounts | `organizational_units` and `accounts` |
| Services, "Trusted access" | `trusted_services` |
| Policies, "Enabled" or "Disabled" | A type is on when `policies` uses it, or when it is in `additional_policy_types` |
| Settings, "Delegated administrator for AWS services" | `delegated_administrators` |
| Settings, "Delegated administrator for AWS Organizations" | `resource_policy_json` |

`trusted_services` takes the technical name of a service, which the console does not show. For a service that is on
already, use the name that AWS returns, see [Start with an existing
organization](#start-with-an-existing-organization):

| Console name | `trusted_services` |
| --- | --- |
| Amazon Detective | `detective.amazonaws.com` |
| Amazon GuardDuty | `guardduty.amazonaws.com` |
| Amazon Inspector | `inspector2.amazonaws.com` |
| Amazon Macie | `macie.amazonaws.com` |
| Amazon Q | `q.amazonaws.com` |
| Amazon Security Lake | `securitylake.amazonaws.com` |
| Amazon VPC IP Address Manager | `ipam.amazonaws.com` |
| Artifact | `artifact.amazonaws.com`, or `aws-artifact-account-sync.amazonaws.com` on an older setup |
| AWS Account Management | `account.amazonaws.com` |
| AWS Agent Registry | `agent-registry.amazonaws.com` |
| AWS Application Migration Service | `mgn.amazonaws.com` |
| AWS Backup | `backup.amazonaws.com` |
| AWS CloudFormation StackSets | `stacksets.cloudformation.amazonaws.com` |
| AWS Health | `health.amazonaws.com` |
| AWS IAM Identity Center | `sso.amazonaws.com` |
| AWS Identity and Access Management | `iam.amazonaws.com` (added for you with `root_access_features`) |
| AWS Network Manager | `networkmanager.amazonaws.com` |
| AWS Ops Agent for FinOps | `finops-agent.amazonaws.com` |
| AWS Resilience Hub | `resiliencehub.amazonaws.com` |
| AWS Resource Access Manager | `ram.amazonaws.com` |
| AWS Resource Explorer | `resource-explorer-2.amazonaws.com` |
| AWS Security Incident Response | `security-ir.amazonaws.com` |
| AWS Trusted Advisor | `reporting.trustedadvisor.amazonaws.com` |
| CloudTrail | `cloudtrail.amazonaws.com` |
| Compute Optimizer | `compute-optimizer.amazonaws.com` |
| Config | `config.amazonaws.com` |
| Cost Optimization Hub | `cost-optimization-hub.bcm.amazonaws.com` |
| Declarative Policy for EC2 | `ec2.amazonaws.com` |
| EC2 Capacity Manager | `ec2.capacitymanager.amazonaws.com` |
| Firewall Manager | `fms.amazonaws.com` |
| IAM Access Analyzer | `access-analyzer.amazonaws.com` |
| License Manager | `license-manager.amazonaws.com` |
| S3 Storage Lens | `storage-lens.s3.amazonaws.com` |
| Security Hub | `securityhub.amazonaws.com` |
| Service Catalog | `servicecatalog.amazonaws.com` |
| Service Quotas | `servicequotas.amazonaws.com` |
| Systems Manager | `ssm.amazonaws.com` |
| Tag policies | `tagpolicies.tag.amazonaws.com` |
| VPC Reachability Analyzer | `reachabilityanalyzer.networkinsights.amazonaws.com` |

Other services: see the page of the service in
[Services that work with
Organizations](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_integrate_services_list.html).
AWS recommends turning most of these on in the service's own console or module first, because that also creates what the
service needs. Then list it here, so that Terraform keeps it on.

#### What this module cannot set

The Terraform provider has no resource for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Inviting an AWS account that exists already | Console or `aws organizations invite-account-to-organization`. After it has joined, [import it](#start-with-an-existing-organization). |
| Security Hub CSPM policies | Console or AWS CLI, see [Known Caveats](#known-caveats) |
| Multi-party approval | Console |
| Root email of an account | AWS first, then `accounts[*].email` here |
| Password and MFA of a root user | Console. `root_access_features` lets you delete the root credentials of member accounts instead. |
| `role_name` and `billing_access` of an account | Only when the account is created. Later changes are ignored. |

#### What Terraform does not show

If somebody adds an OU, an account, a policy or an attachment in the console, `terraform plan` stays silent, because
Terraform checks only what it created. Trusted services and policy types are different: the plan shows a change there,
and the next apply reverts it.

#### Argument coverage

Every argument of the ten resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_organizations_organization` | `aws_service_access_principals` | `trusted_services`, plus what other inputs need |
| | `enabled_policy_types` | The types in `policies`, plus `additional_policy_types` |
| | `feature_set` | Always `ALL`: policies need it |
| | `return_organization_only` | Not an input: the module needs the root |
| `aws_organizations_organizational_unit` | `name`, `parent_id` | The path in `organizational_units` |
| `aws_organizations_account` | `name`, `email`, `role_name`, `close_on_deletion` | Same name in `accounts` |
| | `parent_id` | `accounts[*].ou` |
| | `iam_user_access_to_billing` | `accounts[*].billing_access` |
| | `create_govcloud`, `timeouts` | Not an input |
| `aws_organizations_policy` | `name`, `type`, `description` | The `policies` key, `.type`, `.description` |
| | `content` | `policies[*].statements` or `.json` |
| `aws_organizations_policy_attachment` | `policy_id`, `target_id` | `policies[*].root`, `.ous`, `.accounts` |
| Both policy resources | `skip_destroy` | Not an input: a removed policy must really go |
| `aws_organizations_delegated_administrator` | `account_id`, `service_principal` | `delegated_administrators` |
| `aws_organizations_aws_service_access` | `service_principal` | `trusted_services` |
| `aws_organizations_resource_policy` | `content` | `resource_policy_json` |
| `aws_organizations_tag` | `resource_id`, `key`, `value` | `root_tags`; always on the root |
| `aws_iam_organizations_features` | `enabled_features` | `root_access_features` |
| All with tags | `tags` | `tags`, `accounts[*].tags` and the governance tags |

### Security & Compliance Guardrails

#### Checks at plan

- Every OU path, account label and policy target must exist in the inputs, so a typing error cannot leave a policy
  without effect.
- An RCP takes only `Deny`, and its actions must name a service. AWS refuses anything else.
- A policy fits the size limit of its type. The module removes white space first, because AWS counts it here.
- No target gets more policies of one type than AWS allows.
- With `create_organization = false`: this is the management account, and the policy types are on.

The module **cannot** see whether a policy locks people out. A `Deny` without a condition applies to every role in the
target, your own administrators included. You can always repair it from the management account.

#### What Terraform switches off

With `create_organization = true`, the module owns two lists completely:

| List | Not in your inputs means |
| --- | --- |
| Trusted services | AWS stops trusting that service. For example, IAM Identity Center needs `sso.amazonaws.com`. |
| Policy types | The type is switched off and **all its policies are detached** everywhere. |

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported by Organizations. There is no KMS input. |
| Deletion protection | No switch. AWS refuses to delete an organization that has accounts, or an OU that is not empty. |
| Backup | Not supported. Applying again recreates policies and OUs, but **not a closed account**. |
| High availability | Organizations is global. |
| Logging | The module creates no log group. CloudTrail records every change, in the management account. |
| Alarms | None. Organizations publishes no metrics. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `policies` with your own statements. |
| Public access | Not public. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

The provider must use the management account. Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox
test has not run yet. On 2026-12-23 none of the resources or arguments was deprecated in the provider, and AWS
Organizations was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "organization" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/organization?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "org"

  organizational_units = ["security", "workloads", "workloads/prod"]

  accounts = {
    orders-prod = { email = "aws-orders-prod@example.com", ou = "workloads/prod" }
  }

  policies = {
    protect-organization = {
      ous        = ["workloads"]
      statements = { DenyLeave = { actions = ["organizations:LeaveOrganization"] } }
    }
  }
}
```

### Complete Production Example

Every input. Email addresses, account IDs and the alias are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "organization" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/organization?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "org"
  tags        = { Team = "platform" }

  create_organization = true
  trusted_services    = ["sso.amazonaws.com", "cloudtrail.amazonaws.com", "backup.amazonaws.com"]

  organizational_units = [
    "security",
    "infrastructure",
    "workloads",
    "workloads/prod",
    "workloads/dev",
    "suspended",
  ]

  accounts = {
    audit       = { email = "aws-audit@example.com", ou = "security" }
    network     = { email = "aws-network@example.com", ou = "infrastructure" }
    orders-prod = { email = "aws-orders-prod@example.com", ou = "workloads/prod" }

    orders-dev = {
      email             = "aws-orders-dev@example.com"
      name              = "Orders Dev"
      ou                = "workloads/dev"
      role_name         = "OrganizationAccountAccessRole"
      billing_access    = false
      close_on_deletion = false
      tags              = { Team = "orders" }
    }
  }

  policies = {
    protect-organization = {
      description = "No account may leave, and only our Regions."
      ous         = ["infrastructure", "workloads"]

      statements = {
        DenyLeave = { actions = ["organizations:LeaveOrganization"] }

        DenyOtherRegions = {
          not_actions = ["iam:*", "organizations:*", "route53:*", "cloudfront:*", "support:*", "sts:*"]
          conditions = [
            { test = "StringNotEquals", variable = "aws:RequestedRegion", values = ["us-east-1", "eu-west-1"] },
          ]
        }
      }
    }

    block-suspended = {
      ous        = ["suspended"]
      statements = { DenyAll = { actions = ["*"] } }
    }

    s3-only-over-tls = {
      type     = "RESOURCE_CONTROL_POLICY"
      ous      = ["workloads/prod"]
      accounts = ["audit"]
      statements = {
        DenyPlainHttp = {
          actions    = ["s3:*"]
          conditions = [{ test = "BoolIfExists", variable = "aws:SecureTransport", values = ["false"] }]
        }
      }
    }

    tag-values = {
      type = "TAG_POLICY"
      root = true
      json = jsonencode({
        tags = {
          Environment = {
            tag_key   = { "@@assign" = "Environment" }
            tag_value = { "@@assign" = ["dev", "staging", "prod"] }
          }
        }
      })
    }

    no-ai-training = {
      type = "AISERVICES_OPT_OUT_POLICY"
      root = true
      json = jsonencode({ services = { default = { opt_out_policy = { "@@assign" = "optOut" } } } })
    }
  }

  additional_policy_types = ["BACKUP_POLICY"]

  delegated_administrators = {
    audit = ["guardduty.amazonaws.com", "config.amazonaws.com"]
  }

  root_access_features = ["RootCredentialsManagement", "RootSessions"]

  resource_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadPolicies"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::444455556666:root" }
      Action    = ["organizations:DescribePolicy", "organizations:ListPolicies"]
      Resource  = "*"
    }]
  })

  root_tags = { Owner = "platform" }

  management_account_settings = {
    account_alias               = { enabled = true, name = "my-company" }
    password_policy             = { minimum_length = 16 }
    sts_token_version           = "v2Token"
    outbound_federation_enabled = false
  }
}

output "account_ids" {
  description = "ID of each account."
  value       = module.organization.account_ids
}
```

#### Start with an existing organization

Put `import` blocks in your stack. For an account, use its account ID, and copy its real email and name:

```hcl
import {
  to = module.organization.aws_organizations_organization.this[0]
  id = "o-a1b2c3d4e5"
}

import {
  to = module.organization.aws_organizations_organizational_unit.level_1["workloads"]
  id = "ou-ab12-11112222"
}

import {
  to = module.organization.aws_organizations_account.this["orders-prod"]
  id = "444455556666"
}
```

See what is on today, in the management account:

```sh
aws organizations list-aws-service-access-for-organization --query 'EnabledServicePrincipals[].ServicePrincipal'
aws organizations list-roots --query 'Roots[].PolicyTypes'
```

**Read the plan before you apply.** List each trusted service and policy type that it wants to remove in
`trusted_services` and `additional_policy_types`. An account must never show "must be replaced".

If another tool, such as AWS Control Tower, owns the organization, set `create_organization = false` instead. The module
then adds OUs, accounts and policies, and changes nothing about the organization itself.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | `Application` tag. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Only a tag here. | `string` | `**Required**` | Yes |
| `name` | Name of the resource policy, and last part of the default account alias. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `create_organization` | Create or manage the organization. `false` works inside one that something else manages. | `bool` | `true` | No |
| `trusted_services` | Services that may work across the organization. The module adds those that other inputs need. | `set(string)` | `[]` | No |
| `organizational_units` | OU paths, such as `workloads/prod`. List every parent. At most five levels. | `set(string)` | `[]` | No |
| `accounts` | Label to `{ email, name = <label>, ou = null, role_name = "OrganizationAccountAccessRole", billing_access = true, close_on_deletion = false, tags = {} }`. Null `ou` is the root. | `map(object({...}))` | `{}` | No |
| `policies` | Name to `{ type = "SERVICE_CONTROL_POLICY", description = "", statements or json, root = false, ous = [], accounts = [] }`. `statements` is Sid to `{ effect = "Deny", actions or not_actions, resources = ["*"], conditions = [] }`; a condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |
| `additional_policy_types` | Policy types to keep on besides those in `policies`. | `set(string)` | `[]` | No |
| `delegated_administrators` | Account label or ID to the services it manages. | `map(set(string))` | `{}` | No |
| `root_access_features` | `RootCredentialsManagement`, `RootSessions`. | `set(string)` | `[]` | No |
| `resource_policy_json` | Lets member accounts manage parts of the organization. | `string` | `null` | No |
| `root_tags` | Tags on the root of the organization. | `map(string)` | `{}` | No |
| `management_account_settings` | `{ account_alias, password_policy, sts_token_version, outbound_federation_enabled }`, see `security/iam/account`. Setting it, even to `{}`, applies the password policy. | `object({...})` | `null` | No |

Policy types: `SERVICE_CONTROL_POLICY`, `RESOURCE_CONTROL_POLICY`, `TAG_POLICY`, `BACKUP_POLICY`,
`AISERVICES_OPT_OUT_POLICY`, `BEDROCK_POLICY`, `CHATBOT_POLICY`, `DECLARATIVE_POLICY_EC2`, `GUARDDUTY_POLICY`,
`INSPECTOR_POLICY`, `NETWORK_SECURITY_DIRECTOR_POLICY`, `S3_POLICY`, `SECURITYHUB_POLICY`, `UPGRADE_ROLLOUT_POLICY`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Organization ID. Used by `organization_id` in `trusted_principals` of `security/iam/role`, and by `sink.allowed_sources` of `observability/cloudwatch/cross-account-observability`. | No |
| `arn` | Organization ARN. Used by `security/ram` to share with every account. | No |
| `account_ids` | Label to account ID. Used by `security/iam/identity-center`. | No |
| `organizational_unit_ids` | Path to OU ID. For StackSets and policies in other stacks. | No |
| `organizational_unit_arns` | Path to OU ARN. Used by `security/ram` and `management/resource-explorer`. | No |
| `outbound_federation_issuer_url` | Issuer URL of the management account. Null unless turned on. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Label or `email` of an account | **Removes the account and creates another.** To keep it, move it in the state first. |
| Removing an account | Takes it out of the organization, or closes it with `close_on_deletion = true` |
| `name`, `ou`, `tags` of an account | In place. `ou` moves the account, and the policies of the new OU apply at once. |
| `role_name`, `billing_access` | Ignored after creation: AWS only reads them when it creates the account |
| Path of an OU | Replaces the OU and those below it. AWS refuses while accounts are inside, so move them first. |
| `type` or name of a policy | Replaces the policy. Its protection stops for a moment. |
| Last policy of a type | Switches that type off |

- To rename an account label:
  `terraform state mv 'module.organization.aws_organizations_account.this["old"]' 'module.organization.aws_organizations_account.this["new"]'`
- Changing the email of a root user is done in AWS first, then here. The plan is then empty.
- A closed account can be reopened for 90 days through AWS Support. After that it is gone.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `AlreadyInOrganizationException` | The account has an organization already | Import it, see above |
| `EMAIL_ALREADY_EXISTS` | Another AWS account uses the email | Use a new address, for example `aws+orders@example.com` |
| `FinalizingOrganizationException` | AWS is still setting up a new organization | Wait an hour, then apply again |
| `ACCOUNT_NUMBER_LIMIT_EXCEEDED` | The quota, 10 accounts by default | Ask for more in Service Quotas |
| An account cannot leave the organization | It is under 4 days old, or has no payment method | Wait, or add one; or use `close_on_deletion = true` |
| `ConcurrentModificationException` | AWS changes one thing at a time | Apply again |

### Quotas

[Source](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_reference_limits.html).

| Policy type | Largest policy | Policies on one target |
| --- | --- | --- |
| SCP | 10,240 characters | 10, including the AWS policy `FullAWSAccess` |
| RCP | 5,120 characters | 5, one of which AWS uses itself, so 4 |
| AI opt-out | 2,500 characters | 5 |
| Chatbot | 10,000 characters | 5 |
| Others | 10,000 characters | 10 |

An organization has up to 2,000 OUs, five levels deep.

### Sandbox test

`tests/sandbox` creates a real organization with two OUs and three policies, and deletes it at the end. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account that is in no organization.** Run it in your real management account and it fails, because the
  organization exists.
- It creates no account, because AWS cannot delete one right away.
- It costs nothing and works in any Region.

## Known Caveats

- **Security Hub CSPM policies are not possible yet.** AWS has the type `SECURITYHUB_CSPM_POLICY`, but provider 6.75.0
  refuses it, in `policies` and in the policy types of the organization (checked on 2026-12-23). If you use this type
  already, do not manage the organization here: Terraform cannot keep it on, and would switch it off. Set
  `create_organization = false` until the provider supports it: [issue
  51236](https://github.com/hashicorp/terraform-provider-aws/issues/51236).
- **Multi-party approval** has no resource in the provider.

## AWS References

- OU best practices: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_ous_best_practices.html
- SCP syntax: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_syntax.html
- RCP syntax: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_rcps_syntax.html
- All policy types: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies.html
- Services that work with Organizations:
  https://docs.aws.amazon.com/organizations/latest/userguide/orgs_integrate_services_list.html
- Central root access: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_root-enable-root-access.html
