# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `database/rds/postgres` to the AWS module standard. No `moved` or `removed`
blocks are provided: read "State migration from the previous release" in the README and plan for
the recreations listed below before upgrading an existing instance.

### Breaking changes

- Provider floor `hashicorp/aws >= 6.75.0`, no upper bound (was `>= 6.0.0, < 7.0.0`). The
  `aws.replica` configuration alias is removed; drop the `providers` mapping from the call.
- `name` is required and the rendered name is always `<application>-<environment>-<name>`.
  `environment` accepts only `dev`, `staging` or `prod`. Governance tags (`Application`,
  `Environment`, `Name`, `ManagedBy = "Terraform"`) now win over caller tags; `ManagedBy` is new.
- Inputs are reshaped into `network`, `ha`, `database`, `storage`, `backup`, `maintenance`,
  `logging`, `monitoring`, `protection` and `alarms`. Removed flat inputs: `engine_version`,
  `instance_class`, `multi_az`, `parameters`, `vpc_id`, `subnet_ids`, `availability_zone`,
  `backup_retention_period`, `monitoring_interval`, `performance_insights_retention_period`,
  `cloudwatch_logs`.
- **`credential` (plain `username` and `password`) is removed.** The master password is now always
  managed by RDS in Secrets Manager, encrypted with `kms_key_arn`. On an existing instance this is
  switched on in place: RDS rotates the password (first rotation within 7 days by default) and
  **the old password stops working**, so clients that use it lose access. Move every client to the
  new `master_user_secret_arn` output before applying.
- The module security group `<rendered>-rds` and the inputs `vpc_id`, `allowed_cidr_blocks`,
  `egress_cidr_blocks` and `publicly_accessible` are removed. The instance moves to the caller's
  groups in `network.security_group_ids`; the old group is destroyed. `publicly_accessible` is
  fixed to `false`.
- `enable_automated_backup_replication`, `automated_backup_replication_kms_key_arn` and the
  `aws_db_instance_automated_backups_replication` resource are removed (cross-Region copies are not supported).
  What happens to the backups already replicated in the destination Region when the replication
  is destroyed was not verified; copy what you need first.
- `kms_key_id` becomes `kms_key_arn` (key ARN only), checked inline (enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same Region and partition). One key now
  encrypts storage, the master secret, Performance Insights and the log groups; the separate
  `cloudwatch_logs.kms_key_arn` is gone. A different key on an existing instance replaces it.
- Log groups move to `observability/cloudwatch/log-group` (`module.log_group["<type>"]`). Their
  names are unchanged, so creation collides with the existing groups: `terraform state rm` the old
  `aws_cloudwatch_log_group.this["<type>"]` and `terraform import` it into
  `module.log_group["<type>"].aws_cloudwatch_log_group.this` before applying. Retention is now one
  `logging.retention_in_days` (default 90) and the log groups no longer set deletion protection.
- The two log metric filters (`*-error-warning-fatal-panic`, `*-auth-failures`) and the two query
  definitions (`RDS/<rendered>/RecentErrors`, `RDS/<rendered>/SlowQueries`) are removed and
  destroyed.
- The Enhanced Monitoring role `<rendered>-monitoring-role` and its `AmazonRDSEnhancedMonitoringRole`
  attachment are replaced by `security/iam/role` (`<rendered>-monitoring`), with an inline policy
  limited to the `RDSOSMetrics` log group and a trust policy scoped by `aws:SourceAccount` and
  `aws:SourceArn`. The role is created only when `monitoring.enhanced_interval > 0`.
- The parameter group is renamed `<identifier>-<family>` (was `<rendered>-postgres`) and replaced
  (`create_before_destroy`). The family comes from the engine version data source. Caller
  parameters are a map keyed by name and default to `apply_method = "pending-reboot"` (was
  `immediate`). `rds.force_ssl` is module-fixed (`1`, `immediate`) and rejected as caller input.
- The subnet group keeps the `<identifier>-sng` name; its description and tags change.
- Defaults: `storage.max_allocated` 1000 becomes 100; `backup.retention_in_days` is optional
  (default 7, was required); `monitoring.*` are optional (interval 60, Performance Insights 7 days);
  the backup window `00:00-03:00` and maintenance window `sun:03:00-sun:06:00` are no longer fixed
  (null lets AWS pick; set `backup.window` and `maintenance.window` to keep them). `network_type`
  is no longer set (AWS default `IPV4`).
- The final snapshot identifier is deterministic, `<identifier>-final` (was
  `final-snapshot-<rendered>-<timestamp>` with `ignore_changes`); `protection.final_snapshot_identifier`
  overrides it. `ignore_changes` on `password` is gone.
- Outputs: `id` now returns the DbiResourceId (was the identifier; the identifier is `name`).
  `username` is renamed `master_username`. `address` and `port` stay.
- Identifier: unchanged for rendered names of 63 characters or fewer. Longer names (an error
  before) become the first 57 characters with trailing hyphens trimmed, a hyphen and a 5-character
  MD5 hash.
- `tests/unit.tftest.hcl` is rewritten.

### Added

- Outputs `arn`, `name`, `endpoint`, `kms_key_arn`, `role_arn`, `master_user_secret_arn`,
  `log_group_arns`, `db_subnet_group_name`, `parameter_group_name`, `alarm_arns`.
- Alarms through `observability/cloudwatch/alarm`, off by default: `cpu_utilization`,
  `free_storage_space`, `freeable_memory`, `database_connections`, `read_latency`,
  `write_latency`, `maximum_used_transaction_ids`.
- Inputs for `db_name`, `iam_authentication`, port, storage type, IOPS, throughput, dedicated log
  volume, backup and maintenance windows, upgrade switches, Extended Support (default off),
  Database Insights mode, deletion safeguards and `permissions_boundary_arn`.
- Plan-time validation of every input, the inline key check, engine version availability and
  export support, and subnet and security group placement.
  Storage checks include the IOPS per GiB bounds by type (io1 at most 50, io2 at most 500), the
  0.5 IOPS per GiB floor against `max_allocated` with autoscaling on, and the gp3 cap of 0.25 MiBps
  of throughput per IOPS.
- `examples/minimal`, `examples/complete`, a plan-only composition test
  (`tests/compositions/rds-network`) and a sandbox integration test (`tests/sandbox`).
