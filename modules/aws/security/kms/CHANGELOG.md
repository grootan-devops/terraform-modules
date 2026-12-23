# Changelog: `security/kms`

Releases are tagged `aws/security/kms/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Replaces `security/kms-multi-region`, which is removed: create replicas with `replicas`.
- Tests also cover null inputs, options switched off again and the `aws-cn` partition.

Breaking changes:

- The module no longer declares `aws.replica`. Remove the `aws.replica` line from every caller, and the
  whole `providers` block when it only had `aws = aws`. Keep `aws = aws.<alias>`: it sets the key's Region.
- `replica` is replaced by `replicas`, a map with a `region` per entry. Move the existing objects before
  you apply, or Terraform plans to destroy and recreate the replica:

  ```sh
  terraform state mv 'module.kms.aws_kms_replica_key.this[0]' 'module.kms.aws_kms_replica_key.this["dr"]'
  terraform state mv 'module.kms.aws_kms_alias.replica[0]' 'module.kms.aws_kms_alias.replica["dr"]'
  ```

  The replica's `Name` tag now ends in the map key instead of `-replica`.
- Outputs are `id`, `arn` and `alias` only. `name` is now `alias`. `alias_arn`, `replica_arn`,
  `replica_id` and `replica_alias_arn` are removed; the README shows how to build a replica ARN.

- `tags` accepts at most 46 entries and no key that starts with `aws:`, also for `replicas[*].tags`.

Added:

- `alarms`: an alarm on the number of requests, off by default. It needs a threshold.
- `aws_kms_key_policy.this` now owns the key policy, instead of the key's inline `policy`. An existing
  key gets one new resource and is not replaced. `id` and `arn` wait for the policy and the replicas.
- `grants`: `aws_kms_grant` from a map whose keys are the grant names.
- `key_policy_statements`: extra key policy statements, including other accounts, conditions and Deny.
- `enabled`, `custom_key_store_id`, `xks_key_id`, `alias`, `create_timeout` and
  `bypass_policy_lockout_safety_check`.
- More than one replica, each with its own `enabled`, `tags` and lockout check setting.
