# AWS Organizations Backup Policy Module

Creates one backup policy in AWS Organizations and attaches it to the targets the caller names. A backup policy defines backup plans, their rules and the resources they select by tag, which AWS Backup then applies in the member accounts.

The module creates the policy and its attachments only. It creates no backup vault and no IAM role, and it does not manage account-wide backup settings.

### Architecture & Managed Resources

- `aws_organizations_policy` (type `BACKUP_POLICY`): one policy, named `<application>-<environment>-<name>`, with the four governance tags. Its content is the plans, rules and tag selections from `plans`.
- `aws_organizations_policy_attachment`: one per entry in `targets`, keyed by the target name.

Owned: the policy and its attachments. Referenced: the backup vaults (by name, in each member account), the IAM service role (by name, through the `$account` placeholder), and the target IDs.

### Security & Compliance Guardrails

- **No KMS key.** Backup policies do not encrypt anything themselves. Encryption of recovery points is set on the vault in each member account, which this module does not own. The module takes no `kms_key_arn` and creates no key.
- **Vaults are referenced, not created.** A plan's rule names a vault that must already exist in every member account. Missing vaults cause backup jobs to fail in those accounts.
- **Excluded account-wide settings.** Vault lock, backup vault policies, advanced backup settings (for example Windows VSS) and any setting that applies to every plan in the account are not in this module.
- **Lifecycle checks.** Cold storage needs at least 90 days, and delete-after must be at least 90 days after the cold transition. Checked at plan time.
- **Retention is an input with a default.** `delete_after_days` defaults to 35 days, and there is no default cold transition.

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
|------|---------|
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

Both examples pin the module with `?ref=<version>`. Replace `<version>` with a released tag.

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). One daily rule for resources tagged `backup = daily`.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). Daily and weekly rules with cold storage, two regions, and a shared vault name.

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
| plans | Backup plans keyed by name: regions, backup_role_name, rules and tag_selections. | `map(object({...}))` | **Required** | Yes |

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
|------|-------------|:---------:|
| policy_id | Backup policy ID (`p-xxxxxxxx`). | No |
| policy_arn | Backup policy ARN. | No |
| attachment_ids | Map of target name to attachment ID. | No |

## Plan-time Validation

- Name length and characters; environment values; description length; tag count and `aws:` prefix.
- Target IDs match the root, OU or account pattern.
- Plans: at least one; each has a region list, a backup role name, at least one rule and at least one tag selection.
- Rules: schedule is `cron(...)` or `rate(...)`; vault name pattern; start window at least 60 minutes; completion window at least start plus 60; delete-after at least 1 day.
- Cold storage: at least 90 days, and delete-after at least the cold transition plus 90.
- Tag selections: key not `aws:`-prefixed; at least one value.
- The rendered policy is at most 10,000 characters (precondition on the policy).

## Quotas and Limits

- Backup policy size: 10,000 characters per policy (check against the AWS quota page before release).
- Backup policies per organization and per target: see the AWS Organizations quota page. The module does not check these.
- AWS Backup resource types are selected by tag. Types that AWS Backup does not support (for example SQS) are not covered by any plan.

## Lifecycle and Known Caveats

- Changing `name` replaces the policy and its attachments. Changing `targets` adds or removes attachments only.
- The `$account` placeholder in `iam_role_arn` is resolved by AWS in each member account. The role must exist there under the given name.
- Restore is not part of this module. The README of the owning vault module, and the team's restore test schedule, apply.
- Organizations policies are global. The `aws` provider region has no effect on them, but plan regions are set inside the policy.

## References

- AWS Organizations, Backup policies: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_backup.html
- AWS Backup, Lifecycle settings: https://docs.aws.amazon.com/aws-backup/latest/devguide/creating-a-backup-plan.html
- Terraform `aws_organizations_policy`: https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy
