# Changelog: `storage/s3`

Releases are tagged `aws/storage/s3/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Changed (breaking rewrite)

- The module is rewritten to the AWS module standard. No input, output or resource address of the
  previous version is kept, and there are no `moved` blocks: every resource is recreated, and the
  bucket name changes (see below), so migrate data with S3 Batch Replication or a copy before
  switching.
- One general purpose bucket in the global namespace, named
  `<application>-<environment>-<name>-<hash8>` (8 hex characters of
  `md5("<account id>-<region>")`), or `bucket.name_override`.
- Required `kms_key_arn` with the inline key check (enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same Region). SSE-KMS (or DSSE-KMS) is the
  only default encryption; SSE-C is blocked. No SSE-S3 or AWS managed key fallback.
- Always created: ownership controls (`BucketOwnerEnforced`), public access block (all four flags
  `true`), versioning (`Enabled`), encryption, and a bucket policy with `DenyInsecureTransport`,
  `DenyOutdatedTls`, `DenyUnexpectedEncryptionAlgorithm` and `DenyUnexpectedKmsKey` plus
  `policy_statements`.
- Optional objects, each with its own `create` switch: `lifecycle_configuration` (on, aborts
  incomplete multipart uploads after 7 days), `logging` (S3 target only), `replication` (role
  through `security/iam/role`, `role_arn` output) and `notifications` (SQS, SNS, Lambda with its
  invoke permission, EventBridge).
- Alarms through `observability/cloudwatch/alarm`, off by default: `bucket_5xx_error_rate`,
  `bucket_4xx_error_rate` (with an `EntireBucket` request-metrics configuration while either is
  active) and `replication_failed_<rule>`.
- Outputs `id`, `arn`, `name`, `bucket_regional_domain_name`, `kms_key_arn`, `role_arn`,
  `alarm_arns`.
- Optional sub-resources use `for_each` with the single key `this` (for example
  `aws_s3_bucket_logging.this["this"]`), not `count`.

- A replication rule with `delete_marker_replication = true` and a `filter.tags` filter fails at
  plan, because S3 does not support delete marker replication for tag-based rules.
- `tags` keys starting with `aws:` in any casing fail at plan (reserved by AWS).
- With `replication.create = true`, `tags` that are not valid IAM tags (keys 1 to 128 and values
  0 to 256 characters of letters, digits, spaces and `_ . : / = + @ -`) fail at plan on `tags`,
  because they also tag the replication role.
- With `replication.create = true`, `tags` keys that are equal ignoring case (`team` and `Team`)
  or that are a case variant of a governance key (`name`) fail at plan on `tags`. Before, the
  same input failed inside `module.replication_role`, so the error named the child's variable.
  Negative runs `tags_case_duplicate_with_replication` and
  `tags_governance_case_variant_with_replication`; positive run
  `tags_case_variants_without_replication` (S3 tag keys are case-sensitive, so the keys pass with
  replication off).

### Recreation notes

- Changing `application`, `environment`, `name` or `bucket.name_override`, or deploying to another
  account or Region (the name hash), recreates the bucket. A non-empty bucket is destroyed only
  after `bucket.force_destroy = true` has been applied.
- Renaming a replication rule key recreates its alarm (`replication_failed_<rule>`).
