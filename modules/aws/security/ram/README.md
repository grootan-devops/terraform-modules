# AWS Resource Access Manager Module

Shares resources this account owns with other accounts, an AWS Organizations organization or
organizational units through AWS Resource Access Manager (RAM). In the organization's management
account it can turn on RAM sharing with AWS Organizations, and in a receiving account it accepts
resource share invitations. Run one module instance per account; the resources being shared are
owned by their own modules and passed in as ARNs.

### Architecture & Managed Resources

![security/ram architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11).

| Resource | Owned | Created when | Key / name |
| --- | --- | --- | --- |
| `aws_ram_resource_share` | Yes | One per `shares` key | Name `<application>-<environment>-<name>-<key>` |
| `aws_ram_resource_association` | Yes | One per share and resource ARN | `<share key>/<resource ARN>` |
| `aws_ram_principal_association` | Yes | One per share and principal | `<share key>/<principal>` |
| `aws_ram_sharing_with_organization` | Yes | `organization.enable_sharing = true` (default `false`) | Account-wide singleton |
| `aws_ram_resource_share_accepter` | Yes | One per `invitations` key | Invitation key |
| Shared resources (subnets, transit gateways, Resolver rules, license configurations) | No | Their owner modules | Passed as `shares.resource_arns` |

Not used: `aws_ram_resource_share_associations_exclusive` (it removes every association not in its
list, including associations other stacks made), `aws_ram_permission` (customer managed
permissions are created elsewhere and passed in `permission_arns`). There is no RAM delegated
administrator resource in provider 6.75.0.

Design record (standard 08 sections 8.1 to 8.7, standard 09 section 8a.0):

- **Account boundary.** One instance per account. The management account instance sets
  `organization.enable_sharing`. The owning account instance sets `shares`. A receiving account
  instance sets `invitations`. Nothing stops one instance setting more than one of these when the
  roles fall on the same account.
