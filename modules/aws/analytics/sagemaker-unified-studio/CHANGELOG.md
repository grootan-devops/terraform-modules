# Changelog: `analytics/sagemaker-unified-studio`

Releases are tagged `aws/analytics/sagemaker-unified-studio/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one SageMaker Unified Studio domain on the V2 version, signed in through IAM
  Identity Center, encrypted with the caller's KMS key, with the caller's domain execution role and
  optional service role.
- Recreation: changing `name`, `application` or `environment` replaces the domain.
