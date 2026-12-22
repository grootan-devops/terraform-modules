# AWS Detective Module

Turns on Amazon Detective for one account and Region by creating its behavior graph, invites member
accounts to the graph, accepts an invitation on the member side, and sets up the Detective
organization (administrator designation, automatic enrollment of new accounts). Each object is
opt-in; with only the three required inputs the module plans nothing. One instance runs in one
account and one Region.

![security/detective architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

### Architecture & Managed Resources

| Resource | Owned or referenced | Created when | Account the instance runs in |
| --- | --- | --- | --- |
| `aws_detective_graph` (primary) | Owned | `graph.create = true` (default `false`) | Graph administrator |
| Existing behavior graph | Referenced by `graph_arn` | Never created | Graph administrator |
| `aws_detective_member` | Owned, one per key of `members` | `members` is not empty (needs a graph) | Graph administrator |
| `aws_detective_organization_configuration` | Owned | `organization.auto_enable` is `true` or `false` (needs a graph) | Detective administrator of the organization |
| `aws_detective_organization_admin_account` | Owned | `organization.admin_account_id` is set | Organization management account |
| `aws_detective_invitation_accepter` | Owned | `invitation.accept = true` | Invited member account |
| Findings, investigations, data source packages, GuardDuty, CloudTrail | Out of scope | Never created here | |

The graph ARN used by members and the organization configuration is the created graph's ARN, or
`graph_arn` when `graph.create = false`. Setting both is rejected at plan.

#### Organization placement

One module instance per account and Region (no provider alias, standard 06):

1. Management account instance: `organization.admin_account_id`. AWS creates the organization
   behavior graph in that account at designation, or turns its existing graph into the
   organization graph.
2. Detective administrator instance: `graph.create = true` (the Detective `CreateGraph` API returns
   the existing graph for the same administrator) or `graph_arn`, plus `organization.auto_enable`
   and `members` for accounts outside the organization.
3. Invited member instance, in the same Region: `invitation = { accept = true, graph_arn = ... }`,
   with `graph_arn` taken from the administrator instance's `graph_arn` output.

Organization accounts in the organization graph are enabled by `CreateMembers` without an
invitation, so they need no instance of type 3. `examples/complete` shows all three types.

#### Baseline features (standard 03)

| Feature | Status in this module |
| --- | --- |
| Alarms (3.1) | None. No `alarms` input. The provider docs describe no CloudWatch metric for these resources and none was verified for Detective. Membership state is in the `member_statuses` output and in CloudTrail. |
| Backup and recovery (3.2) | Exempt. AWS Backup does not support Detective. A deleted graph and its data cannot be restored; the only control is not deleting it. |
| KMS (3.3) | Not applicable. No resource in the family has a KMS argument (provider docs checked for the graph, member, invitation accepter, organization admin account and organization configuration). No `kms_key_arn` input or output, and no key policy statements are needed. Detective stores graph data with AWS owned encryption, which the module cannot change. |
| IAM (3.4) | No role is created. Detective uses its service-linked role, which AWS manages. `permissions_boundary_arn` does not apply. |
| High availability (3.5) | Regional service with no AZ setting. The HA control is one instance per Region. No `ha` input. |
| Logging (3.7) | No log group. Detective API calls are recorded by the caller's CloudTrail. |

### Security & Compliance Guardrails

- **Cost.** A graph and automatic enrollment of new accounts have ongoing cost after the free
  trial. `graph.create` defaults to `false` and `organization.auto_enable` to `null` (not managed).
- **Deleting a graph deletes its data.** Disabling Detective deletes the behavior graph and its
  data, which cannot be restored (Detective User Guide, Disabling Amazon Detective). Detective
  keeps up to a year of historical event data. Setting `graph.create = false` or destroying the
  instance deletes the graph.
- **Auto-enable is not reset on destroy.** The provider's delete for
  `aws_detective_organization_configuration` is a no-op. Set `organization.auto_enable = false`
  and apply before setting it back to `null` or destroying the instance. Auto-enable applies to
  accounts added to the organization later; existing accounts are not enabled by it.
- **Invitation email.** An invitation emails the member's root user unless
  `disable_email_notification = true`. The default is `false`; the caller decides.
- **Email addresses in state.** `email_address` is required by the provider and is stored in the
  caller's Terraform state. It is personal data, not a secret under standard 06. The module
  outputs no email address.
- **Invite only accounts you oversee, and validate invitations** on the member side by the
  administrator account ID in `invitation.graph_arn` (Detective security best practices).
- **No guardrails.** The module writes no SCP, RCP or deny policy.

Plan-time checks (standard 08 section 8.9), each with a negative unit test:

| # | Input | Rule |
| --- | --- | --- |
| | `environment` | `dev`, `staging` or `prod` |
| | `name` | The rendered name (the `Name` tag value) is at most 256 characters |
| | `tags` | With the four mandatory tags, at most 46 module tags |
| V1 | `members` keys | 12-digit account IDs |
| V2 | `members.email_address` | Non-empty, `^[^@\s]+@[^@\s]+\.[^@\s]+$`, at most 64 characters (Detective `Account` API) |
| | `members.message` | 1 to 1000 characters when set (Detective `CreateMembers` API) |
| V3 | `graph_arn` | `^arn:aws[a-z-]{0,10}:detective:[a-z0-9-]{2,20}:[0-9]{12}:graph:[a-f0-9]{32}$` (Detective API `GraphArn` pattern) |
| V4 | `invitation.graph_arn` | Same pattern as V3 |
| V5 | `members` | Non-empty `members` needs `graph.create = true` or `graph_arn` |
| V6 | `invitation.accept` | `true` needs `invitation.graph_arn` |
| V7 | `organization.admin_account_id` | 12 digits when set |
| V8 | `organization.auto_enable` | `true` or `false` needs `graph.create = true` or `graph_arn` |
| V9 | `graph.create`, `graph_arn` | Not both set |

Security best practices: <https://docs.aws.amazon.com/detective/latest/userguide/security-best-practices.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (validated against 6.75.0) |

No `provider` block and no `region` variable: the calling stack configures the provider and its
Region (standard 06).

## Usage Examples

### Minimal Working Example

```hcl
module "detective" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "dev"
  name        = "detective"
  graph       = { create = true }
}
```

### Complete Production Example

Three instances (management account, Detective administrator, invited account); see
`examples/complete/main.tf` for the providers and variables.

```hcl
module "detective_management" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  providers = {
    aws = aws.management
  }

  application = "security"
  environment = "prod"
  name        = "detective-org"

  organization = {
    admin_account_id = data.aws_caller_identity.admin.account_id
  }
}

module "detective_admin" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "detective"

  graph = { create = true }

  organization = { auto_enable = true }

  members = {
    (var.partner_account_id) = {
      email_address = var.partner_root_email
      message       = "Invitation to the central security behavior graph."
    }
  }

  tags = {
    DataClassification = "confidential"
  }

  depends_on = [module.detective_management]
}

module "detective_partner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  providers = {
    aws = aws.partner
  }

  application = "security"
  environment = "prod"
  name        = "detective-member"

  invitation = {
    accept    = true
    graph_arn = module.detective_admin.graph_arn
  }

  depends_on = [module.detective_admin]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label. First part of the rendered name and the `Application` tag. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Instance name. Last part of the rendered name, used as the graph's `Name` tag. | `string` | **Required** | Yes |
| `tags` | Caller tags for the graph. Mandatory tags merge last and win. | `map(string)` | `{}` | No |
| `graph` | `create` (default `false`): create the behavior graph in this account and Region. | `object({...})` | `{}` | No |
| `graph_arn` | Existing graph this account administers, used when `graph.create = false`. | `string` | `null` | No |
| `members` | Accounts to invite, keyed by 12-digit account ID: `email_address` (required), `message`, `disable_email_notification` (default `false`). | `map(object({...}))` | `{}` | No |
| `invitation` | Member side: `accept` (default `false`), `graph_arn` of the inviting graph. | `object({...})` | `{}` | No |
| `organization` | `admin_account_id` (management account instance); `auto_enable` (`null` not managed, `true` or `false` sets it; administrator instance). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ARN of the graph this instance created. `null` when `graph.create = false`. | No |
| `arn` | ARN of the graph this instance created. `null` when `graph.create = false`. | No |
| `name` | Rendered name `<application>-<environment>-<name>`. | No |
| `graph_arn` | Graph this instance administers: created, or the `graph_arn` input. `null` when neither. | No |
| `member_statuses` | Map of member account ID to membership status. `{}` when there are no members. | No |
| `organization_admin_account_id` | Designated Detective administrator account. `null` when not set. | No |
| `organization_auto_enable` | Managed auto-enable value. `null` when `organization.auto_enable` is `null`. | No |
| `invitation_accepted` | `true` when this instance accepts an invitation. | No |

Deviation from standard 04 (spec OQ-7, recommended default taken): `id` and `arn` are the created
graph's ARN and `null` when the instance creates no graph. There is no `kms_key_arn`,
`alarm_arns`, `role_arn`, `endpoint` or `backup_plan_arn`, because the module takes no key and
creates no alarm, role, endpoint or backup plan.

## Open-question defaults taken

The spec (`docs/superpowers/specs/aws/security-detective.md`, section 8) left these open. The
module uses the recommended default; the owner confirms or changes them.

| OQ | Default used |
| --- | --- |
| 1 | Membership is an explicit `members` map keyed by account ID, with organization auto-enable as an opt-in input. The plan's "Open Question 1" text was not located. |
| 2 | One instance per Region; no provider alias. |
| 3 | Auto-enable is opt-in and documented as applying to accounts added after enablement (confirmed by the Detective User Guide page on enabling new organization accounts). The organization transition is checked in `tests/sandbox/organization.tftest.hcl`. |
| 4 | Email addresses are stored in state (the provider requires them); the module outputs none. |
| 5 | Graph ARN pattern taken from the Detective API reference (`CreateGraph` and `CreateMembers`, `GraphArn`): 32 lowercase hexadecimal characters after `graph:`. |
| 6 | Deleting a graph deletes its data, which cannot be restored; Detective keeps up to a year of historical data (Detective User Guide). |
| 7 | `id` and `arn` are the created graph's ARN (`null` otherwise); `member_statuses` is a keyed map. |
| 8 | No alarms. |

## Failure modes and quotas

| Failure | What happens | Operator action |
| --- | --- | --- |
| A second graph in the same account and Region | `CreateGraph` returns the existing graph; an account administers one graph per Region | Use one instance per account and Region. |
| Members or auto-enable outside the graph's administrator | Apply fails | Run them in the administrator instance. |
| Invitation accepted in another Region | Apply fails; a graph is per Region | Run the member instance in the graph's Region. |
| Email address does not match the member account's root user | Member status reads `VERIFICATION_FAILED` in `member_statuses` | Correct the email (the member is replaced and invited again). |
| Graph data volume over the limit | No new members (10 TB per day), ingest stops (15 TB per day) | Contact AWS Support (quota page). |

Quotas (<https://docs.aws.amazon.com/detective/latest/userguide/regions-limitations.html>, not
adjustable): 1,200 member accounts per graph; 9 TB per day volume warning, 10 TB per day no new
members, 15 TB per day ingest stops. Not checked at plan (standard 08 section 8.9).

## References

- Provider docs `hashicorp/terraform-provider-aws` v6.75.0: `r/detective_graph`,
  `r/detective_member`, `r/detective_invitation_accepter`,
  `r/detective_organization_admin_account`, `r/detective_organization_configuration`; provider
  schema checked with `terraform providers schema -json` at 6.75.0, and the provider source for
  replacement and delete behaviour.
- Detective `CreateGraph` API: <https://docs.aws.amazon.com/detective/latest/APIReference/API_CreateGraph.html>
- Detective `CreateMembers` API: <https://docs.aws.amazon.com/detective/latest/APIReference/API_CreateMembers.html>
- Detective `Account` data type: <https://docs.aws.amazon.com/detective/latest/APIReference/API_Account.html>
- Organizations and the organization graph: <https://docs.aws.amazon.com/detective/latest/userguide/accounts-orgs-transition.html>
- Enabling new organization accounts: <https://docs.aws.amazon.com/detective/latest/userguide/accounts-orgs-members-autoenable.html>
- Source data and history: <https://docs.aws.amazon.com/detective/latest/userguide/detective-source-data-about.html>
- Disabling Detective: <https://docs.aws.amazon.com/detective/latest/userguide/detective-disabling.html>
- Quotas: <https://docs.aws.amazon.com/detective/latest/userguide/regions-limitations.html>
- Security best practices: <https://docs.aws.amazon.com/detective/latest/userguide/security-best-practices.html>
