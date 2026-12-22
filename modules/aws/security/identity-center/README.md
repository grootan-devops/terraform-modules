# AWS IAM Identity Center Module

Creates IAM Identity Center permission sets, keyed by name, with their managed, customer managed,
inline and permissions boundary policies, and assigns them to groups (or users) for AWS accounts.
It works in one existing Identity Center instance, in that instance's home Region. It does not
enable Identity Center, and it creates no user, group, IAM user, access key or IAM role.

### Architecture & Managed Resources

![security/identity-center architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

Owned resources (created and destroyed with the module):

| Resource | Key | Notes |
| --- | --- | --- |
| `aws_ssoadmin_permission_set` | `permission_sets` key (the set name) | Primary resource, in `permission_set.tf`. `name` is ForceNew. |
| `aws_ssoadmin_managed_policy_attachment` | `<set>/<policy ARN>` | Non-exclusive. `policy.tf`. |
| `aws_ssoadmin_customer_managed_policy_attachment` | `<set>/<policy name>` | Non-exclusive. The policy must exist with the same name and path in every account the set is assigned to. |
| `aws_ssoadmin_permission_set_inline_policy` | set key | One per set that has `inline_policy`. |
| `aws_ssoadmin_permissions_boundary_attachment` | set key | One per set that has `permissions_boundary`. |
| `aws_ssoadmin_account_assignment` | `account_assignments` key | `target_type` is always `AWS_ACCOUNT`. `account_assignment.tf`. |

Read, not owned:

| Object | How the module gets it |
| --- | --- |
| Identity Center instance | `instance_arn`, or `data.aws_ssoadmin_instances` in the provider's Region when `instance_arn` is null. The lookup must return exactly one instance. |
| Users and groups | Identity Store IDs in `account_assignments.principal_id`. No display-name lookup (spec OQ-3). |
| Permission sets from another stack | `existing_permission_set_arns`, keyed by the name assignments use. |
| Customer managed IAM policies and boundaries | Referenced by name and path; created in each target account by the caller. |
| Target accounts | 12-digit IDs in `account_assignments.account_id`, for example from `security/org/account`. |
| Roles in target accounts (`AWSReservedSSO_*`) | Created and managed by AWS when a set is provisioned. The module attaches nothing to them. |

Not managed, by design:

- The Identity Center instance and its identity source (account-level, once per organization).
- `aws_identitystore_user` and `aws_identitystore_group`: no users or groups ("no IAM users").
- `aws_ssoadmin_instance_access_control_attributes` (ABAC): an instance-wide setting that would
  overwrite another stack's attributes (spec OQ-4). Manage it in one stack only.
- The `_exclusive` policy attachment resources (spec OQ-1, see Design decisions).
- Applications, application assignments, trusted token issuers.

Provisioning: an assignment provisions its permission set to the account as a role. The
assignment depends on the set's policy attachments, so the role carries them from the start, and
on destroy the assignment is removed before its policies. When a set changes later, the AWS API
needs a `ProvisionPermissionSet` call to update the roles in accounts that already have the set.
The provider's permission set and attachment resources are expected to make that call after each
change. The sandbox test confirms this (spec OQ-9).

Region: Identity Center keeps permission sets in the instance's home Region. Run the module with a
provider in that Region. In any other Region the lookup finds no instance and fails at plan.

Organization placement: one module instance per account. Run it in the management account, or in
the delegated administrator account for Identity Center if the organization uses one. This module
does not manage delegation (spec OQ-5).

### Security & Compliance Guardrails

- **Encryption at rest (standard 03 section 3.3): not applicable.** None of the resources in this
  module has a KMS key argument in provider v6.75.0 (`aws_ssoadmin_permission_set`, the four
  attachment resources and `aws_ssoadmin_account_assignment`). Identity Center stores permission
  set data itself. The module therefore takes no `kms_key_arn` input, runs no inline key check, has
  no `kms_key_arn` output, and needs no key policy statements from the caller.
- **Secrets (standard 06): none in state.** Every value this module stores is configuration:
  names, ARNs, Identity Store IDs, account IDs, tags, and the inline policy JSON. Do not put a
  secret in `inline_policy`, `description`, `relay_state` or tags. They are stored in state as
  plain text.
- **Least privilege (standard 03 section 3.4).** The module creates no IAM role and writes no IAM
  policy of its own. Permission set policies are the caller's input. The module adds no guardrail
  (no SCP and no deny statements). Use `permissions_boundary` to cap a set.
- **Assign groups, not users.** `principal_type = "USER"` is accepted because some cases need it,
  but assign groups so that access follows group membership in the identity source.
- **Administrator sets.** Assign a set that carries `AdministratorAccess` (or similar) only to a
  named, small administrators group. The module creates no set by default.
- **Session duration.** Default `PT1H`, the shortest AWS allows. Every hour added lengthens access
  after a user is removed from a group, so raise it only where needed. AWS allows 1 to 12 hours.
- **Non-exclusive attachments.** Policies attached outside Terraform (console, another stack) stay
  attached and do not show as drift. Review sets in the console or with
  `aws sso-admin list-managed-policies-in-permission-set`.
- **Removing an assignment revokes access** in that account when the apply runs. Read the plan's
  destroy lines before you apply.
- **Public exposure, logging, encryption in transit (standard 08 section 8.3).** Identity Center
  has no public endpoint setting and no TLS setting. Sign-ins and changes are recorded in
  CloudTrail, which the account owner configures.
- AWS security guidance: <https://docs.aws.amazon.com/singlesignon/latest/userguide/security.html>
  and <https://docs.aws.amazon.com/singlesignon/latest/userguide/permissionsetsconcept.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

| Provider | Version |
| --- | --- |
| aws | >= 6.75.0 |

No `provider` block and no `region` variable: the calling stack configures the provider in the
Identity Center home Region (standard 06).

## Usage Examples

### Minimal Working Example

Five inputs: one read-only set assigned to one group in one account. The instance is looked up.

```hcl
module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "workforce"

  permission_sets = {
    ReadOnly = {
      managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    }
  }

  account_assignments = {
    engineers-readonly-workload = {
      permission_set_key = "ReadOnly"
      principal_type     = "GROUP"
      principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
      account_id         = "123456789012"
    }
  }
}
```

### Complete Production Example

An explicit instance ARN, an administrators set, a bounded developer set with customer managed and
inline policies, and an assignment of a set that another stack owns. See
[examples/complete](examples/complete/main.tf).

```hcl
module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/identity-center?ref=<version>"

  application  = "platform"
  environment  = "prod"
  name         = "workforce"
  instance_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef"
  tags         = { DataClassification = "internal" }

  permission_sets = {
    AdministratorAccess = {
      description         = "Full administration. Assigned to the platform administrators group only."
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }
    Developer = {
      description               = "Day-to-day engineering access, bounded."
      session_duration          = "PT4H"
      managed_policy_arns       = ["arn:aws:iam::aws:policy/PowerUserAccess"]
      customer_managed_policies = [{ name = "developer-extras", path = "/teams/" }]
      permissions_boundary = {
        customer_managed_policy = { name = "developer-boundary", path = "/boundaries/" }
      }
      inline_policy = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "ReadReleaseArtifacts"
          Effect   = "Allow"
          Action   = ["s3:GetObject"]
          Resource = "arn:aws:s3:::example-release-artifacts/*"
        }]
      })
      tags = { Team = "engineering" }
    }
  }

  existing_permission_set_arns = {
    Billing = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
  }

  account_assignments = {
    platform-admins-workload = {
      permission_set_key = "AdministratorAccess"
      principal_type     = "GROUP"
      principal_id       = "9067e1b0c2-3f2504e0-4f89-11d3-9a0c-0305e82c3301"
      account_id         = "123456789012"
    }
    engineers-developer-workload = {
      permission_set_key = "Developer"
      principal_type     = "GROUP"
      principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
      account_id         = "123456789012"
    }
    finance-billing-workload = {
      permission_set_key = "Billing"
      principal_type     = "GROUP"
      principal_id       = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"
      account_id         = "123456789012"
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label, rendered into `application-environment-name` and the `Application` tag. Lowercase letters, digits, single hyphens. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name of this module instance. Rendered into `application-environment-name` and used in each set's `Name` tag. Lowercase letters, digits, single hyphens. | `string` | **Required** | Yes |
| `tags` | Additional tags for every permission set. Governance tags are merged last. At most 42 caller keys plus the 4 governance tags. Keys 1 to 128 characters, values at most 256, ASCII letters, digits, space and `_ . : / = + - @` only, no `aws:` key prefix. | `map(string)` | `{}` | No |
| `instance_arn` | Identity Center instance ARN. When null, the module looks up the single instance in the provider's Region. | `string` | `null` | No |
| `permission_sets` | Permission sets keyed by name: `description` (1 to 700 characters), `session_duration` (default `PT1H`), `relay_state` (1 to 240 characters), `managed_policy_arns`, `customer_managed_policies` (`name`, `path` default `/`), `inline_policy`, `permissions_boundary` (exactly one of `managed_policy_arn` or `customer_managed_policy`), `tags`. | `map(object({...}))` | `{}` | No |
| `existing_permission_set_arns` | Permission sets this module does not create, keyed by the name assignments use. | `map(string)` | `{}` | No |
| `account_assignments` | Assignments keyed by a stable key: `permission_set_key`, `principal_type` (`GROUP` or `USER`), `principal_id`, `account_id`. | `map(object({...}))` | `{}` | No |

Plan-time validations (standard 08 section 8.9; each has a negative run in `tests/unit.tftest.hcl`):

| # | Input | Rule |
| --- | --- | --- |
| - | `application`, `name` | `^[a-z0-9]+(-[a-z0-9]+)*$` |
| - | `environment` | One of `dev`, `staging`, `prod` |
| - | `tags` | Caller keys plus the 4 governance keys: at most 46 |
| - | `tags` | Keys 1 to 128 characters, values at most 256 characters |
| - | `tags` | Keys and values match `^[-a-zA-Z0-9 _.:/=+@]*$` (no comma, no `#`) |
| - | `tags` | Keys do not start with `aws:` (any case) |
| V1 | `instance_arn` | When set, `^arn:aws(-[a-z]{1,5}){0,3}:sso:::instance/(sso)?ins-[a-zA-Z0-9-.]{16}$` (API reference pattern) |
| V2 | instance lookup | When `instance_arn` is null, exactly one instance (data source postcondition, names the count) |
| V3 | `permission_sets` keys | `^[A-Za-z0-9+=,.@_-]{1,32}$` (API: 1 to 32 characters of `[\w+=,.@-]`) |
| - | `description` | 1 to 700 characters when set (`CreatePermissionSet` `Description`) |
| - | `relay_state` | 1 to 240 characters when set (`CreatePermissionSet` `RelayState`) |
| V4 | `session_duration` | `^PT[1-9][0-9]*[HM]$` and between 1 and 12 hours (`PT1H` to `PT12H`, `PT60M` to `PT720M`) |
| V5 | `managed_policy_arns`, `permissions_boundary.managed_policy_arn` | `^arn:aws[a-z-]*:iam::(aws\|[0-9]{12}):policy/.+$` |
| V6 | `customer_managed_policies`, `permissions_boundary.customer_managed_policy` | Name `^[\w+=,.@-]{1,128}$`, unique within a set; path starts and ends with `/` |
| V7 | `inline_policy` | Valid JSON when set |
| V8 | `permissions_boundary` | Exactly one of `managed_policy_arn` or `customer_managed_policy` |
| - | `permission_sets.tags` | `tags`, the set's tags and the 4 governance tags: at most 46 per set |
| - | `permission_sets.tags` | Keys 1 to 128 characters, values at most 256 characters |
| - | `permission_sets.tags` | Keys and values match `^[-a-zA-Z0-9 _.:/=+@]*$` (no comma, no `#`) |
| - | `permission_sets.tags` | Keys do not start with `aws:` (any case) |
| - | `permission_sets` keys, `application`, `name` | Rendered `Name` tag `<application>-<environment>-<name>-<key>`: at most 256 characters and no comma (Identity Center tag value limits) |
| V9 | `principal_type` | `USER` or `GROUP` |
| V10 | `principal_id` | `^([0-9a-f]{10}-)?<GUID>$` (API reference pattern) |
| V11 | `account_id` | `^[0-9]{12}$` |
| V12 | `permission_set_key` | A key of `permission_sets` or `existing_permission_set_arns` |
| V13 | `existing_permission_set_arns` values | `^arn:aws(-[a-z]{1,5}){0,3}:sso:::permissionSet/(sso)?ins-[a-zA-Z0-9-.]{16}/ps-[a-zA-Z0-9-./]{16}$` |
| - | `existing_permission_set_arns` keys | Must not also be `permission_sets` keys |
| V14 | `account_assignments` | The tuple principal type, principal ID (case-insensitive), account and permission set is unique across keys |

The tag character set is the ASCII form of the Identity Center tag pattern
`[\p{L}\p{Z}\p{N}_.:/=+\-@]*`. AWS also accepts non-ASCII letters, numbers and separators; this
module rejects them at plan so that the check stays a plain ASCII regular expression.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `name` | Rendered governance name `application-environment-name`. | No |
| `instance_arn` | Identity Center instance ARN used: the input, or the instance found by the lookup. | No |
| `identity_store_id` | Identity store ID when the lookup ran; `null` when `instance_arn` was passed. | No |
| `permission_set_arns` | Map of permission set key to ARN, for sets this module creates. | No |
| `account_assignment_ids` | Map of assignment key to provider ID (comma-joined principal, type, target, target type, set ARN, instance ARN). | No |

There is no `id` or `arn` output and no `kms_key_arn` output (see Deviations).

## Defaults

The same in every environment (standard 02).

| Setting | Default | Source |
| --- | --- | --- |
| `permission_sets` | `{}`: no set is created | Spec section 3 |
| `account_assignments` | `{}`: no access is granted | Spec section 3 |
| `session_duration` | `PT1H` | Provider docs default; AWS minimum |
| `customer_managed_policies[*].path` | `/` | IAM default path |
| `permissions_boundary` | `null`: no boundary | Spec section 3 |
| Policy attachments | Non-exclusive | Spec OQ-1 |
| Recommended `principal_type` | `GROUP` | Spec section 3 |

## Baseline features that do not apply

| Standard | Status | Reason |
| --- | --- | --- |
| 03 section 3.1 Alarms | Not applicable | No CloudWatch metric is documented for these resources. Monitor sign-ins and changes through CloudTrail (spec OQ-10). There is no `alarms` input and no `alarm_arns` output. |
| 03 section 3.2 Backup | Exempt | AWS Backup does not support Identity Center. The recovery path is this module's configuration: re-apply recreates sets and assignments. |
| 03 section 3.3 KMS | Not applicable | No KMS argument on these resources (see Security). |
| 03 section 3.4 IAM role | Not applicable | The module creates no role, so it has no `permissions_boundary_arn` input or `role_arn` output. |
| 03 section 3.5 HA | Regional by design | Identity Center runs in its home Region with no AZ setting. AWS operates it. Recovery is re-apply. |
| 03 section 3.7 Logging | Not applicable | No log group. CloudTrail records Identity Center API calls and sign-ins. |

## Design decisions (spec open questions, recommended defaults taken)

The spec is DRAFT. Each open question below takes its recommended default; the owner records
acceptance in the spec.

| Spec OQ | Decision in this module |
| --- | --- |
| OQ-1 Exclusive attachments | Non-exclusive `*_attachment` resources. The `_exclusive` resources would remove policies added outside the module. |
| OQ-2 Permission set outputs | `permission_set_arns` map only. |
| OQ-3 Group name resolution | Principal IDs only. No `aws_identitystore_group` lookup. |
| OQ-4 ABAC attributes | Not managed in v1. |
| OQ-5 Delegated administration | Not managed. The module runs in whichever account holds the instance (management or delegated administrator). |
| OQ-6 Input patterns | Confirmed against the API reference (`CreatePermissionSet`, `CreateAccountAssignment`) and the user guide (session duration). Name: 1 to 32 characters of `[\w+=,.@-]`. Session duration: 1 to 12 hours. The ARN and principal ID patterns follow the API reference (see Deviations). |
| OQ-7 Output shape | Keyed maps plus `instance_arn` read back. No singleton `id` or `arn`. |
| OQ-8 Lookup Region | The lookup runs in the provider's Region. Run the module in the home Region. |
| OQ-9 Provisioning | Expected to be done by the provider after each change. To be confirmed by the sandbox test. |
| OQ-10 Alarms | None. |

## Ownership, lifecycle and caveats

- **Renaming a set recreates it.** `name` is ForceNew, so a new key destroys the set and its
  assignments and creates new ones. Users lose access between the two steps. Keep keys stable.
- **Changing an assignment recreates it.** Principal, account and permission set are ForceNew.
- **Principal IDs change when a group is recreated** in the identity source (for example after an
  IdP re-sync). The old assignment then points at a deleted group. Update `principal_id` after
  such a change.
- **Customer managed policies must exist in each target account** with the given name and path
  before the set is provisioned to that account. Otherwise provisioning fails at apply.
- **Permissions boundary changes** alter the effective permissions of every user of the set in
  every assigned account at the next provisioning.
- **Duplicate tuples.** Two assignment keys for the same principal, account and set fail at plan
  (V14). Two different `existing_permission_set_arns` keys with the same ARN are treated as one
  set.
- **IAM eventual consistency (standard 05).** This module creates no role or key policy. Not
  applicable.

Quotas a team can hit (not checked at plan, standard 08 section 8.9): permission sets per instance,
permission sets provisioned per account, AWS managed and customer managed policies per permission
set, inline policy size. See
<https://docs.aws.amazon.com/singlesignon/latest/userguide/limits.html>.

## Deviations from the standard

Recorded for the module owner. Each comes from the spec or from a correction made during
implementation.

| Standard | Deviation | Reason |
| --- | --- | --- |
| 04 (`id`, `arn` always) | No singleton `id` or `arn` output | The module owns many sets and assignments, not one object. Keyed maps instead (spec OQ-7). |
| 12 deterministic names | Permission set names are the `permission_sets` keys, not `application-environment-name` | Users choose a set by name in the access portal, and AWS limits names to 32 characters. The rendered name is used in each set's `Name` tag (`<rendered>-<key>`) and the `name` output. Long keys fail V3; they are not truncated. |
| 12 tags | Tags apply only to `aws_ssoadmin_permission_set` | No other resource here has a `tags` argument in provider v6.75.0. |
| Spec V1, V13 | ARN patterns follow the API reference, not the spec's `ssoins-[a-z0-9]+` form | The API also allows the `ins-` prefix and mixed-case 16-character IDs. |
| Spec V10 | `principal_id` also accepts a GUID prefixed by 10 hex characters and a hyphen | The API pattern allows this form. Built-in Identity Store IDs use it, and the spec's strict GUID would reject them. |
| Spec V4 | Adds the 1-hour minimum and 12-hour maximum | Confirmed in the user guide (spec OQ-6). `PT30M` and `PT13H` fail at plan. |
| Spec section 3 | Added validations: `existing_permission_set_arns` keys must not repeat `permission_sets` keys; tag count per set at most 46; tag key and value length, character set and `aws:` prefix on `tags` and `permission_sets.tags` | An overlapping key would make `permission_set_key` ambiguous. The tag limit is standard 12. The tag rules are the Identity Center `TagResource` limits, in ASCII form. |
| Spec V2 (unit test) | Not a variable validation: a postcondition on `data.aws_ssoadmin_instances` | The count is known only after the lookup. The negative runs override the data source with zero and two instances. |
| Spec B6, B8, B9 (unit test) | The test cannot assert that no `kms_key_arn` variable exists | Terraform 1.17.3 only warns about an undeclared run variable. The B6 run plans with no key input. B8 and B9 have no run. |

## References

- Provider `hashicorp/aws` v6.75.0 docs: `r/ssoadmin_permission_set`, `r/ssoadmin_managed_policy_attachment`,
  `r/ssoadmin_customer_managed_policy_attachment`, `r/ssoadmin_permission_set_inline_policy`,
  `r/ssoadmin_permissions_boundary_attachment`, `r/ssoadmin_account_assignment`, `d/ssoadmin_instances`.
- API reference: <https://docs.aws.amazon.com/singlesignon/latest/APIReference/API_CreatePermissionSet.html>,
  <https://docs.aws.amazon.com/singlesignon/latest/APIReference/API_CreateAccountAssignment.html>.
- Session duration: <https://docs.aws.amazon.com/singlesignon/latest/userguide/howtosessionduration.html>.
- Quotas: <https://docs.aws.amazon.com/singlesignon/latest/userguide/limits.html>.
- Well-Architected security pillar, identity management:
  <https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/identity-management.html>.
