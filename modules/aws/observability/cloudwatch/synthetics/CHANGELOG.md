# Changelog: `observability/cloudwatch/synthetics`

Releases are tagged `aws/observability/cloudwatch/synthetics/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one CloudWatch Synthetics canary (`aws_synthetics_canary`). The canary name is the
  rendered name lowercased, truncated to 21 characters with a 4-character hash when longer.
- Script source is an S3 zip object (`code`). Artifacts go to a caller-owned S3 location.
- Artifacts are encrypted SSE-KMS with the caller's `kms_key_arn` (required, checked inline; no key created).
- Execution role is built by `security/iam/role` (trusts `lambda.amazonaws.com`, scoped by source account).
  Its inline policy is limited to the artifact prefix, the script object, the canary log group, metrics in the
  `CloudWatchSynthetics` namespace, X-Ray (only with `active_tracing`), and decrypt and data keys on `kms_key_arn`.
- Outputs `role_arn` and `kms_key_arn` added.
- Recreation: changing `name` (or the truncated canary name) recreates the canary.
- Deferred: canary alarms (standard 3.1), VPC-attached canaries (`vpc_config`, needs ENI permissions in the role).
