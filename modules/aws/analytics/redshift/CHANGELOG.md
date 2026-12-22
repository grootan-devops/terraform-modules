# Changelog: `analytics/redshift`

Releases are tagged `aws/analytics/redshift/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one Redshift Serverless namespace (encrypted with the caller's `kms_key_arn`,
  admin password managed by Redshift in Secrets Manager) and one workgroup, private by default.
- The admin password is never an input and never in state.
- IAM roles are caller inputs (`iam_role_arns`, `default_iam_role_arn`). The module creates no role.
- No snapshots, alarms or custom domains in v1.
- Recreation: changing `application`, `environment` or `name` replaces the namespace and the
  workgroup, and with them the database contents.
