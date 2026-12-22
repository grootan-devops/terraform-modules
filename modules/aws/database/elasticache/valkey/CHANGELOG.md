# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `database/elasticache/valkey` to the AWS module standard (plan row 2.9). Bump
the major version (the minor version while the module is pre-1.0). No `moved` or `removed` blocks
are provided (standard 05). **Every existing cache is replaced**: the subnet group is renamed
(`<rendered>-sng` to `<id>`), and `subnet_group_name` is ForceNew on the replication group. A
replaced cache loses its data unless it is restored from a snapshot; read the migration notes
before upgrading.

### Breaking changes

- Terraform `>= 1.11.0` (write-only `passwords_wo`, ephemeral `user_passwords`). Provider
  `hashicorp/aws >= 6.75.0` with no upper bound (was `>= 6.0.0, < 7.0.0`).
- `main.tf` is replaced by `replication_group.tf`, `subnet_group.tf`, `parameter_group.tf`,
  `security_group.tf`, `user.tf`, `log_group.tf`, `alarms.tf` and `data.tf`. Resource addresses of
  the replication group, subnet group, parameter group and security group are unchanged, but their
  names change (see recreation below).
- `application`, `environment` and `name` are required. `environment` accepts only `dev`, `staging`
  or `prod`. `application` and `name` are lowercase letters, digits and single hyphens. The old
  fallback to `<application>-<environment>` when `name` was null is gone.
- `replication_group_id` is `<application>-<environment>-<name>`, hash-truncated to 40 characters
  (34-character prefix, `-`, 5-character MD5) when longer.
- `kms_key_id` (optional) is replaced by the required `kms_key_arn`, checked inline (enabled,
  customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, partition and Region). No
  fallback to the AWS managed key. The key is ForceNew: a different key replaces the cache.
- `vpc_id`, `subnet_ids`, `allowed_cidr_blocks` and `egress_cidr_blocks` are replaced by the
  `network` object. Ingress is by client security group map or IPv4 CIDR map (`/0` rejected). The
  open egress default (`0.0.0.0/0`) is removed; only node-to-node TCP 6379 egress remains.
- The security group uses standalone `aws_vpc_security_group_ingress_rule` and
  `aws_vpc_security_group_egress_rule` resources, not inline rules. It is renamed
  `<rendered>-valkey-sg` to `<id>-sg`, so it is replaced.
- `parameter_group_family` is removed: the family is derived from `engine_version` (`valkey7`,
  `valkey8`, `valkey9`). `parameters` changes from a list of `{ name, value }` to a map;
  `cluster-enabled` is reserved. The parameter group is renamed `<rendered>-pg` to `<id>-<family>`
  and uses `create_before_destroy`.
- `port` is removed (fixed 6379). `num_cache_clusters` is replaced by `topology`
  (`cluster_mode`, `shards`, `replicas_per_shard`) and `ha` (`multi_az`).
- Defaults changed: `engine_version` `9.0` to `9.2`; `node_type` `cache.t4g.micro` to
  `cache.t4g.small`; one node without failover to one primary plus one replica with Multi-AZ and
  automatic failover; the fixed `sun:03:00-sun:06:00` maintenance window to an AWS-chosen window
  (`maintenance.window`).
- RBAC is mandatory (`access`): the cache has a user group, so clients that connected without
  credentials must authenticate as an RBAC user (IAM token by default, or password).
- `transit_encryption_mode = "required"` is set: clients must use TLS.
- The final snapshot is named `<id>-final` (was `final-snapshot-<rendered>`) and is configurable
  through `backup`. Automatic snapshots are kept 7 days by default (was unset).
- Tags follow standard 12: caller tags merge first and the four mandatory tags (`Application`,
  `Environment`, `Name`, `ManagedBy`) win. Before, caller tags overrode them and `ManagedBy` was
  missing.