- **Organization sharing and invitations** (provider `aws_ram_principal_association` docs). With
  RAM sharing with AWS Organizations on, account, organization and OU principals inside the
  organization get the share without an invitation. Accounts outside the organization get an
  invitation that the receiving account accepts (`invitations`). With it off, organization and OU
  principals cannot be used, and every account principal gets an invitation. Source:
  [Sharing your AWS resources](https://docs.aws.amazon.com/ram/latest/userguide/getting-started-sharing.html).
- **Integrations.** Producers of `resource_arns`: `network/vpc` subnets, `network/transit-gateway`,
  `network/route53/resolver` rules, `management/license-manager` license configurations. OU
  principals will come from `security/org/ou` once that module exists; until then they are
  strings. No consumer in this repository reads this module's outputs. Shareable resource types:
  [Shareable AWS resources](https://docs.aws.amazon.com/ram/latest/userguide/shareable.html).
- **Alarms (standard 03 section 3.1): not applicable.** The provider docs for the RAM resources
  list no metric and RAM publishes none for shares. Sharing changes are visible in CloudTrail,
  which is the account owner's concern. There is no `alarms` object and no `alarm_arns` output.
- **High availability (standard 03 section 3.5).** RAM is a regional service with no AZ setting;
  there is no `ha` input. Shares are per Region: share a resource in each Region it lives in.
- **Backup and recovery (standard 03 section 3.2).** Exempt: shares hold no data and AWS Backup
  does not support them. Recovery is re-applying the module.
- **Resilience and failure modes.**

  | Failure | Effect | What to do |
  | --- | --- | --- |
  | Organization or OU principal while organization sharing is off | Principal association fails at apply | Enable sharing in the management account first |
  | `organization.enable_sharing = true` in a member account | Apply fails (AWS allows it only from the management account) | Set it only in the management account instance |
  | Account outside the organization with `allow_external_principals = false` | RAM rejects the association at apply; the module cannot check membership at plan | Set `allow_external_principals = true` on that share only |
  | Invitation not accepted | Receiver has no access; the invitation expires | Accept it with `invitations` in the receiving account |
  | Share deleted or a principal removed | Every consumer of that share loses access at once | Review the destroy in the plan; move consumers first |
  | Principal sees the share late | Organization and OU shares can take a short time to reach accounts | Retry in the consumer stack |
  | `resource_arns` or `principals` unknown at plan | Plan fails: they are `for_each` keys | Create the resource in an earlier apply or stack, then share it |

- **Quotas.** Resource shares per account, principals and resources per share, and pending
  invitations are account quotas; the module does not check them. See
  [AWS RAM service quotas](https://docs.aws.amazon.com/ram/latest/userguide/ram-limits.html).
- **Region.** The calling stack's provider sets the Region. The per-resource `region` argument is
  not exposed (standard 06).
- **Provider.** Designed and validated against `hashicorp/aws` 6.75.0 with Terraform 1.17.3
  (argument names and types checked with `terraform providers schema -json`).

### Security & Compliance Guardrails

- **External principals are off by default.** `allow_external_principals` is `false` on every
  share and is an explicit per-share opt-in. With `false`, RAM accepts only principals in the
  caller's organization; the module cannot verify membership at plan time, so RAM enforces it at
  apply (spec OQ-1).
- **Principals are restricted.** Only 12-digit account IDs, the organization ARN and OU ARNs are
  accepted (V3). IAM roles, IAM users and service principals are rejected; for cross-account role
  access use `trusted_principals` in `security/iam/role`, not RAM.
- **IAM resources are not shareable here.** Resource ARNs with the `iam` service fail V2.
- **Organization sharing is account-wide.** `organization.enable_sharing` defaults to `false`. When
  on, in-organization principals get access without an invitation.
- **Retain on leave is off.** `retain_sharing_on_account_leave_organization` defaults to `false`,
  so an account that leaves the organization loses access.
- **Permissions.** With empty `permission_arns`, RAM attaches the default permission for each
  resource type. List a narrower AWS managed or customer managed permission where the default is
  too broad; one permission per resource type per share.
- **KMS (standard 03 section 3.3): not applicable.** RAM resources have no encryption argument, so
  the module takes no `kms_key_arn`, runs no inline key check and has no `kms_key_arn` output. A
  shared resource that is encrypted (for example a KMS-encrypted snapshot) needs its key policy to
  allow the consumers; that is the resource owner's key policy, outside this module.
- **IAM (standard 03 section 3.4).** No role or policy is created; RAM uses AWS-managed
  service-linked roles. `permissions_boundary_arn` does not apply.
- **Secrets (standard 06).** The module takes and stores no secret.
- **Tags (standard 12).** Each share carries `Application`, `Environment`, `Name` (the share name)
  and `ManagedBy`, merged over the module `tags` and the share's own `tags`; neither can override
  them. Associations, the organization switch and the accepter have no `tags` argument. At most 46
  tags per share, checked at plan.
- **Security reference.** [Security in AWS RAM](https://docs.aws.amazon.com/ram/latest/userguide/security.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| hashicorp/aws | `>= 6.75.0` |

No provider block and no `configuration_aliases`; pass a different provider per account with
`providers = { aws = aws.<account> }`. Validated with Terraform 1.17.3 and `hashicorp/aws` 6.75.0.

## Usage Examples

### Minimal Working Example

Four inputs: the identity and one share. The full example is in `examples/minimal`.

```hcl
module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "network"
  environment = "dev"
  name        = "shared"

  shares = {
    subnets = {
      resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
      principals    = ["222222222222"]
    }
  }
}
```

### Complete Production Example

Three accounts, three instances: the management account turns on organization sharing, the
network account shares subnets with an OU and a Resolver rule with an external partner, and the
partner account accepts the invitation. The full example is in `examples/complete`.

```hcl
module "ram_management" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.management }

  application  = "org"
  environment  = "prod"
  name         = "ram"
  organization = { enable_sharing = true }
}

module "ram_network" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.network }

  application = "network"
  environment = "prod"
  name        = "shared"
  tags        = { Team = "platform-network" }

  shares = {
    subnets = {
      resource_arns = [
        "arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0",
        "arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0fedcba9876543210",
      ]
      principals      = ["arn:aws:organizations::999999999999:ou/o-a1b2c3d4e5/ou-ab12-cdef3456"]
      permission_arns = ["arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
    }
    partner-dns = {
      allow_external_principals = true
      resource_arns             = ["arn:aws:route53resolver:eu-west-1:111111111111:resolver-rule/rslvr-rr-0123456789abcdef0"]
      principals                = ["333333333333"]
    }
  }

  depends_on = [module.ram_management]
}

module "ram_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "dns"

  invitations = {
    network-dns = { share_arn = module.ram_network.share_arns["partner-dns"] }
  }

  depends_on = [module.ram_network]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of every rendered name and the `Application` tag. 1 to 32 lowercase letters, digits or hyphens. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the rendered name and prefix of every share name. 1 to 64 lowercase letters, digits or hyphens. | `string` | **Required** | Yes |
| `shares` | Resource shares keyed by share key: `allow_external_principals` (default `false`), `permission_arns` (default `[]`), `retain_sharing_on_account_leave_organization` (default `false`), `resource_arns` (required), `principals` (required), `tags` (default `{}`). | `map(object({...}))` | `{}` | No |
| `organization` | `enable_sharing` (default `false`): turn on RAM sharing with AWS Organizations. Management account only. | `object({...})` | `{}` | No |
| `invitations` | Invitations to accept, keyed by a stable key: `share_arn` (required). | `map(object({...}))` | `{}` | No |
| `tags` | Caller tags for every share. Mandatory tags win. | `map(string)` | `{}` | No |

### Plan-time validations

Each has a negative `run` in `tests/unit.tftest.hcl` (standard 08 section 8.9).

| # | Input | Rule |
| --- | --- | --- |
| - | `application`, `name` | Lowercase letters, digits, hyphens; 1 to 32 and 1 to 64 characters; no leading or trailing hyphen |
| - | `environment` | `dev`, `staging` or `prod` |
| - | `tags` | Module tags plus the four mandatory tags at most 46 keys |
| - | `shares[*].tags` | Module tags, share tags and the four mandatory tags at most 46 keys per share |
| V1 | `shares` keys | `^[A-Za-z0-9._-]{1,128}$`; share name `<application>-<environment>-<name>-<key>` at most 128 characters |
| V2 | `shares.resource_arns` | Non-empty; each an ARN; no `iam` ARN |
| V3 | `shares.principals` | Non-empty; each a 12-digit account ID, an organization ARN or an OU ARN (`ou-<root>-<id>`) |
| V4 | `shares.permission_arns` | Each an AWS managed (`arn:<partition>:ram::aws:permission/...`) or customer managed (`arn:<partition>:ram:<region>:<account>:permission/...`) RAM permission ARN |
| V5 | `shares.allow_external_principals` | Not checkable at plan (membership); RAM enforces it at apply |
| V6 | `invitations.share_arn` | `arn:<partition>:ram:<region>:<account>:resource-share/...` |
| V7 | `shares` keys unique | Map keys, enforced by Terraform |
| V8 | `organization.enable_sharing` | Not checkable at plan (management account); AWS rejects it at apply in a member account |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `name` | `<application>-<environment>-<name>`; prefix of every share name | No |
| `share_arns` | Map of share key to resource share ARN; `{}` when no shares | No |
| `share_ids` | Map of share key to resource share ID (the provider sets it to the ARN); `{}` when no shares | No |
| `organization_sharing_enabled` | `true` when this instance manages RAM sharing with AWS Organizations | No |
| `invitation_resource_share_arns` | Map of invitation key to the accepted share ARN; `{}` when no invitations | No |

Not exported: `id` and `arn` (no single primary resource; see Defaults and decisions, OQ-5),
`kms_key_arn` (no encryption), `role_arn` (no role), `alarm_arns` (no alarms), `endpoint` and
`backup_plan_arn` (none).

## Defaults and decisions

Every default is the same in every environment (standard 02).

| Setting | Default | Reason |
| --- | --- | --- |
| `shares` | `{}` | Nothing is shared unless listed |
| `shares.allow_external_principals` | `false` | External principals are an explicit per-share opt-in. The RAM API default is `true`; the module always sets the value |
| `shares.retain_sharing_on_account_leave_organization` | `false` | Access ends when an account leaves the organization |
| `shares.permission_arns` | `[]` | RAM's default permission per resource type |
| `organization.enable_sharing` | `false` | Account-wide setting; management account only |
| `invitations` | `{}` | |

Spec open questions, recommended defaults taken:

- **OQ-1 membership check:** not possible at plan; RAM enforces `allow_external_principals = false`
  at apply.
- **OQ-2 management-account check:** documented, no plan-time account lookup. Confirm in sandbox
  (`tests/sandbox/organization.tftest.hcl`).
- **OQ-3 role and user principals:** rejected (V3).
- **OQ-4 customer managed permissions:** not created; `permission_arns` takes existing ARNs.
- **OQ-5 output shape:** `share_arns` and `share_ids` maps; no `id` or `arn`. This is a recorded
  deviation from standard 04.
- **OQ-6 alarms:** none.
- **OQ-7 wave placement:** plan row 6.1 governs; this is the single RAM module.
- **OQ-8 sandbox checks:** written in `tests/sandbox/`, not run: organization sharing from the
  management account, an OU share, an external share accepted by a second account, deletion.

## Ownership and lifecycle

- Associations are non-exclusive: an association added outside this module stays in place and is
  not shown in the plan, so a share's real resource and principal sets can be larger than the
  code.
- Renaming a `shares` key changes the resource address, so the share and all its associations are
  destroyed and created again; consumers lose access in between. Changing `application`,
  `environment` or `name` changes the share name; RAM's `UpdateResourceShare` accepts a new name,
  so read the plan to see whether the provider updates it in place or replaces it.
- Removing a resource ARN or principal from a share removes only that association.
- Disabling `organization.enable_sharing` destroys `aws_ram_sharing_with_organization`; whether the
  provider's delete turns organization sharing off for the whole organization is to be confirmed
  in the sandbox (OQ-8). Treat it as an organization-wide change.
- Destroying an accepter in a receiving account leaves the share; the receiver loses access only
  when the sharer removes the principal.

## Known caveats

- OU ARNs must use the Organizations OU ID form `ou-<root id>-<ou id>`
  (`ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}`).
- `resource_arns` and `principals` must be known at plan time.
