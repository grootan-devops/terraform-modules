# Changelog: `storage/backup`

Releases are tagged `aws/storage/backup/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module `storage/backup`. It creates one AWS Backup vault encrypted with the caller's
  customer managed key (or uses an existing vault with the same key), an optional vault lock,
  vault notifications to a caller-owned SNS topic, one backup plan with keyed rules and copy
  actions, keyed backup selections, the service role through `security/iam/role`, an optional
  restore testing plan with keyed selections, and alarms through
  `observability/cloudwatch/alarm` (off by default).
- The module never creates a KMS key. `kms_key_arn` is required and checked inline at plan
  (enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account).
- Optional single objects (vault, lock, notifications, plan, restore testing plan, role, existing
  vault read) use `for_each` with the fixed key `"this"`, not `count` (standard 05). Addresses are
  `aws_backup_vault.this["this"]`, `aws_backup_plan.this["this"]`, `module.role["this"]` and so on.
  No `moved` blocks.
- Recreation: changing `application`, `environment` or `name` replaces the vault and the plan;
  renaming a `plan.rules` key replaces the rule; renaming a `selections` or
  `restore_testing.selections` key, or changing any selection argument, replaces the selection.
  Changing `kms_key_arn` replaces the vault, which fails while it holds recovery points.
- Consumer: `database/dsql` uses this module as a child; its inputs and outputs are unchanged.
- Not validated against AWS yet: the sandbox test is written and has not run.
