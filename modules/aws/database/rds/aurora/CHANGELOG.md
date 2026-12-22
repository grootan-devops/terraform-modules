# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

New module `database/rds/aurora` (plan row 2.7).

### Added

- One encrypted Aurora cluster, `aurora-postgresql` (default) or `aurora-mysql` 8.x, in provisioned
  engine mode with Serverless v2 (`db.serverless`, default) or a provisioned instance class.
- A writer (`i1`) and `ha.reader_count` readers placed round-robin over the sorted subnet AZs at
  create. `availability_zone` is in `ignore_changes` on the instances, so adding or removing subnets
  never moves or replaces an existing instance (the round-robin index would otherwise shift the
  writer and readers together). Spec R1 records this as an accepted deviation (O15 explicit
  placement is kept, no input changes). Rebalancing is a manual `terraform apply -replace` per
  instance.
- DB subnet group from caller-owned subnets; cluster parameter group with fixed TLS enforcement
  (`rds.force_ssl` or `require_secure_transport` and `tls_version`) plus caller `parameters`.
- Master password managed by RDS in Secrets Manager with `kms_key_arn` (default), or write-only
  `master_password_wo` with `master_user.password_wo_version`. Terraform floor `>= 1.11.0` for this.
- One KMS-encrypted log group per exported log type, created before the cluster exports to it.
- Enhanced Monitoring role through `security/iam/role`; Performance Insights and Database Insights
  `standard` set on the cluster.
- Native backups (7 days), final snapshot `<cluster_identifier>-final`, retained automated backups,
  deletion protection, IAM database authentication on by default.
- Optional role associations, alarms (`cpu_utilization`, `freeable_memory`, `replica_lag`,
  `acu_utilization`, `volume_bytes_left`), and joining an existing global cluster as primary.
- Outputs including `consumer_policy_json` and `reader_autoscaling_target`.
- Aurora global database through the `global` input (off by default): `cluster = "create"` builds
  the global cluster `<rendered_name>-global` from the primary (`source_db_cluster_identifier`, no
  primary replacement), `cluster = "existing"` joins `identifier` as primary at create, and
  `secondaries` adds up to 10 read-only secondary clusters `<rendered_name>-<region>` with 0 to 16
  instances, their own subnet group, parameter group (TLS enforced), encrypted log groups and a
  per-Region customer managed key. Secondaries use the new `aws.secondary` provider alias with the
  resource-level `region` argument and `for_each` keyed by Region.
- Plan-time checks G1 to G21 for the global database (variables.tf and data.tf), each with a
  negative unit test, and the inline key check per secondary Region.
- Outputs `global_cluster_id`, `global_cluster_arn`, `global_endpoint` and `regional_endpoints`;
  `consumer_policy_json` grants `rds-db:connect` on every secondary too.
- `examples/global` and `docs/architecture.svg`.

### Breaking changes and recreation (consumers plan for these)

- The module declares `configuration_aliases = [aws.secondary]`. Every caller now passes
  `providers = { aws = aws, aws.secondary = aws }` (or a dedicated alias for secondaries); a caller
  without it fails at `terraform init`. Standalone `terraform validate` in the module directory now
  fails with "Provider configuration not present", as for other modules with aliases. Without
  secondaries the plan is unchanged.
- `database.global_cluster_identifier` is removed. Use `global = { cluster = "existing",
  identifier = "<id>" }`. Its checks (managed password, burstable class, version support) moved to
  `global` and apply to `create` too.
- `tags` now allows at most 46 tags together with the 4 governance tags (42 other keys), per
  standard 12; it allowed 46 caller keys before.
- `replication_source_identifier` is added to `ignore_changes` on the primary cluster, so a plan
  after a global switchover never promotes the cluster. The module never sets it, so single-Region
  plans are unchanged.
- Changing a secondary's `region`, the module `name`, `application` or `environment` replaces the
  secondary cluster; removing a secondary destroys it. Secondary `engine_version` changes are
  ignored (upgrade through `modify-global-cluster`).

- New module, so no earlier input or output to break. Recreation is accepted (standard 05): no
  `moved` blocks are written.
- Changing `kms_key_arn`, `database.engine`, `database.database_name`, `master_user.username`, or
  `application`, `environment` or `name` (through the identifier) replaces the cluster. Changing
  `database.engine_version` to a new major version is an in-place upgrade only with
  `maintenance.allow_major_version_upgrade = true`; the parameter group is replaced
  (`create_before_destroy`).
- `availability_zone` on the instances never replaces an instance after create (`ignore_changes`).
- The primary's `global_cluster_identifier` changes after create are ignored (`ignore_changes`):
  `global.cluster = "existing"` works at create only.
- Replacing the cluster fails while `<cluster_identifier>-final` exists from an earlier delete.

### Known issues

- An apply that replaces the parameter group (major version upgrade or engine switch) and also
  removes a reader and a log export type fails with a dependency cycle (the plan succeeds). The
  cycle needs all three changes together; in a mock-provider probe any two apply. Conservative
  advice: apply the upgrade or switch alone first and the shrink later (README, Known caveats).
  Acceptance of this limitation is open for the owner (spec section 10, R16).

- Not confirmed against AWS yet (sandbox run `global_secondary`): `source_region` with a Regional key
  on an encrypted secondary, `port` and backup settings on a secondary, and the destroy order of a
  created global cluster with secondaries.

### Planned (additive)

- Alarms for secondary Regions and global replication lag once `observability/cloudwatch/alarm`
  can target another Region.

- `reader_autoscaling` input and `reader_autoscaling_policy_arns` output once
  `management/auto-scaling` exists. Default off; no existing input or output changes.
- `ssl_min_protocol_version` on aurora-postgresql (and `TLSv1.3` there) after the sandbox run.
