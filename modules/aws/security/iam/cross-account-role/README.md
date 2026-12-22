# AWS Cross-Account IAM Role Module

Creates one IAM role that specific AWS accounts, or every account in an AWS Organization, may assume. It is the cross-account counterpart of `security/iam/role` (which trusts AWS services only). The module creates no users, access keys or managed policies.

### Architecture & Managed Resources

- `aws_iam_role` with a trust policy built from `trust`: account roots (`arn:<partition>:iam::<id>:root`) and/or an organization (`aws:PrincipalOrgID`).
- `aws_iam_role_policy_attachments_exclusive` and `aws_iam_role_policies_exclusive` (always created): removes managed attachments and inline policies not listed in the module, so out-of-band changes are reverted on apply.
- `aws_iam_role_policy_attachment` and `aws_iam_role_policy`, one per entry of `managed_policy_arns` and `inline_policies`.

Owned: the role, its attachments and inline policies. Referenced: managed policy ARNs and the permissions boundary (inputs, not created here).

Decisions:

- At least one principal is required. Account IDs are 12 digits; an organization ID is `o-` plus 10 to 32 characters.
- External ID (`sts:ExternalId`) is required when `trust.third_party = true`. Third-party is the caller's statement: the module cannot tell who the trusted party is.
- MFA (`aws:MultiFactorAuthPresent`) is optional and off by default.
- Session duration 3600 to 43200 seconds, default 3600.
- Role names above 64 characters are truncated: the first 58 characters, `-`, and a 5-character MD5 of the rendered name (standard 12).

Sources:

- [IAM: cross-account access with roles](https://docs.aws.amazon.com/IAM/latest/UserGuide/tutorial_cross-account-with-roles.html)
- [The confused deputy problem and external IDs](https://docs.aws.amazon.com/IAM/latest/UserGuide/confused-deputy.html)
- [aws:PrincipalOrgID global condition key](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html)
- [IAM quotas](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html) (roles per account, managed policies per role, inline policy size)

### Security & Compliance Guardrails

- **No wildcard principal without a condition.** The module never renders `Principal.AWS = "*"` alone. Organization trust is `*` with `aws:PrincipalOrgID`, the only form IAM offers for "any account in an organization". This is the one place a `*` principal appears.
- **Third-party trust requires an external ID.** Plan fails if `third_party = true` without `external_id`. The external ID is a shared value, not a credential, but treat it as sensitive: it is stored in state.
- **Encryption (standard 3.3 exemption).** IAM roles have no encryption-at-rest setting, so the module takes no `kms_key_arn`.
- **Least privilege is the caller's.** Permission policies are passed in and are not checked for wildcards. Use `permissions_boundary_arn` to cap them.
- **Exclusive ownership.** Managed and inline policies not in the module are removed on apply. Do not attach policies to this role outside the module.
- No guardrails inside the module (standard 3.4). No SCP or RCP is written.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

### Usage Examples

#### Minimal Working Example

```hcl
module "read_only_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/cross-account-role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "auditor"

  trust = {
    account_ids = ["111122223333", "444455556666"]
  }

  managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
}
```

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf): a third-party vendor role with an external ID, MFA, a permissions boundary and an inline policy.

### Operations

- Changing `trust` updates the trust policy in place. Changing `name` or `path` recreates the role, and every trusted principal must be updated.
- Role and policy quotas are not checked at plan time; see the IAM quotas page above.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| application | Application label, part of the rendered name. | `string` | **Required** | Yes |
| environment | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| name | Component name. The role is named `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| tags | Additional tags. At most 46. | `map(string)` | `{}` | No |
| trust | Trusted accounts, organization, external ID, third-party flag, MFA flag. | `object({...})` | **Required** | Yes |
| max_session_duration | Maximum session seconds, 3600 to 43200. | `number` | `3600` | No |
| path | IAM path. | `string` | `"/"` | No |
| managed_policy_arns | Managed policy ARNs attached (exclusive). | `set(string)` | `[]` | No |
| inline_policies | Inline policy JSON documents keyed by name (exclusive). | `map(string)` | `{}` | No |
| permissions_boundary_arn | Optional permissions boundary policy ARN. | `string` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| id | Role name. | No |
| arn | Role ARN. | No |
| name | Role name (rendered or truncated). | No |
