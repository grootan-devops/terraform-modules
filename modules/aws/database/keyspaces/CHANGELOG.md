# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `database/keyspaces` (tag `aws/database/keyspaces/v0.1.0` when released).

### Added

- One keyspace `<application>_<environment>_<name>` (single-Region) and tables keyed by table name.
- Every table on-demand (`PAY_PER_REQUEST`), PITR on, encrypted with the required `kms_key_arn`
  (inline key check: enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's
  account).
- `reader_policy_json` and `writer_policy_json` outputs for roles the caller builds.
- Alarms per table (off by default): `system_errors`, `read_throttle_events`,
  `write_throttle_events`, `storage_partition_throughput_exceeded`.
- Plan-time checks on names, columns, keys, static columns and TTL.

### Recreation notes

- Removing a column or changing a partition key, clustering key, `order_by` or static column
  replaces the table. Record each such change here with the table key.
- Changing `application`, `environment` or `name` replaces the keyspace and all its tables.
