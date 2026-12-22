# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `database/memorydb` (plan row 2.10, new module), written to the AWS module standard
from the approved discovery spec `docs/superpowers/specs/aws/database-memorydb.md` with every section
11 default (O1 to O16). Release it as the first minor version of a pre-1.0 module.

### Added

- One Valkey MemoryDB cluster (`aws_memorydb_cluster.this`, `cluster.tf`): engine fixed `valkey`
  (Redis OSS is not offered), Valkey `7.2` or `7.3` (default), node types `t4g`, `r7g`, `r6g` and
  `r6gd` (data tiering derived from `r6gd`), `topology.shards` and `topology.replicas_per_shard`, port
  6379, IPv4, TLS on, at-rest encryption with the required `kms_key_arn` (ARN form only).
- Module-owned subnet group, parameter group (family `memorydb_valkey7`, `create_before_destroy`) and
  default-deny security group with standalone TCP 6379 rules (client groups, IPv4 CIDRs without
  `/0`, node-to-node self rules).
- Access through an ACL that is never `open-access`: a module ACL with IAM-authenticated users
  (`access.users`, read-only access string by default) plus `access.existing_user_names`, or an
  existing ACL (`access.acl_name`). No password user is created: the provider stores
  `authentication_mode.passwords` in state and has no write-only form at 6.75.0.
- Native snapshots: daily automatic snapshots (`backup.retention_days`, default 7, 1 to 35), a final
  snapshot `<cluster name>-final` on destroy, restore at create from `backup.restore_snapshot_name`.
  AWS Backup does not support MemoryDB (exemption in the README).
- Optional membership of an existing multi-Region cluster (`multi_region.cluster_name`).
- `notification_topic_arn` for MemoryDB events (unencrypted topics only; README warning).
- CloudWatch alarms through `observability/cloudwatch/alarm`, off by default; twelve alarm kinds
  per node, keys `<kind>_<shard>_<node>` (README, Alarm keys). No multi-Region replication lag alarm:
  AWS emits `MultiRegionClusterReplicationLag` per shard for each source/destination Region pair, not
  per node, and documents no shard-level dimensions for it.
- Inline key check (enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account,
  partition and Region) and plan-time validation of every input, plus preconditions for the subnets'
  VPC and Availability Zone spread and the notification topic's account, and postconditions on the
  existing ACL and the restore snapshot; each has an `expect_failures` test.
- Outputs `id`, `arn`, `name`, `kms_key_arn`, `endpoint`, `port`, `security_group_id`,
  `subnet_group_name`, `parameter_group_name`, `acl_name`, `user_arns`, `connect_policy_json`,
  `alarm_arns`.
- `examples/minimal`, `examples/complete`, the `tests/compositions/kms-vpc-memorydb` plan test and
  `tests/sandbox/integration.tftest.hcl` (sandbox only, not run yet).

### Recreation and lifecycle

Changing any of these replaces the cluster (ForceNew) and loses its data unless restored from a
snapshot: the rendered name, `kms_key_arn`, `backup.restore_snapshot_name`,
`maintenance.auto_minor_version_upgrade`, `multi_region.cluster_name`, and moving to or from a
`db.r6gd` node type. Renaming an `access.users` key replaces that user.

### Not in this release

- `aws_memorydb_multi_region_cluster` (proposed sibling module, plan row 6.20), manual snapshots,
  password users, reserved nodes, Auto Scaling, cross-Region snapshot copy, log groups (MemoryDB has
  no log delivery).

### Deviations from the spec

The same list as the README section "Deviations from the spec" and spec section 15. The provider
schema at 6.75.0 matches the spec's argument tables.

- Section 8: `alarms.thresholds` and `alarms.disabled` take a kind or a single alarm key, validated
  against the kinds and the keys of the configured topology; a key in `thresholds` must belong to a
  kind that applies to the topology; a key threshold wins over its kind (standard 03 section 3.1).
- Section 8: the `multi_region_replication_lag` alarm kind is not offered. AWS emits
  `MultiRegionClusterReplicationLag` per shard for each source/destination Region pair, not per node,
  so a `NodeId` alarm would never fire; the AWS metrics page documents no shard-level dimensions.
- O10: the alarm `NodeId` value is the node name `<cluster name>-SSSS-NNN` (release gate).
- V8: user names longer than 40 are hash-truncated to 40, so the length check applies to the
  `access.users` key and to `existing_user_names`.
- V9: `off` as a word is rejected too.
- V11: snapshot names use `^[a-z0-9]+(-[a-z0-9]+)*$`, at most 255 (the provider rule without a leading
  hyphen).
- X10: the snapshot postcondition is a backstop behind the provider data source's own read error.
- Section 12: `acl_name` uses the ACL `name` instead of `id` (known at plan).
- Section 5: extra plan-time checks beyond V1 to V16 and X1 to X12: rendered name at most 200
  characters; `tags` keys without `aws:`; ingress map keys `^[a-z0-9][a-z0-9_-]{0,63}$`; exact `vpc-`,
  `subnet-`, `sg-` shapes; no duplicate subnets; no `existing_user_names` entry equal to a module user
  name; Multi-AZ needs 2+ subnets; `final_snapshot_name` only with `final_snapshot = true`;
  `alarms.thresholds` values `>= 0`; `alarms.sns_topic_arn` shape; non-empty `parameters`. Each has an
  `expect_failures` test (standard 08 section 8.9).
- `alarms.sns_topic_arn` accepts `.fifo` (unlike V13 for `notification_topic_arn`): it uses the alarm
  child's pattern, which owns that contract.
- Standard 07: `examples/minimal` has six inputs (`access` is required).
- Section 13.2: the composition overrides the alarm topic ARN to a known value at plan.
- Section 13.3: the sandbox run asserts KP1, the engine version and family, node names, AZ spread, TLS
  and the key; the connection, IAM login, alarm dimensions, self rules and final snapshot are checked
  by hand, and the VPC's default security group stands in for the client group.

### Release gates

The sandbox run (`terraform test -test-directory=tests/sandbox`) and the hand checks listed in the
README must pass before release: key policy statement KP1 (O3), engine 7.3 with family
`memorydb_valkey7` (O6), node names and CloudWatch alarm dimensions (O10), security group self rules
(O11).
