# Changelog: `security/inspector`

Releases are tagged `aws/security/inspector/v<semver>`.

## Unreleased

New module. Turns on Amazon Inspector for one account or an organization.

Changes since the first version in this repository, which was never released:

- Scanning of this account is on by default. `enabler` is replaced by `scan_types`; set `[]` in the management account.
- One call in the administrator account now handles its own scanning and its members. `organization.member_account_ids`
  and the second module call are replaced by `members`, a map of account ID to scan types.
- `organization.delegated_admin_account_id` is now `delegated_admin_account_id`, and `organization.auto_enable` is now
  `new_account_scan_types`.
- `filters` support every field of the provider. `criteria` is now `match`, `action` is now `suppress`, and `packages`
  is new. `filters[*].tags` is removed.
- The only output is `filter_arns`.
- A member's scanning has a new address. To keep it running, apply the new call before you remove the old one, or move
  nothing and let Terraform turn it off and on again.
- Needs Terraform `>= 1.17.0`.
