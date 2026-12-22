# Changelog: `database/elasticache/serverless`

Releases are tagged `aws/database/elasticache/serverless/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one ElastiCache serverless cache (Valkey or Memcached) encrypted with the caller's
  KMS key, a default-deny security group on the engine's two ports, IAM-authenticated Valkey users and
  their user group, daily snapshots, optional usage limits and optional CloudWatch alarms.
- Recreation: changing `application`, `environment`, `name`, `engine`, `kms_key_arn`,
  `network.subnet_ids` or `backup.restore_snapshot_arns` replaces the cache and loses its data unless it
  is restored from a snapshot.
- Not in this release: Redis OSS (use Valkey), password users (attach your own group with
  `access.user_group_id`), public endpoints, IPv6.
