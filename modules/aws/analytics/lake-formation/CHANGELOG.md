# Changelog: `analytics/lake-formation`

Releases are tagged `aws/analytics/lake-formation/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates the account-level Lake Formation data lake settings (administrators, no IAM
  default permissions for new databases and tables), S3 location registrations, database, table
  and data-location grants, and Glue Data Catalog SSE-KMS encryption with the caller's key.
- Recreation: none on first release. Changing `locations[*].s3_arn` replaces that registration.
