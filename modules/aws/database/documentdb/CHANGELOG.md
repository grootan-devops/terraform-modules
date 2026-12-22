# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

New module `database/documentdb`.

### Added

- One encrypted, instance-based DocumentDB cluster on engine 5.0 or 8.0 with `ha.instance_count`
  instances (default 3), encrypted with the caller's `kms_key_arn` and checked inline at plan.
- Subnet group, cluster parameter group (`tls`, `audit_logs`, `profiler` plus `parameters`) and a
  module security group with one ingress rule per client security group, no egress.
- Write-only master password (`master_password` ephemeral, `master_password_version`); Terraform
  floor `>= 1.11.0`.
- Audit (default) and profiler log groups through `observability/cloudwatch/log-group`, created
  before the cluster.
- Native backups (7 days), deletion protection and final snapshot `<cluster_identifier>-final`.
- Restore from a cluster snapshot through `restore`.
- Optional alarms through `observability/cloudwatch/alarm`: `cpu_utilization`, `freeable_memory`,
  `connections_used_percent` (metric math), `free_local_storage`, `low_mem_throttled` per instance;
  `replica_lag` and `volume_bytes_used` per cluster.

### Deviations from the spec

- `network.port` is 1150 to 65535, not 1 to 65535: the provider rejects ports below 1150.
- `master_password` must be null when `restore` is set: the provider requires
  `master_password_wo_version` exactly when `master_password_wo` is set, and the module cannot test
  an ephemeral value to drop the version.
- The orderable-class postcondition checks that the class is offered in enough subnet AZs; the
  lookup itself fails when the class is not orderable for the engine version.
