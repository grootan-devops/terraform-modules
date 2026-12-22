# Changelog: `security/detective`

Releases are tagged `aws/security/detective/v<semver>`.

## Unreleased

New module. Turns on Amazon Detective for one account or an organization.

Changes since the first version in this repository, which was never released:

- The graph is on by default. `graph.create` is now `enabled`; set `false` in the management account.
- `organization.admin_account_id` is now `delegated_admin_account_id`, and `organization.auto_enable` is now
  `auto_enable_new_accounts`.
- In `members`, `email_address` is now `email`, and `disable_email_notification` is now `send_email`, with the opposite
  meaning.
- `graph_arn` is removed: AWS returns the existing graph of the account when the module creates one.
- `invitation` is removed. An invited account accepts with `aws detective accept-invitation`.
- The only output is `arn`.
- Needs Terraform `>= 1.17.0`.
