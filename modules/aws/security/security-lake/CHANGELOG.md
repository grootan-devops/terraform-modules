# Changelog: `security/security-lake`

Releases are tagged `aws/security/security-lake/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. One regional Security Lake data lake encrypted with the caller's customer managed KMS key,
  optional expiry, AWS log sources and data-access subscribers.
- `kms_key_arn` is required and checked inline (standard 03 section 3.3). The module creates no key.
- `meta_store_manager_role_arn` is required; the module creates no IAM role.
- Custom log sources, subscriber notifications, replication and organization enrolment are not included.
