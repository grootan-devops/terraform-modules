# Changelog: `security/iam/role`

Releases are tagged `aws/security/iam/role/v<semver>`.

## Unreleased

Breaking changes:

- Needs Terraform `>= 1.17.0`.
- An `inline_policies` value is now an object. Wrap the JSON you pass today:
  `{ consume = data.aws_iam_policy_document.consume.json }` becomes
  `{ consume = { json = data.aws_iam_policy_document.consume.json } }`. The policy on the role does not
  change.
- `managed_policy_arns` is now a list instead of a map. The plan replaces the attachments once, so access stops
  for a moment.
- Policies added to the role outside Terraform are no longer removed. The two `_exclusive` resources leave the
  state; nothing on the role changes.
- Inline policies above 10,240 characters together now fail at plan instead of at apply.

Replaces `security/iam/cross-account-role`, which is removed. To move a call:

- `trust` becomes an entry in `trusted_principals`, and `org_id` becomes `organization_id`.
- With both `account_ids` and `org_id`, use two entries. The old module let in either one; a single entry
  here needs both to match.
- The role description is no longer set for you. Set `description` to keep it.

Added:

- `trusted_principals`, `trusted_oidc` and `trusted_saml`. `trusted_services` is now optional, but one of
  the four must be set.
- `statements` in `inline_policies`, to write a policy without JSON.
- `managed_policies`, which creates standalone policies and attaches them.
- `create_instance_profile`, which also lets EC2 use the role.
- `force_detach_policies`.
- `sts:TagSession` for `pods.eks.amazonaws.com`, which EKS Pod Identity needs.
- The outputs `policy_arns` and `instance_profile_name`.
