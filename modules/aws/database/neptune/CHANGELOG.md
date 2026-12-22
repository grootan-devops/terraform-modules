# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

New module `database/neptune` (Neptune DB clusters; Neptune Analytics is not covered).

### Added

- One encrypted Neptune cluster (`storage_encrypted = true`, caller `kms_key_arn`, `standard`
  storage) with Neptune Serverless (`db.serverless`, 1 to 16 NCUs, default) or a provisioned class.
- A writer (`i1`) and `ha.reader_count` readers (default 1) placed round-robin over the sorted subnet
  AZs at create, with `availability_zone` in `ignore_changes`.
- Neptune subnet group from caller-owned subnets; cluster parameter group with
  `neptune_enable_audit_log = 1`, `neptune_enable_slow_query_log` (`info` when `slowquery` is
  exported, otherwise `disabled`) and the allowlisted `parameters`.
- One KMS-encrypted log group per exported type (`audit` by default), created before the cluster.
- Native backups (7 days), final snapshot `<cluster_identifier>-final`, deletion protection, IAM
  database authentication on by default, optional associated roles.
- Alarms `cpu_utilization`, `freeable_memory`, `volume_bytes_left`, `replica_lag`,
  `ncu_utilization`, `main_request_queue` (off by default).
- Outputs including `consumer_policy_json` (`read` and `write`, never attached).
- Inline key check, engine version and orderable-class lookups, and network checks at plan.

### Recreation risks

- Replaces the cluster: `kms_key_arn`, `database.port`, the storage encryption flag (fixed), and any
  change of `application`, `environment` or `name` (cluster identifier and subnet group name).
- Replaces instances: `application`, `environment` or `name` changes (identifiers); lowering
  `ha.reader_count` destroys the highest instance keys.
- Replaces the parameter group (create-before-destroy): a change of engine family on a major
  upgrade.
- Automated backups are deleted with the cluster; only the final snapshot remains.

### Known issues

- Not yet run against AWS. The sandbox test (`tests/sandbox/integration.tftest.hcl`) confirms the
  alarm `Role` dimensions, log delivery to pre-created encrypted log groups and IAM-signed access.