- Outputs `primary_endpoint_address`, `reader_endpoint_address` and
  `configuration_endpoint_address` are removed. Use `endpoint` (primary or configuration endpoint)
  and `reader_endpoint`.

### Added

- Inputs `topology`, `ha`, `durability`, `access`, `user_passwords`, `logging`, `backup`,
  `maintenance`, `notification_topic_arn`, `alarms`.
- RBAC users (`aws_elasticache_user`, IAM or password authentication) and a user group, or an
  existing user group through `access.user_group_id`. Passwords go to the write-only
  `passwords_wo` from an ephemeral, sensitive input and never reach plan or state.
- Slow and engine log delivery to KMS-encrypted CloudWatch log groups through
  `observability/cloudwatch/log-group` (on by default, 30 days).
- CloudWatch alarms through `observability/cloudwatch/alarm`, off by default; eleven alarm kinds per
  node (README, Alarm keys). `alarms.disabled` skips, and `alarms.thresholds` overrides, a whole
  kind or a single key; a key threshold wins over its kind.
- Outputs `id`, `arn`, `name`, `kms_key_arn`, `endpoint`, `reader_endpoint`, `port`,
  `security_group_id`, `subnet_group_name`, `parameter_group_name`, `user_group_id`, `user_ids`,
  `user_arns`, `connect_policy_json`, `log_group_arns`, `log_group_names`,
  `autoscaling_resource_id`, `alarm_arns`.
- Plan-time validation of every input, plus preconditions for the subnets' VPC and Availability
  Zone spread and the notification topic's account and Region; each has an `expect_failures` test.
- `examples/minimal`, `examples/complete`, the `tests/compositions/kms-vpc-valkey` plan test and
  `tests/sandbox/integration.tftest.hcl` (sandbox only).

### Not in this release

- Serverless caches and Memcached (sibling module 2.9b `database/elasticache/serverless`).
  Node-based Memcached cannot be encrypted with a customer managed key, so it gets no module.
- Global Datastore, Application Auto Scaling (`autoscaling_resource_id` is the contract for a later
  module), AUTH tokens, AWS Backup (ElastiCache is not supported by AWS Backup).

### Deviations from the spec

Recorded in the README section "Deviations from the spec": `alarms.thresholds` is a
`map(number)` per standard 03 section 3.1; `alarms.disabled` and `alarms.thresholds` take a kind
or a single alarm key (for example `cpu_utilization_001`) per standard 03 section 3.1, where the
spec allowed kinds only; every non-null `durability` needs cluster mode enabled and Valkey 9;
`alarms.sns_topic_arn` accepts FIFO topics as the alarm child does; `maintenance.window` (V16)
accepts hours `00` to `23` only and needs at least 60 minutes, stricter than the spec's `[0-2][0-9]`
hour pattern; extra plan-time
checks beyond spec V1 to V20; the `password_users` test asserts `passwords_wo` is null in plan and
`passwords` is unset instead of reading state (spec section 14.1); the composition reaches the
log-group child through this module's own call instead of wiring `observability/cloudwatch/log-group`
itself (spec section 14.2).

### Migration notes

1. Before upgrading, take a manual snapshot of the cache (or rely on the old final snapshot
   `final-snapshot-<rendered>`, which the old module takes on destroy).
2. Create the customer managed key with `security/kms` and the statements in the README section
   "Caller key policy statements". If the old cache used another key or the AWS managed key,
   confirm in a sandbox that the snapshot restores into a cache encrypted with the new key.
3. Set `backup.restore_snapshot_name` to that snapshot so the replacement cache starts with the
   data, and set `access` so clients have users. Update clients to TLS and RBAC authentication
   and to the `endpoint` and `reader_endpoint` outputs.
4. Expect the plan to replace the replication group, subnet group, parameter group and security
   group. Keep `backup.restore_snapshot_name` set afterwards: it is ForceNew, so removing or
   changing it replaces the cache again.
