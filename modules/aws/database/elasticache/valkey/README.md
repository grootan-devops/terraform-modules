# AWS ElastiCache Valkey Module

Creates one node-based Amazon ElastiCache for Valkey replication group with its subnet group,
parameter group, default-deny security group, RBAC users and user group, CloudWatch Logs delivery,
native snapshots and optional CloudWatch alarms. Encryption at rest (caller's customer managed key)
and in transit (TLS required) are always on. Clients reach the cache through `endpoint` (and
`reader_endpoint` with cluster mode disabled) and authenticate as an RBAC user with an IAM token or a
password.

### Architecture & Managed Resources

![database/elasticache/valkey architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). Data flow in text form:

```text
 client roles ── elasticache:Connect (connect_policy_json) ──┐
 client SGs / CIDRs ── TCP 6379 ──► security group (module) ─┤
                                                            ▼
            aws_elasticache_replication_group (engine valkey, TLS required, CMK at rest)
              │ subnet group (module)   │ parameter group (module)   │ user group + users (module)
              │ log delivery ──► log-group child ×2 (/aws/vendedlogs/elasticache/<name>/<type>)
              │ CloudWatch metrics ──► alarm child (alarms.create)
              └ events ──► notification_topic_arn (optional, unencrypted SNS only)
```

Owned resources (created and destroyed with the module):

| Resource | Count | Notes |
| --- | --- | --- |
| `aws_elasticache_replication_group.this` | 1 | Engine fixed `valkey`, port 6379, IPv4. |
| `aws_elasticache_subnet_group.this` | 1 | From `network.subnet_ids`. |
| `aws_elasticache_parameter_group.this` | 1 | Name `<id>-<family>`, `create_before_destroy`; sets `cluster-enabled`. |
| `aws_security_group.this` | 1 | Default deny; standalone rules only. |
| `aws_vpc_security_group_ingress_rule.sg`, `.cidr` | one per `network.ingress_*` entry | TCP 6379. |
| `aws_vpc_security_group_ingress_rule.self`, `aws_vpc_security_group_egress_rule.self` | 1 each | TCP 6379 between cache nodes. |
| `aws_elasticache_user.this` | one per `access.users` key | Absent with `access.user_group_id`. |
| `aws_elasticache_user_group.this` | 0 or 1 | Absent with `access.user_group_id`. |
| `module.log_group` (`observability/cloudwatch/log-group`) | one per enabled log type | Encrypted with `kms_key_arn`, retention set, resource policy for `delivery.logs.amazonaws.com`. |
| `module.alarm` (`observability/cloudwatch/alarm`) | 1 call | Creates alarms only when `alarms.create = true`. |

Referenced, not owned: the KMS key (`kms_key_arn`), the VPC and subnets (`network`), client
security groups, an existing user group (`access.user_group_id`), the SNS topics
(`notification_topic_arn`, `alarms.sns_topic_arn`).

Not created: a KMS key, key policy, alias or grant; an IAM role or policy resource; a VPC or subnet;
an SNS topic; an AWS Backup vault, plan or selection; a Global Datastore; a serverless cache; a
Memcached cluster; reserved cache nodes. No account-wide or Region-wide setting is managed: not the
service-linked role `AWSServiceRoleForElastiCache` (AWS creates it), service updates, Service Quotas,
reserved nodes, EventBridge rules for ElastiCache events, the AWS Backup opt-in, or CloudWatch Logs
account-level resource policies (the log groups use log-group-scoped policies).

**Topology.** `topology.cluster_mode = "disabled"` (default) gives one shard of
`1 + replicas_per_shard` nodes; `endpoint` is the primary endpoint and `reader_endpoint` the reader
endpoint. `"enabled"` gives `shards` shards; `endpoint` is the configuration endpoint and
`reader_endpoint` is null. Switching cluster mode on an existing cache is not supported in place
(the `compatible` step is not exposed): restore a snapshot into a new cache instead.

**Node-based or serverless.** This module is node-based only. Use the sibling serverless module
(plan row 2.9b, `database/elasticache/serverless`) for spiky or unknown load; use this one for
predictable load, reserved capacity, shard control, log delivery, a reader endpoint and SNS events.
Serverless has no log delivery and no SNS topic argument.

**Memcached.** No node-based Memcached module exists: `aws_elasticache_cluster` has no at-rest
encryption or KMS argument, and AWS supports Memcached at-rest encryption on serverless only, so it
cannot meet the mandatory-CMK rule. Serverless Memcached belongs to the serverless module.

### Security & Compliance Guardrails

- **Encryption at rest** is fixed on with the caller's customer managed key (`kms_key_id` = the ARN
  read back by the inline key check in `data.tf`). The key must be enabled, customer managed,
  `SYMMETRIC_DEFAULT` with usage `ENCRYPT_DECRYPT`, in the caller's account, partition and Region.
  Snapshots use the same key; the log groups use it too. Changing the key replaces the cache. If the
  key is disabled or deleted, or its grant revoked, the cache becomes inaccessible and cannot be
  recovered (AWS); the check catches a bad key at plan only.
