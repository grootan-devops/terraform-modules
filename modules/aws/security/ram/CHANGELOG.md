# Changelog: `security/ram`

Releases are tagged `aws/security/ram/v<semver>`.

## Unreleased

New module. Shares resources with other accounts.

Changes since the first version in this repository, which was never released:

- `principals` is now `share_with`, `allow_external_principals` is now `allow_outside_organization`,
  `retain_sharing_on_account_leave_organization` is now `keep_access_after_leaving`, and `permission_arns` is now
  `permissions`, which also takes names. `shares[*].tags` is removed.
- **A share now holds exactly what the code says.** Accounts and resources that somebody added by hand are removed. This
  also allows ARNs of resources that are created in the same apply.
- `organization.enable_sharing` is now `enable_organization_sharing`, and `invitations` is now `accept_shares`, a map of
  label to ARN.
- New: your own `permissions`, `region` for each share, `service_source_accounts`, and checks at plan for types that RAM
  cannot share.
- `examples/complete` has a share for every type, from the management account to the account that uses it.
- New: `alerts` tells an SNS topic when a share fails.
- The outputs are `share_arns` and `alert_rule_arns`.
- The associations have a new resource type. Moving a running share stops the access for a moment.
- Needs Terraform `>= 1.17.0`.
