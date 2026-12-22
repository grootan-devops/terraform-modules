# AWS ElastiCache Serverless Module

Creates one Amazon ElastiCache serverless cache for Valkey or Memcached, with its default-deny security
group, IAM-authenticated Valkey users, daily snapshots, optional usage limits and optional CloudWatch
alarms. Encryption at rest (caller's customer managed key) and in transit (TLS) are always on.

This is the only Memcached module in the repository: node-based Memcached cannot use a customer managed
key. For predictable load, shard control, log delivery or durability settings, use the node-based
[`database/elasticache/valkey`](../valkey/README.md) module.

### Architecture & Managed Resources

```text
 client roles ── elasticache:Connect (connect_policy_json, Valkey only) ──┐
 client SGs / CIDRs ── TCP 6379+6380 or 11211+11212 ──► security group ───┤
                                                                          ▼
            aws_elasticache_serverless_cache (TLS, CMK at rest, 2 or 3 AZs)
              │ user group + IAM users (Valkey)   │ daily snapshots
              └ CloudWatch metrics ──► alarm child (alarms.create)
```

| Resource | Count | Purpose |
| --- | --- | --- |
| `aws_elasticache_serverless_cache` | 1 | The cache |
| `aws_security_group` | 1 | Default deny, no egress |
| `aws_vpc_security_group_ingress_rule` | 2 per `network.ingress_*` entry | One rule for each engine port |
| `aws_elasticache_user` | one per `access.users` key | IAM-authenticated Valkey user |
| `aws_elasticache_user_group` | 0 or 1 | Holds the module's users |
| Alarms (`observability/cloudwatch/alarm`) | when `alarms.create` | See the alarm table |

- Owned: the resources above. Referenced: the KMS key, the VPC and subnets, client security groups, an
  existing user group (`access.user_group_id`) and the alarm topic.
- Names: `<application>-<environment>-<name>`, hash-truncated to 40 characters. The full name stays in
  the `Name` tag.
- Ports: Valkey uses 6379 and 6380, Memcached 11211 and 11212. The second port serves low-latency,
  eventually consistent reads. Clients need security group egress on both.
- HA: AWS spreads the cache over the Availability Zones of `network.subnet_ids` and replaces failed
  capacity itself. The subnets must be in different zones.
- Cost: with `usage_limits` unset the cache scales without a cap, and so does the bill. Set maximums
  outside experiments. Minimums are billed even when idle.
- Backup: daily snapshots, 7 days by default, encrypted with the same key. AWS Backup does not support
  ElastiCache, so there is no `backup_plan_arn`. To restore, create a new cache with
  `backup.restore_snapshot_arns`.
- Logging: serverless caches have no slow log or engine log delivery.

Alarms (namespace `AWS/ElastiCache`, dimension `clusterId`, 3 of 5 one-minute periods):

| Key | Metric | Default threshold |
| --- | --- | --- |
| `throttled_cmds` | `ThrottledCmds` (Sum) | 1 |
| `bytes_used` | `BytesUsedForCache` (Maximum) | 80% of `usage_limits.data_storage_gb.maximum`; off when unset |
| `ecpu` | `ElastiCacheProcessingUnits` (Sum) | 80% of `usage_limits.ecpu_per_second.maximum` over a minute; off when unset |
| `evictions` | `Evictions` (Sum) | off until set |
| `curr_connections` | `CurrConnections` (Maximum) | off until set |
| `read_latency`, `write_latency` | `SuccessfulReadRequestLatency`, `SuccessfulWriteRequestLatency` (Average, microseconds) | off until set |

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account, partition and Region). If the key is disabled or deleted, the cache
  becomes inaccessible.
- TLS is always on for serverless caches and cannot be turned off.
- **Valkey** needs `access`: each user authenticates with an IAM token and is read-only until you set an
  `access_string`. Attach `connect_policy_json` to the client roles. For password users, create the group
  elsewhere and pass `access.user_group_id`; no password enters this module.