- **Encryption in transit** is fixed on with `transit_encryption_mode = "required"`: clients must use
  TLS. IAM authentication also needs TLS.
- **Authentication is RBAC only.** No AUTH token. Each user authenticates with IAM (default: clients
  sign a 15-minute token; attach `connect_policy_json` to their roles) or a password. Passwords come
  from the ephemeral, sensitive `user_passwords` input and go to the write-only `passwords_wo`
  argument: never in plan or state. Pass an ephemeral value (for example
  `ephemeral "aws_secretsmanager_secret_version"`), not a literal; the module cannot enforce that.
  Rotate by changing the value and bumping `password_version`. The default access string is
  read-only (`on ~* -@all +@read`); write access is an explicit opt-in. A Valkey user group needs no
  `default` user.
- **Network.** The module-owned security group denies everything except TCP 6379 from the listed
  client security groups and IPv4 CIDRs (`/0` is rejected) and node-to-node traffic. With both
  ingress maps empty no client can connect. No public exposure option exists.
- **Logging** is on by default: slow log and engine log to KMS-encrypted log groups with 30 days
  retention. Engine logs redact sensitive data (AWS).
- **IAM.** The module creates no role, so it has no `permissions_boundary_arn`; it writes no
  guardrail. `connect_policy_json` grants only `elasticache:Connect` on this replication group and
  each IAM user; no `*`.
- **Names are public.** The cache name can appear in public Certificate Transparency logs (AWS
  in-transit encryption page): no secrets or customer names in `application` or `name`.
- **Events.** ElastiCache cannot publish to an encrypted SNS topic (AWS managed key or CMK), and
  `integration/sns` always encrypts. `notification_topic_arn` therefore takes any standard topic in
  the same account and Region, and the module cannot verify its encryption. Leave it null and route
  ElastiCache events through EventBridge to an encrypted topic.
- AWS security guidance: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/SecurityPillar.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 (write-only `passwords_wo`, ephemeral `user_passwords`) |
| hashicorp/aws | >= 6.75.0 |

Designed and validated against `hashicorp/aws` 6.75.0 and Terraform 1.16.0 (`fmt`, `validate`,
unit tests with mock providers, the composition and both examples; no AWS calls). The ephemeral
`user_passwords` input, its validations that read `access`, and the write-only `passwords_wo`
argument behave the same on 1.16.0 as on 1.17.3. Child modules:
`observability/cloudwatch/log-group`, `observability/cloudwatch/alarm` (same release).

## Usage Examples

### Minimal Working Example

```hcl
module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/valkey?ref=<version>"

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

Six inputs are required (`access` included, because RBAC is mandatory). The result is a two-node
Valkey 9.2 cache (`cache.t4g.small`, Multi-AZ, automatic failover), one read-only IAM user, slow and
engine logs, 7-day snapshots and no alarms. See `examples/minimal`.

### Complete Production Example

```hcl
ephemeral "aws_secretsmanager_secret_version" "legacy_password" {
  secret_id = "orders/prod/session-cache/legacy"
}

