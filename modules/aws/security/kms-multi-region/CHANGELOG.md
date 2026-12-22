# Changelog: `security/kms-multi-region`

Releases are tagged `aws/security/kms-multi-region/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one multi-Region replica key and its alias from an existing multi-Region primary
  ARN, through the `aws.replica` provider. Creates no primary key.
- Inline key checks on the primary (standard 03 section 3.3 plus `multi_region`), and Region checks.
- Not validated: `terraform validate`, unit tests and the plan were not run for this change.
