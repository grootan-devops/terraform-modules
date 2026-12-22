# Changelog: `analytics/athena`

Releases are tagged `aws/analytics/athena/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one Athena workgroup, encrypted with the caller's `kms_key_arn` for query
  results and customer content, and keyed data catalogs (GLUE or LAMBDA).
- Workgroup configuration is enforced by default.
- The results bucket is a caller input (`output_location`). The module creates no bucket.
- No named queries, databases, capacity reservations or alarms in v1.
- Recreation: changing `name` (or `application` or `environment`) replaces the workgroup, and
  changing a data catalog key replaces that catalog.
