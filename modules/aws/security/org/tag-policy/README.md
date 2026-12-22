# AWS Organizations Tag Policy Module

Creates one tag policy in AWS Organizations and attaches it to the targets the caller names. A tag policy defines the tag keys, their capitalisation and their allowed values for the resources in the target accounts.

The module creates the policy and its attachments only. It adds no tag keys of its own, and by default it blocks nothing.

### Architecture & Managed Resources

- `aws_organizations_policy` (type `TAG_POLICY`): one policy, named `<application>-<environment>-<name>`, with the four governance tags.
- `aws_organizations_policy_attachment`: one per entry in `targets`, keyed by the target name.

Owned: the policy and its attachments. Referenced: the root, OU and account IDs passed as `targets`.

### Security & Compliance Guardrails

- **No KMS key.** Tag policies hold no encrypted data, and Organizations policies do not accept a customer managed key. The module takes no `kms_key_arn` and creates no key.
- **Report by default.** `enforced_for` is empty unless the caller sets it. Without it, non-compliant tags are reported and nothing is blocked.
- **Enforcement is explicit.** Each `enforced_for` entry makes AWS block create and update of that resource type when the tag is missing or has a disallowed value. The module does not turn this on for any key.
- **Example keys.** The module enforces no standard tag set. The example in `examples/complete` uses the four governance tags from the module standard (Application, Environment, Name, ManagedBy), plus CostCenter and Owner as caller examples. The standard does not define a list of 12 keys.
- **Reserved prefix.** Keys starting with `aws:` are refused.

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
|------|---------|
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

Both examples pin the module with `?ref=<version>`. Replace `<version>` with a released tag.

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). It sets the allowed values for `Environment` on one OU.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It sets the governance keys and enforces an `Environment` value on EC2 instances.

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
| tag_keys | Tag keys keyed by name, each with `allowed_values` (null for any) and `enforced_for` (default empty). | `map(object({...}))` | **Required** | Yes |

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
|------|-------------|:---------:|
| policy_id | Tag policy ID (`p-xxxxxxxx`). | No |
| policy_arn | Tag policy ARN. | No |
| attachment_ids | Map of target name to attachment ID. | No |

## Plan-time Validation

- Name length and characters; environment values; description length; tag count and `aws:` prefix.
- Target IDs match the root, OU or account pattern.
- At least one tag key; keys are 1 to 128 characters and not `aws:`-prefixed.
- `allowed_values` is null or a non-empty list of values of at most 256 characters.
- `enforced_for` entries look like `service:resource`.
- The rendered policy is at most 10,240 characters (precondition on the policy).

## Quotas and Limits

- Tag policy size: 10,240 characters per policy (check against the AWS quota page before release).
- Tag policies per organization and per target: see the AWS Organizations quota page. The module does not check these.
- `enforced_for` resource types are listed by AWS. The module checks the shape only.

## Lifecycle and Known Caveats

- Changing `name` replaces the policy and its attachments. Changing `targets` adds or removes attachments only.
- Setting `enforced_for` on an existing key starts blocking on the next create or update of those resources. Test in a sandbox OU first.
- Organizations policies are global. The `aws` provider region has no effect on them.

## References

- AWS Organizations, Tag policies: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_tag-policies.html
- Terraform `aws_organizations_policy`: https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy
