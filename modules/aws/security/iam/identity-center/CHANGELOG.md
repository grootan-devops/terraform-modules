# Changelog: `security/iam/identity-center`

Releases are tagged `aws/security/iam/identity-center/v<semver>`.

## Unreleased

Moved from `security/identity-center`, which was never released, and simplified.

Changed:

- `account_access` replaces `account_assignments`. It takes names and lists instead of IDs and one entry per account.
- A group, user or permission set that is not created here is looked up by name. `existing_permission_set_arns` and
  `instance_arn` are gone.
- In `permission_sets`: `session_hours` replaces `session_duration`, and `statements` or `json` replaces `inline_policy`.
- `managed_policy_arns` refuses the ARN of your own policy, which AWS never accepted there.
- The outputs `name` and `account_assignment_ids` are gone.
- Each access has a new address, so an existing state needs `terraform state mv`, or people lose access for a moment.
- Needs Terraform `>= 1.17.0`.

Added:

- `users` and `groups`, with memberships and every profile field that the provider supports.
- `applications`, `trusted_token_issuers`, `access_control_attributes` and `additional_regions`.
- `sync_error_logs` copies errors of Active Directory to a log group, off by default, with `encryption` and `kms_key_arn`.
