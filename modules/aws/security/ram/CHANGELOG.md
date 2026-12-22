# Changelog

All notable changes to `modules/aws/security/ram` are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); releases are tagged
`aws/security/ram/vX.Y.Z` (standard 05).

## [Unreleased]

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module. Creates RAM resource shares (`aws_ram_resource_share`) keyed by `shares`, named
  `<application>-<environment>-<name>-<key>` (at most 128 characters, checked at plan), with
  non-exclusive resource and principal associations keyed `<share key>/<ARN or principal>`.
- Optional account-wide RAM sharing with AWS Organizations (`organization.enable_sharing`, default
  `false`, management account only) and invitation acceptance (`invitations`, default `{}`).
- `allow_external_principals` and `retain_sharing_on_account_leave_organization` default to
  `false`. Principals are limited to account IDs, the organization ARN and OU ARNs; IAM ARNs are
  rejected as resources and as principals.
- Outputs `name`, `share_arns`, `share_ids`, `organization_sharing_enabled` and
  `invitation_resource_share_arns`. No `id` or `arn` output (recorded deviation from standard 04).
- Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`.
- Recreation: renaming a `shares` key replaces that share and its associations. Changing
  `application`, `environment` or `name` changes every share name (check the plan for update in
  place or replacement).
