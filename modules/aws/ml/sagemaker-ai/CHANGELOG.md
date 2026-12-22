# Changelog: `ml/sagemaker-ai`

Releases are tagged `aws/ml/sagemaker-ai/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates an optional VpcOnly SageMaker AI domain (IAM or SSO) and an optional
  real-time endpoint (model, endpoint configuration, endpoint) with network isolation on by default,
  encrypted with the caller's KMS key, and optional CloudWatch alarms on the endpoint.
- Recreation: none on first release. Changing `name`, `application` or `environment` replaces the
  domain, model, endpoint configuration and endpoint.
