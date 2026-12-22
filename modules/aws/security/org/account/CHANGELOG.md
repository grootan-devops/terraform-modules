# Changelog: `security/org/account`

Releases are tagged `aws/security/org/account/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one member account through `aws_organizations_account`, under an explicit
  `parent_id`.
- Refuses at plan an email equal to the management account's root email or to an entry in
  `reserved_emails` (case-insensitive), and a caller outside the management account.
- Does not manage billing settings or payment methods.
- `close_on_deletion` defaults to false.
- Not validated: `terraform validate`, unit tests and the plan were not run for this change.
