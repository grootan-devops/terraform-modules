# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `compute/ecr` to the AWS module standard.

### Added

- One private ECR repository `<application>-<environment>-<name>`, encrypted with the required
  `kms_key_arn` (`encryption_type = "KMS"`, the key ARN resolved by the inline key check), scan on
  push, and `IMMUTABLE` tags by default (`IMMUTABLE_WITH_EXCLUSION` with 1 to 5 wildcard filters
  through `repository`). `force_delete` defaults to `false`.
- Inline key check with six postconditions: enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account, same Region.
- Repository policy from `pull_principal_arns` and `push_principal_arns` (IAM role or account root
  ARNs only), created only when a list is non-empty.
- Lifecycle policy (`lifecycle_policy`), on by default with one rule that expires untagged images
  14 days after push; caller rules replace it, with `archive` support.
- Outputs `id`, `arn`, `name`, `repository_url`, `kms_key_arn`, `pull_policy_json` and
  `push_policy_json`.
- Plan-time validations V1 to V16 (see the README), each with a negative unit test. `tags` plus
  the 4 governance tags hold at most 46 distinct keys (so at most 42 caller keys that are not
  governance keys), leaving room for the stack's `default_tags`. Tag keys are 1 to 128
  characters and must not start with `aws:`; tag values are at most 256 characters.

### Recreation triggers

- Changing `application`, `environment` or `name` replaces the repository (name is ForceNew). The
  destroy fails while images exist unless `repository.force_delete = true`.
- Changing `kms_key_arn` to another key replaces the repository (encryption is ForceNew).
- Any lifecycle rule change replaces the lifecycle policy resource; images are not touched.
