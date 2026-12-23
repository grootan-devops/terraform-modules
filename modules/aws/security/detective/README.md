# AWS Detective Module

Turns on Amazon Detective, which helps to find out what happened after a security finding. It collects CloudTrail
events, VPC flow logs and GuardDuty findings into one behavior graph. With only the required inputs it does that for
this account, in this Region.

### Architecture & Managed Resources

```mermaid
flowchart LR
  enabledin[enabled] --> graph1[aws_detective_graph.this]
  membersin[members] --> member["aws_detective_member.this[account]"]
  member -->|graph_arn| graph1
  autoin[auto_enable_new_accounts] --> orgconf[aws_detective_organization_configuration.this]
  orgconf -->|graph_arn| graph1
  adminin[delegated_admin_account_id] --> admin[aws_detective_organization_admin_account.this]
  graph1 --> arn[arn]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_detective_graph.this[0]` | By default | `enabled` |
| `aws_detective_member.this["<account>"]` | One per `members` entry | `members` |
| `aws_detective_organization_admin_account.this[0]` | When asked | `delegated_admin_account_id` |
| `aws_detective_organization_configuration.this[0]` | When asked | `auto_enable_new_accounts` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Detective for this account only | Nothing more: that is the default |
| To name the security account for the organization | In the management account: `delegated_admin_account_id`, with `enabled = false` |
| Accounts of the organization that exist already | In the security account: `members` |
| Accounts that join later | In the security account: `auto_enable_new_accounts = true` |
| An account outside the organization | `members`. It gets an invitation and must accept it |

Naming the administrator makes AWS create the graph in that account. The call there still uses `enabled = true`: AWS
returns the same graph and never makes a second one. Use the same security account as for GuardDuty and Security Hub, so
that the links between them work.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call in the security account covers the others with `members` and `auto_enable_new_accounts`. Without an organization, one call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | The administrator sees the data of all members. An invited account must accept first, with `aws detective accept-invitation --graph-arn <arn>` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. That includes naming the administrator |
| Copy it to other Regions | Not supported by AWS: each Region has its own graph |

#### Argument coverage

Every argument of the four resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_detective_graph` | `tags` | `tags` plus the governance tags |
| `aws_detective_member` | `account_id` | The keys of `members` |
| | `email_address`, `message` | `members[*].email`, `.message` |
| | `disable_email_notification` | The opposite of `members[*].send_email` |
| | `graph_arn` | Set by the module |
| `aws_detective_organization_admin_account` | `account_id` | `delegated_admin_account_id` |
| `aws_detective_organization_configuration` | `auto_enable` | `auto_enable_new_accounts` |
| | `graph_arn` | Set by the module |
| All | `region` | Not an input: the provider's Region |

`aws_detective_invitation_accepter` is not covered: it runs in the invited account, which normally belongs to somebody
else. For your own accounts use an organization, which needs no invitation.

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Optional source packages, such as EKS audit logs | Console, or `aws detective update-datasource-packages` | EKS audit logs are on by default for a new graph |
| Integration with Security Lake | Console, with the CloudFormation template that AWS gives you | |

#### What Terraform does not show

- Accounts that `auto_enable_new_accounts` or the console added are not in the plan.
- Whether an invited account accepted is not checked. Look at "Account management" in the console.

### Security & Compliance Guardrails

- The administrator sees the activity of every member. Give access to that account to few people.
- Emails in `members` are stored in the state and are never an output.
- **It costs money.** AWS charges for the data it takes in, for every member, after a free trial of 30 days.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not possible: AWS encrypts the graph with its own key. There is no KMS input. |
| Deletion protection | Detective has no such switch. See [Lifecycle](#lifecycle-and-recreation). |
| Backup | Not supported. A new graph starts empty. |
| High availability | Detective is Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | None. Detective publishes no CloudWatch metric. It is for looking into findings; for a message use `alerts` of `security/security-hub`. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | Not public. |
| Secrets | None. |
| Cost | You pay for each GB of data. AWS keeps it for up to a year. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and Amazon Detective was on none of the AWS maintenance,
sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "detective" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "graph"
}
```

### Complete Production Example

The management account names the security account, and the security account runs the graph. The second member is outside
the organization. All IDs and addresses are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "management"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::111122223333:role/terraform"
  }
}

module "detective_admin" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"
  providers = { aws = aws.management }

  application = "security"
  environment = "prod"
  name        = "graph"

  enabled                    = false
  delegated_admin_account_id = "444455556666"
}

module "detective" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "graph"
  tags        = { Team = "security" }

  auto_enable_new_accounts = true

  members = {
    "777788889999" = { email = "orders@example.com" }

    "123456789012" = {
      email      = "partner@example.com"
      message    = "Please accept, so that we can investigate findings together."
      send_email = true
    }
  }

  depends_on = [module.detective_admin]
}
```

`depends_on` is needed here: AWS accepts organization members only after the administrator is named. Add
`detective.amazonaws.com` to `trusted_services` of the `organization` module.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `delegated_admin_account_id` | Account that manages Detective for the organization. Only in a call for the management account. | `string` | `null` | No |
| `enabled` | Creates the graph, which turns Detective on. | `bool` | `true` | No |
| `members` | Account ID to `{ email, message = null, send_email = true }`. AWS uses `message` and `send_email` only for invited accounts. At most 1,200. | `map(object({...}))` | `{}` | No |
| `auto_enable_new_accounts` | Adds accounts that join the organization later. `null` leaves the setting alone. | `bool` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `arn` | ARN of the graph, or null when `enabled` is false. An invited account needs it to accept. | No |

There is no `id` output: the graph has no other ID.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `enabled = false`, or destroying the module | **Deletes the graph and its history, up to a year of data.** It cannot be brought back. |
| Any field of a member | Replaces the member. Its data stops for a moment, and an invited account must accept again. |
| `delegated_admin_account_id` | Replaces the administrator |
| `auto_enable_new_accounts` back to `null` | No effect: AWS keeps the last value. Set `false` and apply first. |
| `application`, `environment`, `name`, `tags` | Only the tags, in place |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The administrator is refused | Organizations has another delegated administrator for Detective already | Use that account, or remove it there first |
| `Invalid for_each argument` | The IDs in `members` come from accounts created in the same apply | Create the accounts first, or write the IDs |
| A member has no data | It was invited and has not accepted, or its data volume is too high | Look at its status in the console |

### Sandbox test

`tests/sandbox` creates a real graph. How to run it: [module standard, file
07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account where Detective is off.** AWS returns an existing graph instead of a new one, and the test deletes it
  at the end.
- It works in any Region with Detective, and starts the free trial of the account.
- It does not test members or the administrator, which need more accounts.

## AWS References

- Accounts: https://docs.aws.amazon.com/detective/latest/userguide/accounts.html
- Organizations: https://docs.aws.amazon.com/detective/latest/userguide/accounts-orgs-transition.html
