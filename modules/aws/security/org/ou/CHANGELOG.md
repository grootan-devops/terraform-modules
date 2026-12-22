# Changelog: `security/org/ou`

Releases are tagged `aws/security/org/ou/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates an OU tree keyed by name under `parent_id`, with `parent` naming another key or
  null.
- Creates no account and moves no account.
- Not validated: `terraform validate`, unit tests and the plan were not run for this change.
