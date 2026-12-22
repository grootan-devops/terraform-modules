# AWS Organizations Service Control Policy Module

Creates one service control policy (SCP) in AWS Organizations and attaches it to the targets the caller names. Run it in the management account, or in a delegated administrator account where Organizations allows it.

The module creates the policy and its attachments only. It adds no guardrail statements, does not detach `FullAWSAccess`, and never attaches to the root unless the caller passes the root ID as a target.

### Architecture & Managed Resources

- `aws_organizations_policy` (type `SERVICE_CONTROL_POLICY`): one policy, named `<application>-<environment>-<name>`, with the four governance tags.
- `aws_organizations_policy_attachment`: one per entry in `targets`, keyed by the target name.

Owned: the policy and its attachments. Referenced: the root, OU and account IDs passed as `targets`.

### Security & Compliance Guardrails

- **No KMS key.** Organizations policies have no encryption-at-rest setting and do not accept a customer managed key. The module takes no `kms_key_arn` and creates no key.
- **No default guardrails.** The module adds no statements. Every statement is a caller input, keyed by Sid.
- **Allow refusal.** An `Allow` statement with `Action "*"` and `Resource "*"` fails at plan time.
- **FullAWSAccess.** AWS attaches `FullAWSAccess` to the root and to new OUs. This module does not detach it. A Deny statement only restricts while an Allow path remains. Remove `FullAWSAccess` only with a separate plan.
- **Deny of everything.** A Deny statement with `Action "*"` and no conditions blocks the whole target, including the management account's own roles when the target includes it. The module does not block this input; review it before apply.
- **Size.** The rendered policy must be at most 5,120 characters (checked at plan time).

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
|------|---------|
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

Both examples pin the module with `?ref=<version>`. Replace `<version>` with a released tag.

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It attaches one SCP to an OU and one account, and denies leaving the organization, flow log deletion, and use of regions outside an allow list (global services are excluded with `not_actions`).

## Inputs Specification

<!-- Generated from variables.tf -->

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| application | Application name. First part of the policy name and the Application tag. | `string` | **Required** | Yes |
| environment | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| name | Policy name part. At most 128 characters rendered. | `string` | **Required** | Yes |
| description | Policy description (at most 512 characters). | `string` | `null` | No |
| tags | Caller tags. At most 46 keys with the governance tags. | `map(string)` | `{}` | No |
| targets | Attachment targets keyed by name: root, OU or account ID. | `map(string)` | `{}` | No |
| statements | SCP statements keyed by Sid. See the variable description. | `map(object({...}))` | **Required** | Yes |

Statement fields: `effect` (`Deny` default, or `Allow`), `actions` or `not_actions` (exactly one), `resources` or `not_resources` (at most one; default `*`), `conditions` (`map(map(any))`).

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
|------|-------------|:---------:|
| policy_id | SCP ID (`p-xxxxxxxx`). | No |
| policy_arn | SCP ARN. | No |
| attachment_ids | Map of target name to attachment ID. | No |

## Plan-time Validation

- Name length and characters; environment values; description length; tag count and `aws:` prefix.
- Target IDs match the root, OU or account pattern.
- Each statement sets exactly one of `actions` or `not_actions`, non-empty; at most one of `resources` or `not_resources`.
- At least one statement; Sid keys are letters and digits.
- An `Allow` statement with `Action "*"` and `Resource "*"` is refused.
- The rendered policy is at most 5,120 characters (precondition on the policy).

## Quotas and Limits

- SCP size: 5,120 characters per policy.
- SCPs per organization and per target: see the AWS Organizations quota page. The module does not check these.
- Policy document size is checked from the inputs at plan time; AWS also enforces it at apply.

## Lifecycle and Known Caveats

- Changing `name` replaces the policy and its attachments. Changing `targets` adds or removes attachments only.
- Removing a statement changes the policy in place. Removing a target detaches the policy from it.
- Organizations policies are global. The `aws` provider region has no effect on them.
- The module does not manage `FullAWSAccess` (see Security above).

## References

- AWS Organizations, Service control policies: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html
- Terraform `aws_organizations_policy`: https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy
