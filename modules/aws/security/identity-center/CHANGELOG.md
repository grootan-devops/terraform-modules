# Changelog

All notable changes to `modules/aws/security/identity-center` are recorded here. Releases are
tagged per module (standard 05). Breaking changes and resource recreation are called out.

## [Unreleased]

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- Initial module, from the discovery spec `docs/superpowers/specs/aws/security-identity-center.md`
  (plan row 6.21).
- `aws_ssoadmin_permission_set` keyed by permission set name, with non-exclusive managed and
  customer managed policy attachments, an inline policy and a permissions boundary per set.
- `aws_ssoadmin_account_assignment` keyed by a stable assignment key, resolving
  `permission_set_key` against the sets this module creates and `existing_permission_set_arns`.
- Instance lookup through `aws_ssoadmin_instances` when `instance_arn` is null, with a
  postcondition that exactly one instance exists.
- Plan-time validation of every input (standard 08 section 8.9), each with a negative unit test.

### Changed (validation findings, before first release)

- `permission_sets.*.description` must be 1 to 700 characters and `relay_state` 1 to 240 characters
  when set (`CreatePermissionSet` length constraints), each with negative tests and a positive test
  at the limits.
- Plan-time check that each set's rendered `Name` tag `<application>-<environment>-<name>-<key>`
  is at most 256 characters and has no comma (a comma is valid in a permission set name but not in
  a tag value), with negative runs `name_tag_too_long` and `name_tag_comma` and a positive run at
  256 characters.
- Identity Center tag rules on `tags` and `permission_sets.*.tags`: keys 1 to 128 characters,
  values at most 256, keys and values from `^[-a-zA-Z0-9 _.:/=+@]*$` (ASCII form of
  `[\p{L}\p{Z}\p{N}_.:/=+\-@]*`), no `aws:` key prefix. Ten negative runs (comma, `#`, key over
  128, value over 256 and `aws:` key, on each input) and one positive run at the limits. Callers
  that passed a comma, `#` or non-ASCII character in a tag now fail at plan instead of at apply.
- The per-set tag merge moved from `permission_set.tf` into `local.permission_set_tags`. No plan
  change.

### Recreation notes

- A permission set's `name` is ForceNew. Renaming a `permission_sets` key recreates the set, its
  attachments and every assignment that uses it; access is revoked and granted again.
- Changing an assignment's principal, account or permission set recreates the assignment.
