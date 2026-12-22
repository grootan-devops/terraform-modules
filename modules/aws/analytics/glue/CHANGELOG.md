# Changelog: `analytics/glue`

Releases are tagged `aws/analytics/glue/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates Data Catalog databases, the account Data Catalog encryption settings (SSE-KMS),
  one security configuration, keyed crawlers, keyed jobs and keyed JDBC connections.
- Every encrypted resource uses the caller's `kms_key_arn`, checked inline in `data.tf`. The module
  creates no key.
- Connections pass only a Secrets Manager secret ARN (`SECRET_ID`). No user name or password is
  written, so no secret reaches state.
- The IAM role is a caller input (`service_role_arn`). The module creates no role in v1.
- No alarms, catalog tables, triggers or workflows in v1.
- Recreation: changing `application`, `environment` or `name` renames every crawler, job and
  connection, which Glue treats as a new resource.
