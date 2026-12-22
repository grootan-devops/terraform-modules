# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `database/dsql` (Aurora DSQL), built to the AWS module standard and validated
against `hashicorp/aws` 6.75.0 with Terraform 1.17.3 (mock-provider unit tests).

### Added

- `aws_dsql_cluster.this` encrypted with the caller's required `kms_key_arn` (ARN or key ID;
  the cluster receives the key ARN read back by the inline key check, never
  `AWS_OWNED_KMS_KEY`). Deletion protection on and `force_destroy` off by default (`cluster`).
- `multi_region` (default null): witness Region and at most one peer cluster ARN;
  `aws_dsql_cluster_peering.this["this"]` when a peer is set. Plan-time checks on the witness
  Region pattern, the peer ARN pattern, the peer count, and the peer and witness Regions against
  the current Region.
- `access`: `aws_dsql_cluster_policy.this["this"]` denies `dsql:DbConnect` and
  `dsql:DbConnectAdmin` outside a VPC by default, or outside `allowed_vpc_ids`;
  `public_endpoint_allowed = true` attaches no policy.
- `alarms` through `observability/cloudwatch/alarm`, off by default: `occ_conflicts`,
  `query_timeouts`, `total_dpu`, `connection_count`. The module call has no `count` (standard
  05); it receives an empty alarm map when `alarms.create = false`.
- `tags` rejects keys with the reserved `aws:` prefix at plan time.
- `backup` (off by default; `backup.create = true` turns it on) through the child module `storage/backup`
  (`source = "../../storage/backup"`): vault `<application>-<environment>-<name>` encrypted with
  `kms_key_arn` or an existing vault, one daily rule (35 days), selection `dsql` naming the cluster
  ARN, optional cross-Region copy. `permissions_boundary_arn` for the backup role. With
  `backup.create = true`, `application` and `name` must be `[A-Za-z0-9_-]` (vault and plan names).
  The off default follows the module owner's decision under a standard 03 section 3.2 waiver
  (recorded in the README spec deviations).
- Outputs `id`, `arn`, `name`, `kms_key_arn`, `endpoint` (`<id>.dsql.<region>.on.aws`, built from
  the identifier and the Region), `backup_plan_arn`, `backup_vault_arn`,
  `vpc_endpoint_service_name`, `encryption_status`, `peer_cluster_arns`, `alarm_arns`.
- `examples/minimal`, `examples/complete`, unit tests, and a sandbox test (written, not run).

### Not in this release

- Point-in-time recovery (not exposed by provider 6.75.0). AWS Backup covers the cluster only when
  `backup.create = true`; a default cluster has no recovery point. See the README section Backup
  and recovery.
- CDC streams (`aws_dsql_stream`), VPC endpoints, consumer IAM policies, three-Region peer sets.

### Recreation notes

- Changing `multi_region.witness_region`, or switching between single-Region and multi-Region,
  replaces the cluster. Changing `peer_cluster_arns` after peering replaces the peering resource.
- Changing `application`, `environment` or `name` replaces the backup vault, plan, selection and
  role; changing `kms_key_arn` replaces the backup vault. A vault that holds recovery points cannot
  be destroyed until they are deleted.
