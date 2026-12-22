# AWS Organizations Resource Control Policy Module

Creates one resource control policy (RCP) in AWS Organizations and attaches it to the targets the caller names. An RCP sets the maximum permissions on resources in the target accounts, whoever calls them. Run it in the management account, or in a delegated administrator account where Organizations allows it.

The module creates the policy and its attachments only. It adds no statements and never attaches to the root unless the caller passes the root ID as a target.

### Architecture & Managed Resources

- `aws_organizations_policy` (type `RESOURCE_CONTROL_POLICY`): one policy, named `<application>-<environment>-<name>`, with the four governance tags.
- `aws_organizations_policy_attachment`: one per entry in `targets`, keyed by the target name.

Owned: the policy and its attachments. Referenced: the root, OU and account IDs passed as `targets`.

### Security & Compliance Guardrails

- **No KMS key.** Organizations policies have no encryption-at-rest setting and do not accept a customer managed key. The module takes no `kms_key_arn` and creates no key.
- **Principal is fixed to `"*"`.** AWS requires it in an RCP. The module renders it; callers never set it.
- **Wildcard principal refused in Allow.** An `Allow` statement must have a condition on a principal-scoping key (`aws:PrincipalOrgID`, `aws:PrincipalOrgPaths`, `aws:PrincipalAccount`, `aws:PrincipalArn`, `aws:PrincipalServiceName`, `aws:PrincipalServiceNamesList` or `aws:PrincipalIsAWSService`). Without one, `Principal "*"` would cover every principal. Checked at plan time.
- **Allow refusal.** An `Allow` with `Action "*"` and `Resource "*"` fails at plan time.
- **No default guardrails.** Every statement is a caller input.
- **Exemptions.** RCPs do not apply to service-linked roles and to some AWS service principals. Read the AWS page on RCP exemptions before relying on a Deny.
- **Self-lockout.** A Deny RCP applies to every principal in the target, including the management account's own roles if the target includes it. Review each Deny before apply.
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

See [examples/minimal/main.tf](examples/minimal/main.tf). It denies S3 requests that do not use TLS for one OU.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It combines the TLS-only Deny with an Allow that limits S3 reads on a bucket prefix to principals in one organization.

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
| statements | RCP statements keyed by Sid. See the variable description. | `map(object({...}))` | **Required** | Yes |

Statement fields: `effect` (`Deny` default, or `Allow`), `actions` (non-empty), `resources` (non-empty), `conditions` (`map(map(any))`).

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
|------|-------------|:---------:|
| policy_id | RCP ID (`p-xxxxxxxx`). | No |
| policy_arn | RCP ARN. | No |
| attachment_ids | Map of target name to attachment ID. | No |

## Plan-time Validation

- Name length and characters; environment values; description length; tag count and `aws:` prefix.
- Target IDs match the root, OU or account pattern.
- At least one statement; Sid keys are letters and digits; effect is `Allow` or `Deny`.
- Each statement has at least one action and one resource.
- Each `Allow` has a principal-scoping condition key.
- An `Allow` with `Action "*"` and `Resource "*"` is refused.
- The rendered policy is at most 5,120 characters (precondition on the policy).

## Quotas and Limits

- RCP size: 5,120 characters per policy.
- RCPs per organization and per target: see the AWS Organizations quota page. The module does not check these.
- The supported services and actions for RCP are listed by AWS. The module does not check action names against that list; AWS rejects unknown ones at apply.

## Lifecycle and Known Caveats

- Changing `name` replaces the policy and its attachments. Changing `targets` adds or removes attachments only.
- Organizations policies are global. The `aws` provider region has no effect on them.
- Start with Deny statements in a test OU. An RCP that denies a service principal can break AWS service integrations quietly.

## References

- AWS Organizations, Resource control policies: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_rcps.html
- Terraform `aws_organizations_policy`: https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy
