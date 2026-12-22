# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `security/secrets-manager` to the AWS module standard. No `moved` or `removed`
blocks are provided. Read "Upgrade steps" before applying to an existing secret.

### Breaking changes

- Provider floor `hashicorp/aws >= 6.75.0` (was `>= 6.64.0`), no upper bound. Terraform floor stays
  `>= 1.11.0` (ephemeral input and write-only argument).
- `name` is required and the secret name is always `<application>-<environment>-<name>`. The old
  branches are gone: a `name` that already started with `<application>-<environment>` was used
  as is, and a null `name` gave `<application>-<environment>`. If your old secret name came from
  either branch, the name changes and the secret is replaced (see Recreation on upgrade).
  `name` and `application` accept only `0-9 A-Z a-z / _ + = . @ -`; the rendered name is at most
  256 characters.
- `environment` accepts only `dev`, `staging` or `prod` (was any lowercase string).
- Governance tags (`Application`, `Environment`, `Name`, `ManagedBy = "Terraform"`) win over caller
  tags. `tags` plus the 4 governance tags hold at most 46 distinct keys (so at most 42 caller
  keys that are not governance keys), leaving room for the stack's `default_tags`.
- `kms_key_arn` is required, non-null, and checked inline at plan: enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, in the caller's account. Aliases are rejected. The
  secret's `kms_key_id` is set to the key ARN read back from KMS.
- Removed inputs: `name_prefix`, `region`, `secret_string` (stored the value in state),
  `secret_binary`, `version_stages`, `force_overwrite_replica_secret` and `type` (replication and
  managed external secrets are not supported), `block_public_policy` (now always `true`) and the
  raw `policy`.
- `description` and `recovery_window_in_days` move into `secret = { description,
  recovery_window_in_days }` (default 30, allowed 0 or 7 to 30).
- `secret_string_wo` is now `ephemeral`. It must be at least 1 character and at most 65,536 bytes
  in UTF-8 (the Secrets Manager limit is in bytes, so non-ASCII characters count 2 to 4), and must
  be set together with `secret_string_wo_version`, which must be a whole number.
- `policy` is replaced by `reader_role_arns` (label to IAM role ARN). The module writes the
  resource policy: one `ReaderRoles` statement granting `secretsmanager:GetSecretValue`.
  Roles in another account or partition are rejected at plan.
- `rotation_config` is replaced by `rotation`: `create` switch (default `false`),
  `rotation_lambda_arn` becomes `rotation.lambda_arn`, the `rotation_rules` fields are flattened
  into `rotation`, and `rotate_immediately` defaults to `false` (was `true`, the provider
  default). Schedules, windows and the function ARN are validated at plan. A `cron()` schedule
  whose fire hours are less than 4 hours apart (`*`, a range or list without a step of 4 or more,
  counting across midnight) is rejected.
- The rotation function permission is now passed by reference
  (`rotation.lambda_arn = aws_lambda_permission.<name>.function_name`) instead of a module-level
  `depends_on`, which deferred the key check and the reader account check to apply.
- Outputs: `policy_id` removed; `kms_key_arn` added. `version_id` is null unless the counter is
  set.

### Added

- Plan-time validation of every input and of the reader accounts and policy size (listed in the
  README), each with a negative unit test.
- Boundary unit runs: `value_multibyte_65536_bytes_pass` (32,768 two-byte characters, exactly
  65,536 bytes), `rotation_cron_3_hour_gap_fails` (`cron(0 1,4,8,12,16,20 * * ? *)`, one 3-hour
  gap) and `rotation_cron_midnight_wrap_fails` (`cron(0 2,23 * * ? *)`, 3 hours only across
  midnight).
- `examples/minimal`, `examples/complete`, a composition test with `security/kms` and
  `security/iam/role`, and a sandbox integration test (not run in CI).
- README sections for the caller key policy statements, the rotation function requirements, the
  alarm and backup exemptions, caveats and quotas.

### Recreation on upgrade

- The optional resources move from `count` to `for_each` over `toset(["this"])`:
  `aws_secretsmanager_secret_version.this[0]`, `aws_secretsmanager_secret_policy.this[0]` and
  `aws_secretsmanager_secret_rotation.this[0]` become `...this["this"]`. Terraform destroys the old
  addresses and creates the new ones:
  - **Rotation.** Destroying the old rotation calls `CancelRotateSecret`; creating the new one
    calls `RotateSecret`. With `rotate_immediately = true` that rotates the secret during the
    upgrade apply and can invalidate the credential consumers hold.
  - **Version.** The new version resource writes the value again (`PutSecretValue`) and makes it
    `AWSCURRENT`. If rotation has changed the value since it was written, this overwrites the
    rotated value with the value you pass.
  - **Policy.** The policy is written again from `reader_role_arns`; any statement that is not a
    reader statement is dropped.
- A secret whose rendered name changes (see Breaking changes) is replaced: a new ARN, and the old
  secret is scheduled for deletion with its recovery window.

### Upgrade steps

1. Keep `rotation.rotate_immediately = false` (the new default) for the upgrade apply, so the
   re-created rotation only runs the function's `testSecret` step.
2. If rotation already manages the value, do not pass `secret_string_wo` and
   `secret_string_wo_version` in the upgrade apply, so the rotated value is not overwritten.
3. If you used `secret_string` (or `secret_binary`), the value is in your old state files and
   state backups. After migrating to `secret_string_wo`, rotate the credential (or bump the counter
   with a new value from an ephemeral source and change it in the target system), and purge old
   state versions where your backend keeps them.
4. Move any non-reader statements of the old `policy` to the principals' IAM policies.
5. Add the key policy statements and the rotation function requirements from the README.