- **Memcached has no authentication.** Every client the security group admits can read and write all data.
  Keep `network.ingress_*` narrow and do not share the cache between trust zones.
- The security group denies everything except the engine's ports from the listed sources. `/0` is rejected
  and the endpoint is always private (`connection_type = "vpc"`).
- The module creates no IAM role, so it has no `permissions_boundary_arn`.
- The cache name can appear in public Certificate Transparency logs: no secrets or customer names.
- Key policy statement for the caller's `security/kms` key: the role that runs Terraform needs
  `kms:CreateGrant`, `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey*` and `kms:ReEncrypt*`, with
  `kms:ViaService` set to `elasticache.<region>.amazonaws.com` and `dax.<region>.amazonaws.com`.
- Sources: [encryption at rest](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/at-rest-encryption.html),
  [IAM authentication](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth-iam.html),
  [Memcached serverless metrics](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-metrics-events.memcached.html).

#### Known caveats

- **No final snapshot.** The provider resource has no final snapshot setting. Take a manual snapshot
  before a destroy or a replacement.
- **Memcached snapshots.** The ElastiCache API reference lists snapshots for serverless Memcached; the
  provider documentation lists only Valkey and Redis OSS. The module sends the setting for both engines.
  This has not been tested against AWS.
- **Memcached alarm dimension.** AWS documents `clusterId` for Valkey serverless metrics. The module uses
  it for Memcached too. Check that the alarms receive data after the first apply.
- **Zones.** Serverless caches are not offered in every Availability Zone. An unsupported zone fails at
  apply, not at plan.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

Child module: `observability/cloudwatch/alarm` (same release).

## Usage Examples

### Minimal Working Example

```hcl
module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "session"
  kms_key_arn = module.kms.arn

  network = {
    vpc_id                     = module.vpc.id
    subnet_ids                 = module.vpc.subnet_ids["private"]
    ingress_security_group_ids = { api = module.api.security_group_id }
  }

  access = {
    users = { api = {} }
  }
}
```

For Memcached, set `engine = "memcached"` and leave out `access`.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf): a Valkey cache with limits, two users and
alarms, and a Memcached cache.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | First part of the rendered name. | `string` | **Required** | Yes |
| environment | dev, staging or prod. | `string` | **Required** | Yes |
| name | Last part of the rendered name. | `string` | **Required** | Yes |
| kms_key_arn | Customer managed key ARN for the cache and its snapshots. | `string` | **Required** | Yes |
| network | VPC, 2 or 3 subnets, and allowed client security groups and CIDRs. | `object({...})` | **Required** | Yes |
| access | Valkey users, or an existing user group. Null for Memcached. | `object({...})` | `null` | For Valkey |
| engine | `valkey` or `memcached`. | `string` | `"valkey"` | No |
| major_engine_version | 7, 8 or 9 for Valkey; 1.6 for Memcached. Null means 8 or 1.6. | `string` | `null` | No |
| usage_limits | Minimum and maximum storage (GB) and ECPUs per second. | `object({...})` | `{}` | No |
| backup | Snapshot retention, daily time and restore source. | `object({...})` | `{}` | No |
| alarms | Alarm switch, topic, disabled keys and thresholds. | `object({...})` | `{}` | No |
| tags | Caller tags (at most 46). | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Cache ID. | No |
| arn | Cache ARN. | No |
| name | Cache name. | No |
| endpoint, port | Address and port for reads and writes. | No |
| reader_endpoint, reader_port | Address and port for low-latency reads. | No |
| security_group_id | Module-owned security group. | No |
| user_group_id | Attached user group, or null. | No |
| user_ids, user_arns | User key to ID and ARN. | No |
| connect_policy_json | Client IAM policy, or null. | No |
| alarm_arns | Alarm key to ARN. | No |
| kms_key_arn | Caller's key ARN, read back. | No |