module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/valkey?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "session"
  kms_key_arn = module.kms.arn

  network = {
    vpc_id                     = module.vpc.id
    subnet_ids                 = module.vpc.subnet_ids["private"]
    ingress_security_group_ids = { api = module.api.security_group_id, worker = module.worker.security_group_id }
  }

  node_type  = "cache.r7g.large"
  topology   = { cluster_mode = "enabled", shards = 3, replicas_per_shard = 2 }
  durability = "async"
  parameters = { "maxmemory-policy" = "volatile-lru", "reserved-memory-percent" = "25" }

  access = {
    users = {
      api    = { access_string = "on ~session:* -@all +@read +@write -@dangerous" }
      worker = { access_string = "on ~session:* -@all +@read" }
      legacy = { authentication = "password", password_version = 1, access_string = "on ~legacy:* -@all +@read" }
    }
  }
  user_passwords = { legacy = ephemeral.aws_secretsmanager_secret_version.legacy_password.secret_string }

  logging     = { retention_in_days = 90 }
  backup      = { retention_days = 14, window = "02:00-03:00" }
  maintenance = { window = "sun:04:00-sun:05:00" }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { evictions = 1, curr_connections = 5000 }
  }
}
```

`examples/complete` also creates the key (with the statements below) and the VPC.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of `<application>-<environment>-<name>`. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name. `^[a-z0-9]+(-[a-z0-9]+)*$`; rendered name at most 200 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN or key ID for the cache, snapshots and log groups. Same account, partition and Region. No aliases. Changing it replaces the cache. | `string` | **Required** | Yes |
| `network` | `vpc_id`, `subnet_ids` (2+ in 2+ AZs with Multi-AZ), `ingress_security_group_ids` (label to `sg-`), `ingress_cidr_ipv4` (label to IPv4 CIDR, no `/0`), `additional_security_group_ids`. | `object({...})` | **Required** | Yes |
| `access` | Exactly one of `users` (key to `{ access_string, authentication = iam\|password, password_version }`, at most 100) or `user_group_id`. | `object({...})` | **Required** | Yes |
| `tags` | Caller tags, at most 46, no `aws:` prefix. Mandatory tags win. | `map(string)` | `{}` | No |
| `engine_version` | `7.2`, `8.<minor>` or `9.<minor>`; family derived. | `string` | `"9.2"` | No |
| `node_type` | `cache.<family>.<size>`, family in r8g, r8gd, r7g, r7gd, r6g, r6gd, r5, r4, m8g, m7g, m6g, m5, m4, t4g, t3, c8gn, c7gn. `*gd` turns on data tiering. | `string` | `"cache.t4g.small"` | No |
| `topology` | `cluster_mode` (`disabled`\|`enabled`), `shards` (1 to 500; 1 when disabled), `replicas_per_shard` (0 to 5). | `object({...})` | `{}` (disabled, 1 shard, 1 replica) | No |
| `ha` | `multi_az`: Multi-AZ and automatic failover. Needs 1+ replica and 2+ AZs. | `object({...})` | `{}` (`multi_az = true`) | No |
| `durability` | `default`, `async`, `sync`, `disabled` or null. Cluster mode enabled and Valkey 9+; the first three also need r8g/r7g/r6g/m8g/m7g/m6g/c8gn/c7gn, Multi-AZ and 1+ replica. ForceNew. | `string` | `null` | No |
| `parameters` | Custom parameters; `cluster-enabled` is reserved. | `map(string)` | `{}` | No |
| `user_passwords` | Ephemeral, sensitive. Key per password user; 16 to 128 characters without `,` `"` `/` `@`. | `map(string)` | `{}` | No |
| `logging` | `slow_log`, `engine_log` (bool), `log_format` (`json`\|`text`), `retention_in_days` (CloudWatch value, 0 = never expire). | `object({...})` | `{}` (both on, `json`, 30 days) | No |
| `backup` | `retention_days` (1 to 35), `window` (`hh24:mi-hh24:mi`, 60+ min), `final_snapshot`, `final_snapshot_name`, `restore_snapshot_name`. | `object({...})` | `{}` (7 days, final snapshot on) | No |
| `maintenance` | `window` (`ddd:hh24:mi-ddd:hh24:mi`, 60+ min), `auto_minor_version_upgrade`, `apply_immediately`. | `object({...})` | `{}` (AWS window, upgrades on, apply immediately) | No |
| `notification_topic_arn` | Unencrypted SNS standard topic in the same account and Region for ElastiCache events. | `string` | `null` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled` (kinds or single alarm keys of the configured topology), `thresholds` (kind or single alarm key to number; a key wins over its kind). `topology` must be known at plan when `create = true`. | `object({...})` | `{}` (off) | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Replication group ID. | No |
| `arn` | Replication group ARN. | No |
| `name` | Rendered replication group ID (hash-truncated to 40 characters). | No |
| `kms_key_arn` | The caller's key ARN, read back by the key check. Never null. | No |
| `endpoint` | Primary endpoint (cluster mode disabled) or configuration endpoint (enabled). | No |
| `reader_endpoint` | Reader endpoint; null with cluster mode enabled. | No |
| `port` | 6379. | No |
| `security_group_id` | Module-owned security group. | No |
| `subnet_group_name` | Module-owned subnet group. | No |
| `parameter_group_name` | Module-owned parameter group. | No |
| `user_group_id` | Attached user group (created or supplied). | No |
| `user_ids` | Map of `access.users` key to user ID (the user name to authenticate with). `{}` with `user_group_id`. | No |
| `user_arns` | Map of `access.users` key to user ARN. `{}` with `user_group_id`. | No |
| `connect_policy_json` | IAM policy: `elasticache:Connect` on the cache and each IAM user. Null without IAM users. | No |
| `log_group_arns` | Map `slow_log`/`engine_log` to log group ARN. `{}` when off. | No |
| `log_group_names` | Map `slow_log`/`engine_log` to log group name. `{}` when off. | No |
| `autoscaling_resource_id` | `replication-group/<id>` for Application Auto Scaling. Null with cluster mode disabled. | No |
| `alarm_arns` | Map of alarm key to ARN. `{}` when alarms are off. | No |

## Defaults

The same in every environment; nothing depends on `environment`.

| Concern | Default |
| --- | --- |
| Engine | Valkey 9.2, `cache.t4g.small` |
| Topology and HA | Cluster mode disabled, one primary plus one replica, Multi-AZ and automatic failover on |
| Encryption | At rest with `kms_key_arn`; in transit required |
| Access | RBAC; users default to IAM authentication and read-only access |
| Network | Default deny; no public exposure |
| Logging | Slow and engine logs on, JSON, 30 days |
| Backup | Daily snapshots kept 7 days, final snapshot `<id>-final` on destroy |
| Maintenance | AWS-chosen window, auto minor upgrades on, `apply_immediately = true` |
| Alarms | Off |

`apply_immediately = true` is the default because AWS applies log delivery changes only immediately
(Log_delivery page). Parameter or version changes then apply at once and can cause a brief failover.

## Alarm keys

Off by default. With `alarms.create = true` the module creates one alarm per kind and node in
namespace `AWS/ElastiCache`, dimensions `CacheClusterId` (member cluster) and `CacheNodeId = 0001`.
Keys are `<kind>_<node suffix>`: `cpu_utilization_001`, `cpu_utilization_002` with cluster mode
disabled; `cpu_utilization_0001_001` (shard 1, node 1) with cluster mode enabled. Each alarm uses 5
of 5 one-minute periods and `treat_missing_data = notBreaching`. `alarms.disabled` takes a kind
(skips it on every node) or a single key (skips that node only). `alarms.thresholds` takes the same
entries: a kind sets the threshold on every node, a key sets it on that node only, and a key wins over
its kind (`{ cpu_utilization = 80, cpu_utilization_002 = 60 }`). A threshold on a key also turns on
`evictions` or `curr_connections` for that node only. In both maps a key that the configured topology
does not produce (an unknown node, or a cluster-mode-enabled key on a disabled topology and the
reverse) fails validation.

`topology` must be known at plan when `alarms.create = true`: the alarm keys are built from it and
are the `for_each` keys of the alarm child, so a `topology` value computed during apply fails the
plan.

| Kind | Metric | Statistic, comparison | Default threshold |
| --- | --- | --- | --- |
| `cpu_utilization` | `CPUUtilization` | Average, `>=` | 90 (%). For 2 vCPUs or fewer use 90 divided by the core count. |
| `engine_cpu_utilization` | `EngineCPUUtilization` | Average, `>=` | 90 (%) |
| `database_memory_usage` | `DatabaseMemoryUsagePercentage` | Average, `>=` | 80 (%) |
| `freeable_memory` | `FreeableMemory` | Average, `<` | 104857600 (100 MiB) |
| `evictions` | `Evictions` | Sum, `>=` | none: created only where a threshold is set (`evictions` or a key such as `evictions_001`) |
| `curr_connections` | `CurrConnections` | Average, `>=` | none: created only where a threshold is set (`curr_connections` or a key such as `curr_connections_001`) |
| `replication_lag` | `ReplicationLag` | Average, `>=` | 30 (seconds); primaries report no data |
| `traffic_management_active` | `TrafficManagementActive` | Maximum, `>=` | 1 |
| `authentication_failures` | `AuthenticationFailures` | Sum, `>=` | 1 |
| `key_authorization_failures` | `KeyAuthorizationFailures` | Sum, `>=` | 1 |
| `command_authorization_failures` | `CommandAuthorizationFailures` | Sum, `>=` | 1 |

Alarm count is kinds times nodes (9 times 2 = 18 by default; 9 times 18 = 162 for 3 shards with 2
replicas). Each alarm is billed, and alarms count against the CloudWatch alarm quota. Member IDs
come from the configured topology, not from AWS: a replica added outside Terraform (for example by
Application Auto Scaling) is not alarmed until the next apply. `alarms.create = true` without
`alarms.sns_topic_arn` raises a `check` warning.

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`.
AWS documents only one condition for ElastiCache: `kms:ViaService` must include both
`elasticache.<region>.amazonaws.com` and `dax.<region>.amazonaws.com`. The KMS actions and the
service principal statement below are inferred, not documented; the sandbox test confirms them.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | The role that runs Terraform | `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt`, `kms:GenerateDataKey*`, `kms:ReEncrypt*` | `kms:ViaService` = `elasticache.<region>.amazonaws.com`, `dax.<region>.amazonaws.com`; `kms:CallerAccount` = `<account>` | `key_user_arns` (broader, no `ViaService`), or the role's IAM policy with the conditions |
| KP2 | `elasticache.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey`, `kms:CreateGrant` | `aws:SourceAccount` = `<account>` (the cache ARN does not exist before the key is used, so no `aws:SourceArn`) | `service_principals.elasticache = { service = "elasticache.amazonaws.com", actions = [...], source_accounts = ["<account>"] }` |
| KP3 | `logs.<region>.amazonaws.com`, one entry per log group | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/vendedlogs/elasticache/<application>-<environment>-<name>/slow-log` (and `/engine-log`) | `service_principals.logsslow`, `service_principals.logsengine` with `encryption_context = { "aws:logs:arn" = "<exact ARN>" }` (see the log-group module README) |

Client roles need no key permission (AWS documents no client KMS use). AWS creates one grant per
cache and one per snapshot; automatic key rotation is fine, manual rotation is not supported.
When a key policy names a role created in the same apply, the first apply can fail with an invalid
principal error (IAM eventual consistency): run the apply again.

## Backup and recovery

- **Native snapshots, not AWS Backup.** The AWS Backup feature-availability page does not list
  ElastiCache, so the module creates no vault, plan or selection and has no `backup_plan_arn`
  (exemption, standard 03 section 3.2). Retention control: `backup.retention_days` (default 7, 1 to
  35; 0 would turn backups off and is rejected).
- Daily automatic snapshots start in `backup.window` (or an AWS-chosen window). They consume memory
  and can affect performance; set `reserved-memory-percent` through `parameters`.
- **Final snapshot** on destroy (default on), named `backup.final_snapshot_name` or `<id>-final`.
  A snapshot left with that name by an earlier destroy blocks the next destroy: delete it or set a
  new `final_snapshot_name`.
- **Restore procedure.** Create a new cache from a snapshot with `backup.restore_snapshot_name`
  (ForceNew: setting it on an existing cache replaces the cache). AWS cannot restore into an
  existing cache. Steps: take a manual snapshot (or use the final one), create a new module call with
  `restore_snapshot_name`, point clients at its `endpoint`, then remove the old call. Schedule a
  restore test.
- Cross-Region snapshot copy has no provider resource at 6.75.0 and is out of scope.

## High availability and resilience

- Default: one replica, Multi-AZ and automatic failover. Multi-AZ needs subnets in at least two
  AZs (checked at plan from the subnets). Cluster mode enabled always has automatic failover.
- Failover promotes a replica; the primary and configuration endpoints follow it. Clients must
  reconnect and retry on connection errors.
- **Auto Scaling** is not built in. Application Auto Scaling supports cluster mode enabled only
  (`elasticache:replication-group:NodeGroups` and `:Replicas`, resource ID
  `autoscaling_resource_id`). A later additive input will let Terraform ignore the scaled counts.
- **Global Datastore** is not managed. A cross-Region module consumes `id` as
  `primary_replication_group_id`. Constraints: node-based only, same account, up to two secondary
  Regions, a key in each Region, auto minor version upgrade off on join, engine and parameters then
  managed by the global group, no `durability`, data tiering or Auto Scaling, no automatic
  cross-Region failover.

## Failure modes

| What fails | Module behaviour | Operator action |
| --- | --- | --- |
| Primary node | Automatic failover to a replica (Multi-AZ) | Watch `replication_lag`; clients reconnect |
| Memory full | `database_memory_usage`, `evictions` alarms | Review TTLs and `maxmemory-policy`, scale |
| Under-scaled node | `traffic_management_active`, CPU alarms | Scale up or out |
| Bad credentials or access strings | `authentication_failures`, `*_authorization_failures` alarms | Check users, tokens and access strings |
| Key disabled, deleted or grant revoked | Plan fails at the key check; a running cache becomes unrecoverable | Never disable the key of a live cache |
| Encrypted `notification_topic_arn` | Events are silently not delivered | Use EventBridge or an unencrypted topic |
| Final snapshot name exists | Destroy fails | Delete the snapshot or set `final_snapshot_name` |

## Lifecycle and replacement

ForceNew (a change replaces the cache and loses its data unless restored from a snapshot):
`kms_key_arn`, the rendered name (`application`, `environment`, `name`), `backup.restore_snapshot_name`,
`durability`, data tiering (moving to or from a `*gd` node family), and cluster mode switches (see
Topology). Changing `network.subnet_ids` updates the subnet group in place; the subnet group name,
and with it the cache, changes only with the rendered name. User IDs are ForceNew: renaming an
`access.users` key replaces that user. The parameter group name embeds the family, so a major
version change creates the new group before the old one is removed. AWS rejects engine downgrades;
the module cannot see the running version.

## Plan-time validation

Every input in the table is validated at plan with a message naming the value and the allowed
values. Cross-input checks: cluster mode disabled needs 1 shard; Multi-AZ needs a replica and 2+
subnets; `durability` needs cluster mode enabled, Valkey 9 and (for default, async, sync) a
supported family, Multi-AZ and a replica; password users need `password_version` and a
`user_passwords` entry, IAM users must not have either; the final snapshot name differs from the
restore name. Checks that need AWS data run as preconditions when the IDs are known: the key
(enabled, customer managed, symmetric, `ENCRYPT_DECRYPT`, same account, partition and Region), the
subnets' VPC and AZ spread, and the notification topic's account and Region.

## Quotas and limits

Not checked at plan (standard 08 section 8.9). See
<https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/quota-limits.html>.

| Limit | Value |
| --- | --- |
| Nodes per cluster (cluster mode enabled) | 90 by default (adjustable); `shards * (1 + replicas)` must fit |
| Nodes per Region | 300 by default |
| Subnets per subnet group | 20 |
| Users per user group | 100 (checked); users and user groups per account per the RBAC and quota pages |
| Security group rules | 60 inbound per group (VPC quota) |
| CloudWatch alarms | Account alarm quota; see Alarm keys for the count |

## Baseline items that do not apply

- `role_arn`, `permissions_boundary_arn`: the module creates no IAM role.
- `backup_plan_arn`, `backup.vault`: AWS Backup does not support ElastiCache (native snapshots).

## Deviations from the spec

The module follows the discovery spec `docs/superpowers/specs/aws/database-elasticache-valkey.md`
and its recommended defaults for open questions O1 to O19, with these differences:

| Spec | Module | Reason |
| --- | --- | --- |
| Section 5: `alarms.thresholds` is `object({...})` | `map(number)`; unknown kinds or keys fail validation | Standard 03 section 3.1 fixes the `alarms` shape; the standard wins |
| Section 9: `disabled` and `thresholds` take the alarm kind | Both take a kind or a single alarm key (for example `cpu_utilization_001`), validated against the kinds and the keys of the configured topology; a key threshold wins over its kind threshold | Standard 03 section 3.1 ("`disabled` skips single keys", "a caller overrides one by key") wins over the spec; kinds stay accepted so one value covers every node |
| V9 lists the cluster-mode and Valkey 9 requirement only for `default`, `async`, `sync` | Every non-null `durability`, `disabled` included, needs cluster mode enabled and Valkey 9 | Follows the spec's section 5 input row, which states the requirement for the argument as a whole |
| V17 rejects FIFO topics | `notification_topic_arn` rejects FIFO; `alarms.sns_topic_arn` accepts `.fifo` | `alarms.sns_topic_arn` uses the alarm child's pattern, which owns that contract |
| V16 hour pattern `[0-2][0-9]` | Hours `00` to `23`, window at least 60 minutes | Stricter; AWS rejects hour 24+ and windows under 60 minutes |
| Section 6 lists V1 to V20 | Additional plan-time checks: rendered name at most 200 characters (alarm names stay within 255); `tags` keys must not start with `aws:`; `network` ingress map keys `^[a-z0-9][a-z0-9_-]{0,63}$`, no duplicate subnets, exact `vpc-`, `subnet-`, `sg-` ID shapes; `backup.window` at least 60 minutes; `backup.final_snapshot_name` rejected when `final_snapshot = false`; `alarms.thresholds` values `>= 0`; the notification topic precondition also checks the partition | Standard 08 section 8.9: catch known-invalid input at plan. Each has an `expect_failures` test |
| Section 14.1 `password_users`: assert state holds no password | The unit test asserts `passwords_wo` is null in plan and `passwords` is unset | `terraform test` cannot read raw state; an ephemeral variable cannot be persisted by Terraform |
| Section 14.2: the composition wires `observability/cloudwatch/log-group` | The composition reaches the log-group child through this module's own call | The module owns its log groups; a separate call would create unrelated log groups |

Unconfirmed until `tests/sandbox/integration.tftest.hcl` runs against AWS (written, not run). The run
asserts: `transit_encryption_mode = "required"` on create (O6), the key policy statements KP2 and
KP3 (O3), data tiering off for `t4g` (O7), member cluster ID forms used by the alarms (O11), and the
vended logs name and delivery policy (O13). Checked by hand after the run: a TLS client connects
with an IAM token and with a password (self rules, O14) and the final snapshot behaviour (O8). Not
covered by the sandbox run: KP1 (the applying principal's statement), data tiering on a `*gd`
family (O7), and the node ID forms with cluster mode enabled (O11).

## AWS references

- At-rest encryption: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/at-rest-encryption.html>
- In-transit encryption: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/in-transit-encryption.html>
- RBAC: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Clusters.RBAC.html>
- IAM authentication: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth-iam.html>
- Log delivery: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Log_delivery.html>
- SNS notifications: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/ElastiCacheSNS.html>
- Backup and restore: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/backups.html>
- Auto Scaling: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/AutoScaling.html>
- Global Datastore: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/GlobalDataStore.html>
- Metrics: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/CacheMetrics.html>
- Security pillar: <https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/SecurityPillar.html>
- AWS Backup feature availability: <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>
- Vended logs permissions: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-vended-logs-permissions.html>
- Provider: `hashicorp/aws` 6.75.0, `website/docs/r/elasticache_replication_group.html.markdown`,
  `elasticache_user`, `elasticache_user_group`, `elasticache_parameter_group`,
  `elasticache_subnet_group`.
