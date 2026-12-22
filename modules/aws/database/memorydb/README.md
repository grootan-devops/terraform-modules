# AWS MemoryDB Module

Creates one Amazon MemoryDB cluster running Valkey, with its subnet group, parameter group,
default-deny security group, access control list (ACL) and IAM-authenticated users, native snapshots
and optional CloudWatch alarms. MemoryDB is a durable in-memory database: writes go to a Multi-AZ
transaction log. Encryption at rest (caller's customer managed key) and in transit (TLS) are always
on. Clients reach the cluster through `endpoint` (the cluster configuration endpoint) and
authenticate as an ACL user with an IAM token. The cluster can join an existing multi-Region cluster.

### Architecture & Managed Resources

![database/memorydb architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). Data flow in text form:

```text
 client roles ── memorydb:Connect (connect_policy_json) ──┐
 client SGs / CIDRs ── TCP 6379 ──► security group (module) ┤
                                                          ▼
            aws_memorydb_cluster (engine valkey, TLS on, CMK at rest, shards x replicas)
              │ subnet group (module)   │ parameter group (module)   │ ACL + IAM users (module)
              │ CloudWatch metrics ──► alarm child (alarms.create)
              │ multi_region.cluster_name ──► existing multi-Region cluster (optional)
              └ events ──► notification_topic_arn (optional, unencrypted SNS only)
```

Owned resources (created and destroyed with the module):

| Resource | Count | Notes |
| --- | --- | --- |
| `aws_memorydb_cluster.this` | 1 | Engine fixed `valkey`, port 6379, IPv4, TLS on, `kms_key_arn` from the key check. |
| `aws_memorydb_subnet_group.this` | 1 | From `network.subnet_ids`; name = cluster name. |
| `aws_memorydb_parameter_group.this` | 1 | Family `memorydb_valkey7`; name `<cluster>-memorydb-valkey7`; `create_before_destroy`. |
| `aws_security_group.this` | 1 | Default deny; standalone rules only. |
| `aws_vpc_security_group_ingress_rule.sg`, `.cidr` | one per `network.ingress_*` entry | TCP 6379. |
| `aws_vpc_security_group_ingress_rule.self`, `aws_vpc_security_group_egress_rule.self` | 1 each | TCP 6379 between cluster nodes. |
| `aws_memorydb_user.this` | one per `access.users` key | IAM authentication only. Absent with `access.acl_name`. |
| `aws_memorydb_acl.this` | 0 or 1 | Module users plus `access.existing_user_names`. Absent with `access.acl_name`. |
| `module.alarm` (`observability/cloudwatch/alarm`) | 1 call | Creates alarms only when `alarms.create = true`. |

Referenced, not owned: the KMS key (`kms_key_arn`), the VPC and subnets (`network`), client security
groups, an existing ACL (`access.acl_name`) or existing users (`access.existing_user_names`), an
existing multi-Region cluster (`multi_region.cluster_name`), the SNS topics
(`notification_topic_arn`, `alarms.sns_topic_arn`), and a snapshot to restore from
(`backup.restore_snapshot_name`).

Not created: a KMS key, key policy, alias or grant; an IAM role or policy resource; a VPC or subnet;
an SNS topic; a log group (MemoryDB has no log delivery: `CreateCluster` has no log argument and the
developer guide lists only metrics, events and CloudTrail); an AWS Backup vault, plan or selection; an
`aws_memorydb_multi_region_cluster` (a sibling module, plan row 6.20, owns it); a manual snapshot
(`aws_memorydb_snapshot`, an operator action); a password user; a reserved node.

No account-wide or Region-wide setting is managed: not the service-linked role
`AWSServiceRoleForMemoryDB` (AWS creates it with the first cluster; the role that runs Terraform needs
`iam:CreateServiceLinkedRole` and `iam:PutRolePolicy` for `memorydb.amazonaws.com`), service updates,
reserved nodes or Service Quotas.

### Security & Compliance Guardrails

- **Encryption at rest** is fixed on with the caller's customer managed key (`kms_key_arn` = the ARN
  read back by the inline key check in `data.tf`). The key must be enabled, customer managed,
  `SYMMETRIC_DEFAULT` with usage `ENCRYPT_DECRYPT`, in the caller's account, partition and Region.
  Automatic, final and (by default) manual snapshots use the same key. The provider argument accepts
  only a key ARN, so the input takes the ARN form only. Changing the key replaces the cluster: rotate
  the key material (automatic rotation is supported), never swap the key. If the key is disabled or
  deleted, or its grant revoked, the cluster becomes irrecoverable (AWS); the check catches a bad key
  at plan only.
- **Encryption in transit** is fixed on (`tls_enabled = true`, ForceNew). IAM authentication needs
  TLS.
- **Authentication.** Every cluster has an ACL that is never `open-access` (rejected by name, and an
  existing ACL holding the `default` user fails a check). Module users authenticate with IAM only:
  clients sign a 15-minute token; attach `connect_policy_json` to their roles. AWS limits for IAM
  authentication: Valkey or Redis OSS 7.0 or later, connections close after 12 hours, not inside
  `MULTI EXEC`, and not every global condition key is supported. The module never creates a password
  user, because `aws_memorydb_user` stores `passwords` in state and has no write-only form at provider
  6.75.0. A caller who needs one creates it in its own stack (its state, its secret) and passes the
  name in `access.existing_user_names`; that state then holds the password. The default access string
  is read-only (`on ~* -@all +@read`); write access, and pub/sub channel access, need an explicit
  access string. Removing a user from the ACL ends its open connections.
- **Network.** The module-owned security group denies everything except TCP 6379 from the listed
  client security groups and IPv4 CIDRs (`/0` is rejected) and node-to-node traffic. With both
  ingress maps empty no client can connect. No public exposure option exists.
- **IAM.** The module creates no role, so it has no `permissions_boundary_arn`; it writes no
  guardrail. `connect_policy_json` grants only `memorydb:Connect` on this cluster and each module
  user; no `*`.
- **Names are public.** Cluster names appear in public Certificate Transparency logs (AWS in-transit
  encryption and data protection pages): no secrets or customer names in `application` or `name`.
- **Events.** AWS says not to use an encrypted SNS topic for MemoryDB notifications, and
  `integration/sns` always encrypts. `notification_topic_arn` therefore takes any standard topic in
  the same account (Region and partition are checked too), and the module cannot verify its
  encryption. Leave it null and route MemoryDB events through EventBridge to an encrypted topic.
- **Logging.** MemoryDB has no log delivery to configure; API activity is in CloudTrail.
- AWS security guidance: <https://docs.aws.amazon.com/memorydb/latest/devguide/memorydb-security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.9.0 |
| hashicorp/aws | >= 6.75.0 |

Designed against `hashicorp/aws` 6.75.0 (argument names and types checked with
`terraform providers schema -json`) and checked on Terraform 1.16.0 and on the latest stable
release, 1.17.3 (standard 07): `fmt`, `validate`, unit tests with mock providers, the composition and
both examples pass on both, with no AWS calls. No `ephemeral` or write-only
argument is used, so the floor stays 1.9.0. Child module: `observability/cloudwatch/alarm` (same
release).

## Usage Examples

### Minimal Working Example

```hcl
module "memorydb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "store"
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

Six inputs are required (`access` included, because every cluster needs an ACL). The result is a
two-node Valkey 7.3 cluster (`db.t4g.small`, one shard, primary plus replica, Multi-AZ), one read-only
IAM user, 7-day snapshots, a final snapshot on destroy and no alarms. See `examples/minimal`.

### Complete Production Example

```hcl
module "memorydb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "store"
  kms_key_arn = module.kms.arn

  network = {
    vpc_id                     = module.vpc.id
    subnet_ids                 = module.vpc.subnet_ids["private"]
    ingress_security_group_ids = { api = module.api.security_group_id, worker = module.worker.security_group_id }
  }

  cluster    = { node_type = "db.r7g.large", engine_version = "7.3" }
  topology   = { shards = 2, replicas_per_shard = 2 }
  parameters = { "maxmemory-policy" = "volatile-lru" }

  access = {
    users = {
      api    = { access_string = "on ~orders:* -@all +@read +@write -@dangerous" }
      worker = { access_string = "on ~orders:* -@all +@read" }
    }
    existing_user_names = ["orders-prod-legacy"]
  }

  backup      = { retention_days = 14, window = "02:00-03:00" }
  maintenance = { window = "sun:04:00-sun:05:00" }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { evictions = 1, curr_connections = 5000, database_memory_usage = 75 }
  }
}
```

`examples/complete` also creates the key (with statement KP1 below), the VPC and the alarm topic.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of `<application>-<environment>-<name>`. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`. Public in CT logs. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name. Same pattern as `application`; rendered name at most 200 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN (ARN only) for the cluster and its snapshots. Same account, partition and Region. Changing it replaces the cluster. | `string` | **Required** | Yes |
| `network` | `vpc_id`, `subnet_ids` (2+ in 2+ AZs with Multi-AZ), `ingress_security_group_ids` (label to `sg-`), `ingress_cidr_ipv4` (label to IPv4 CIDR, no `/0`), `additional_security_group_ids`. | `object({...})` | **Required** | Yes |
| `access` | Exactly one mode: `acl_name` (existing ACL, not `open-access`), or `users` (key to `{ access_string }`, IAM only) plus `existing_user_names`, at most 100 in total. An existing name must not equal a module user name. | `object({...})` | **Required** | Yes |
| `tags` | Caller tags, at most 46, no `aws:` prefix. Mandatory tags win. | `map(string)` | `{}` | No |
| `cluster` | `node_type` (`db.t4g.small`/`medium`, `db.r7g.*` and `db.r6g.*` `large` to `16xlarge`, `db.r6gd.*` `xlarge` to `8xlarge` with data tiering), `engine_version` (`7.2`, `7.3`). | `object({...})` | `{}` (`db.t4g.small`, `7.3`) | No |
| `topology` | `shards` (1 or more), `replicas_per_shard` (0 to 5). | `object({...})` | `{}` (1 shard, 1 replica) | No |
| `ha` | `multi_az`: needs 1+ replica and subnets in 2+ AZs. | `object({...})` | `{}` (`multi_az = true`) | No |
| `parameters` | Parameters for the module-owned group (family `memorydb_valkey7`). | `map(string)` | `{}` | No |
| `backup` | `retention_days` (1 to 35), `window` (`hh24:mi-hh24:mi`, 60+ min), `final_snapshot`, `final_snapshot_name`, `restore_snapshot_name`. | `object({...})` | `{}` (7 days, final snapshot on) | No |
| `maintenance` | `window` (`ddd:hh24:mi-ddd:hh24:mi`, 60+ min), `auto_minor_version_upgrade` (ForceNew). | `object({...})` | `{}` (AWS window, upgrades on) | No |
| `multi_region` | `cluster_name` of an existing multi-Region cluster to join. Needs `db.r7g.xlarge` or larger and `7.3`. | `object({...})` | `{}` (regional cluster) | No |
| `notification_topic_arn` | Unencrypted SNS standard topic in the same account (and Region) for MemoryDB events. | `string` | `null` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled` (kinds or single alarm keys of the configured topology), `thresholds` (kind or single alarm key to number; a key wins over its kind; a key must belong to a kind that applies to the topology). `topology` must be known at plan when `create = true`. | `object({...})` | `{}` (off) | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Cluster name (provider ID). | No |
| `arn` | Cluster ARN. | No |
| `name` | Rendered cluster name (hash-truncated to 40 characters when longer). | No |
| `kms_key_arn` | The caller's key ARN, read back by the key check. Never null. | No |
| `endpoint` | Cluster configuration endpoint address. MemoryDB has no separate reader endpoint. | No |
| `port` | 6379. | No |
| `security_group_id` | Module-owned security group. | No |
| `subnet_group_name` | Module-owned subnet group. | No |
| `parameter_group_name` | Module-owned parameter group. | No |
| `acl_name` | Attached ACL (created or supplied). | No |
| `user_arns` | Map of `access.users` key to user ARN. `{}` without module users. | No |
| `connect_policy_json` | IAM policy: `memorydb:Connect` on the cluster and each module user. Null without module users. | No |
| `alarm_arns` | Map of alarm key to ARN. `{}` when alarms are off. | No |

`role_arn`, `backup_plan_arn`, `reader_endpoint` and log outputs do not exist: no role, no AWS Backup,
no reader endpoint in MemoryDB and no log delivery.

## Defaults

The same in every environment; nothing depends on `environment`.

| Concern | Default |
| --- | --- |
| Engine | Valkey 7.3, `db.t4g.small` |
| Topology and HA | One shard, one primary plus one replica, Multi-AZ (AWS turns it on with more than one node per shard) |
| Encryption | At rest with `kms_key_arn`; TLS on |
| Access | Module ACL; users authenticate with IAM and get read-only access |
| Network | Default deny; no public exposure |
| Backup | Daily snapshots kept 7 days, final snapshot `<cluster name>-final` on destroy |
| Maintenance | AWS-chosen window, auto minor upgrades on |
| Alarms | Off |

## Alarm keys

Off by default. With `alarms.create = true` the module creates one alarm per kind and node in
namespace `AWS/MemoryDB`, dimensions `ClusterName = <cluster name>` and
`NodeId = <cluster name>-SSSS-NNN`. Keys are `<kind>_<shard>_<node>`, for example
`cpu_utilization_0001_001` (shard 1, node 1) and `cpu_utilization_0001_002` (its replica). Each alarm
uses 5 of 5 one-minute periods and `treat_missing_data = notBreaching`. `alarms.disabled` takes a kind
(skips it on every node) or a single key (skips that node only). `alarms.thresholds` takes the same
entries: a kind sets the threshold on every node, a key sets it on that node only, and a key wins over
its kind (`{ cpu_utilization = 45, cpu_utilization_0001_002 = 60 }`). In both maps a key that the
configured topology does not produce fails validation. A key in `thresholds` must also belong to a
kind that applies to the topology (`replication_lag_*` keys need `replicas_per_shard >= 1`), so a key
entry in `thresholds` never silently does nothing. A kind entry in `thresholds` is accepted even when
the kind does not apply (`replication_lag` with `replicas_per_shard = 0`) and then does nothing. Kind
and key entries in `disabled` stay valid either way.

**Release gate (spec O10).** AWS documents the dimensions only in one example
(`ClusterName=mycluster,NodeId=0002`) and not the node value form. The module uses the node name. The
sandbox run confirms the node names; the dimension name and value must be checked in the CloudWatch
console before release. Wrong dimensions give alarms that never fire.

`topology` must be known at plan when `alarms.create = true`: the alarm keys are built from it and
are the `for_each` keys of the alarm child.

| Kind | Metric | Statistic, comparison | Default threshold |
| --- | --- | --- | --- |
| `cpu_utilization` | `CPUUtilization` | Average, `>=` | 90 (%). `t4g` has 2 vCPUs: set 45. |
| `engine_cpu_utilization` | `EngineCPUUtilization` | Average, `>=` | 90 (%) |
| `database_memory_usage` | `DatabaseMemoryUsagePercentage` | Average, `>=` | 80 (%) |
| `freeable_memory` | `FreeableMemory` | Average, `<` | 104857600 (100 MiB) |
| `evictions` | `Evictions` | Sum, `>=` | none: created only where a threshold is set |
| `curr_connections` | `CurrConnections` | Average, `>=` | none: created only where a threshold is set |
| `replication_lag` | `ReplicationLag` | Average, `>=` | 30 (seconds); only with `replicas_per_shard >= 1`; primaries report no data |
| `max_replication_throughput` | `MaxReplicationThroughput` | Maximum, `>=` | 104857600 (bytes per second; AWS throttles writes above 100 MBps) |
| `primary_link_health` | `PrimaryLinkHealthStatus` | Minimum, `<` | 1 (0 means the primary is not in sync) |
| `authentication_failures` | `AuthenticationFailures` | Sum, `>=` | 1 |
| `key_authorization_failures` | `KeyAuthorizationFailures` | Sum, `>=` | 1 |
| `command_authorization_failures` | `CommandAuthorizationFailures` | Sum, `>=` | 1 |

No multi-Region replication lag alarm. AWS emits `MultiRegionClusterReplicationLag` per shard for
each source and destination Region pair, not per node, so a per-node alarm with `NodeId` would never
fire. The AWS metrics page names no shard-level dimensions for it, so the module offers no alarm
rather than guess them. Multi-Region members alarm it in the caller's stack (see Multi-Region
membership).

Alarm count is kinds times nodes (10 times 2 = 20 by default; 10 times 6 = 60 for 2 shards with 2
replicas). Each alarm is billed and counts against the CloudWatch alarm quota. Node names come from
the configured topology: a node added outside Terraform is not alarmed until the next apply.
`alarms.create = true` without `alarms.sns_topic_arn` raises a `check` warning.

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`. AWS
documents only `kms:ViaService = memorydb.<region>.amazonaws.com` and the grant model (one grant per
cluster for its lifetime, one per snapshot while it is created). It documents no KMS actions, no
service principal statement and no `aws:SourceAccount`, `aws:SourceArn` or encryption-context
condition. Rows marked inferred are unconfirmed until the sandbox run (O3).

| # | Principal | Actions | Conditions | `security/kms` input | Status |
| --- | --- | --- | --- | --- | --- |
| KP1 | The role that runs Terraform (key user) | `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt`, `kms:GenerateDataKey*`, `kms:ReEncrypt*` | `kms:ViaService` = `memorydb.<region>.amazonaws.com`; `kms:CallerAccount` = `<account>` | `key_user_arns` (broader, no `ViaService`), or the role's IAM policy with the conditions plus the root delegation | ViaService documented; actions inferred |
| KP2 | `memorydb.amazonaws.com` | none documented | n/a | Not added. Add a `service_principals` entry (with a source account) only if the sandbox shows one is needed | Not added |
| KP3 | Operators who create or copy manual snapshots | The KP1 actions | `kms:ViaService` as in KP1 | `key_user_arns` or their IAM policy | Inferred |
| KP4 | Client roles | none | n/a | none | AWS documents no client KMS use |
| KP5 | The module's own roles | none | n/a | none | The module creates no role |

Never disable or delete the key of a live cluster, and keep it valid until a multi-Region member has
finished deleting. When a key policy names a role created in the same apply, the first apply can fail
with an invalid principal error (IAM eventual consistency): run the apply again.

## Backup and recovery

- **Native snapshots, not AWS Backup.** The AWS Backup feature availability page does not list
  MemoryDB, so the module creates no vault, plan or selection and has no `backup_plan_arn`
  (exemption, standard 03 section 3.2). Retention control: `backup.retention_days` (default 7, 1 to
  35). MemoryDB stays durable without snapshots (Multi-AZ transaction log), but snapshots are the
  point-in-time control, so 0 is rejected.
- Daily automatic snapshots start in `backup.window` (or an AWS-chosen window). No other API operation
  runs on the cluster during a snapshot.
- **Final snapshot** on destroy (default on), taken from the primary nodes and named
  `backup.final_snapshot_name` or `<cluster name>-final`. A snapshot left with that name by an earlier
  destroy blocks the next destroy (snapshot names are unique): delete it or set a new
  `final_snapshot_name`.
- **Restore procedure.** AWS restores only into a new cluster. Take a manual snapshot (or use the final
  one), add a new module call with `backup.restore_snapshot_name` (ForceNew: setting it on an
  existing call replaces that cluster), point clients at its `endpoint`, then remove the old call.
  Keep `restore_snapshot_name` set afterwards. A data-tiering (`db.r6gd`) snapshot restores only into
  a `db.r6gd` cluster and the reverse (checked at plan from the snapshot's node type). A missing
  snapshot fails the plan when the data source reads it. Schedule a restore test.
- At most 20 manual snapshots per cluster per 24 hours (AWS). Cross-Region snapshot copy has no
  module input.

## High availability and resilience

- Default: one replica per shard. AWS enables Multi-AZ when each shard has more than one node; the
  module checks at plan that `ha.multi_az = true` has a replica and subnets in 2+ AZs. A failover
  promotes a replica; clients reconnect through the configuration endpoint and retry.
- `ha.multi_az = false` with zero replicas: a failed primary stops writes until AWS replaces it. Data
  stays durable in the transaction log.
- Add subnets (IP capacity) before raising shards or replicas (AWS IP capacity page). A pending scale
  up blocks an engine upgrade (AWS engine versions page).
- No Auto Scaling input (not read for MemoryDB; additive later). Timeouts (120 minutes for create,
  update and delete) are the provider defaults and not exposed.

## Multi-Region membership

`multi_region.cluster_name` joins this cluster to an `aws_memorydb_multi_region_cluster` created
elsewhere (plan row 6.20 proposes the sibling module). The name is opaque (AWS adds a prefix). AWS
requirements checked at plan: `db.r7g.xlarge` or larger, Valkey 7.3, no data tiering. AWS: all
regional clusters share the shard count, node type, engine version, TLS and parameter group settings;
each Region keeps its own ACL, IAM users, key, snapshot and maintenance windows. Multi-Region has no
automatic failover, no single endpoint, no TTL support and no vector search. Watch the
`MultiRegionClusterReplicationLag` metric (per shard and Region pair) with an alarm in your own stack
after reading its dimensions in the CloudWatch console; the module has no alarm for it (see Alarm
keys). Deleting a member deletes its regional data; its key must stay valid
until the deletion finishes. Whether AWS accepts this module's own parameter group on a member is
unconfirmed (not covered by the sandbox run).

## Failure modes

| What fails | Module behaviour | Operator action |
| --- | --- | --- |
| Primary node | Automatic failover to a replica (Multi-AZ) | Watch `replication_lag`; clients reconnect |
| Memory full | `database_memory_usage`, `evictions` alarms | Review TTLs and `maxmemory-policy`, scale |
| Write bursts | `max_replication_throughput` alarm | Spread writes or add shards |
| Primary out of sync | `primary_link_health` alarm | Check events; contact AWS Support if it persists |
| Bad credentials or access strings | `authentication_failures`, `*_authorization_failures` alarms | Check users, tokens and access strings |
| Key disabled, deleted or grant revoked | Plan fails at the key check; a running cluster becomes irrecoverable | Never disable the key of a live cluster |
| Encrypted `notification_topic_arn` | Events are silently not delivered | Use EventBridge or an unencrypted topic |
| Final snapshot name exists | Destroy fails | Delete the snapshot or set `final_snapshot_name` |
| User removed from the ACL | Its open connections end | Plan ACL changes with the client owners |

## Lifecycle and replacement

ForceNew (a change replaces the cluster; data is lost unless restored from a snapshot): the rendered
name (`application`, `environment`, `name`), `kms_key_arn`, `backup.restore_snapshot_name`,
`maintenance.auto_minor_version_upgrade`, `multi_region.cluster_name`, and data tiering (moving to or
from a `db.r6gd` node type; within `r6gd` only the size can change). The port, TLS and network type
are fixed. Changing `network.subnet_ids` updates the subnet group in place; its name, and with it the
cluster, changes only with the rendered name. User names are ForceNew: renaming an `access.users` key
replaces that user. The ACL name is stable; switching between a module ACL and `access.acl_name`
updates `acl_name` on the cluster in place. The parameter group name embeds the family and uses
`create_before_destroy`. AWS rejects engine downgrades; the module cannot see the running version.

## Plan-time validation

Every input in the table is validated at plan with a message naming the value and the allowed values.
Cross-input checks: exactly one access mode; no existing user name equal to a module user name;
Multi-AZ needs a replica and 2+ subnets; multi-Region
needs `db.r7g.xlarge` or larger and 7.3; the final snapshot name differs from the restore name and is
set only with `final_snapshot = true`. Checks that need AWS data run as preconditions and
postconditions when the IDs are known: the key (enabled, customer managed, symmetric,
`ENCRYPT_DECRYPT`, same account, partition and Region), the subnets' VPC and AZ spread, the
notification topic's account, Region and partition, the existing ACL (not `open-access`, no `default`
user) and the restore snapshot (exists, same data-tiering mode). Every check has an `expect_failures`
test in `tests/unit.tftest.hcl`.

## Quotas and limits

Not checked at plan (standard 08 section 8.9), except users per ACL. See
<https://docs.aws.amazon.com/memorydb/latest/devguide/quota-limits.html>.

| Limit | Value |
| --- | --- |
| Nodes per cluster | 90 by default; `shards * (1 + replicas_per_shard)` must fit |
| Nodes per Region | 300 by default |
| Subnets per subnet group | 20 |
| Parameter groups, subnet groups per Region | 300 each |
| Users per Region | 2000 |
| ACLs (user groups) per Region | 200 |
| Users per ACL | 100 (checked) |
| Security group rules | 60 inbound per group (VPC quota) |
| CloudWatch alarms | Account alarm quota; see Alarm keys for the count |

Supported Availability Zone IDs differ per Region (AWS subnet groups page); a subnet in an unsupported
AZ fails at apply.

## Baseline items that do not apply

- `role_arn`, `permissions_boundary_arn`: the module creates no IAM role.
- `backup_plan_arn`, `backup.vault`: AWS Backup does not support MemoryDB (native snapshots).
- `logging.retention_in_days`: MemoryDB has no log delivery, so the module creates no log group.
- Auto Scaling input: not offered.

## Deviations from the spec

The module follows the discovery spec `docs/superpowers/specs/aws/database-memorydb.md` with every
section 11 default (O1 to O16). The provider schema at 6.75.0 matches the spec's section 12 argument
tables (no schema deviation). Differences:

| Spec | Module | Reason |
| --- | --- | --- |
| Section 8: `thresholds` and `disabled` use the kind | Both take a kind or a single alarm key, validated against the kinds and the keys of the configured topology; a key in `thresholds` must belong to a kind that applies to the topology; a key threshold wins over its kind | Standard 03 section 3.1 ("`disabled` skips single keys", "a caller overrides one by key") wins over the spec; a key threshold must never silently do nothing (a kind threshold whose kind does not apply is accepted and does nothing) |
| Section 8: `multi_region_replication_lag` alarm kind | Not offered | AWS emits `MultiRegionClusterReplicationLag` per shard for each source/destination Region pair, not per node, so a `NodeId` alarm would never fire; the AWS metrics page documents no shard-level dimensions to use instead |
| O10: `NodeId` dimension, value not stated | `NodeId = <cluster name>-SSSS-NNN` (the node name) | AWS documents no value form; the node name is the only per-node identifier the provider exposes. Release gate |
| V8: rendered user name (after truncation) 1 to 40 characters | User names longer than 40 are hash-truncated to 40, so the check applies to the `access.users` key (pattern, at most 40, not `default`) and to `existing_user_names` | A rendered name never exceeds 40 after truncation; the "over 40 after render" negative tests use a 41-character key and a 41-character existing user name |
| V9: no `on`, or `reset`, rejected | `off` as a word is rejected too | The spec's reason: an `off` user cannot connect |
| V11: snapshot names match the provider name rule | `^[a-z0-9]+(-[a-z0-9]+)*$`, at most 255 | The provider rule (lowercase, digits, hyphens, no `--`, no trailing hyphen) minus a leading hyphen |
| X10: postcondition on the snapshot data source | The provider data source fails on a missing snapshot before the postcondition runs; the postcondition (exactly one `cluster_configuration`) is the backstop and the unit test simulates it | Provider behaviour |
| Section 12: ACL `id` used for `acl_name` | The ACL `name` (same value) | `name` is known at plan; `id` is computed |
| Section 5 lists V1 to V16 and X1 to X12 | Additional plan-time checks: rendered name at most 200 characters (alarm names stay within 255); `tags` keys must not start with `aws:`; ingress map keys `^[a-z0-9][a-z0-9_-]{0,63}$`; exact `vpc-`, `subnet-`, `sg-` shapes; no duplicate subnets; no `existing_user_names` entry equal to a module user name; Multi-AZ needs 2+ subnets (count, before the AZ precondition); `final_snapshot_name` rejected with `final_snapshot = false`; `alarms.thresholds` values `>= 0`; `alarms.sns_topic_arn` shape; `parameters` keys and values non-empty | Standard 08 section 8.9: catch known-invalid input at plan. Each has an `expect_failures` test |
| `alarms.sns_topic_arn` shape | Accepts `.fifo` (unlike V13 for `notification_topic_arn`) | Uses the alarm child's pattern, which owns that contract |
| Standard 07: `examples/minimal` with three to five inputs | Six inputs | `access` is required (every cluster needs an ACL) |
| Section 13.2: composition with unknown IDs | The alarm topic ARN is overridden to a known value at plan | With an unknown ARN the `alarm_actions` check is "known after apply", which `terraform test` reports as an error; the key, VPC, subnet and client group IDs stay unknown |
| Section 13.3: sandbox asserts a TLS connection, IAM-token login, the alarm dimensions, the self rules and the final snapshot after destroy | The run asserts KP1 (create succeeds with only KP1), the engine version and family, the node names, the AZ spread, TLS and the key; the connection, IAM login, dimensions, self rules and final snapshot are checked by hand. The VPC's default security group stands in for the client group | `terraform test` cannot open a connection, read metrics or run after destroy; a separate client group would need a helper module |

Unconfirmed until `tests/sandbox/integration.tftest.hcl` runs against AWS (written, not run): KP1 is
enough and no service principal statement is needed (O3); engine 7.3 with family `memorydb_valkey7`
(O6); node names and the alarm dimensions (O10); the security group self rules (O11). Not covered by
the sandbox run: multi-Region membership, data tiering and restore.

## AWS references

- Security: <https://docs.aws.amazon.com/memorydb/latest/devguide/memorydb-security.html>
- At-rest encryption: <https://docs.aws.amazon.com/memorydb/latest/devguide/at-rest-encryption.html>
- In-transit encryption: <https://docs.aws.amazon.com/memorydb/latest/devguide/in-transit-encryption.html>
- ACLs: <https://docs.aws.amazon.com/memorydb/latest/devguide/clusters.acls.html>
- IAM authentication: <https://docs.aws.amazon.com/memorydb/latest/devguide/auth-iam.html>
- Multi-AZ and failover: <https://docs.aws.amazon.com/memorydb/latest/devguide/autofailover.html>
- Snapshots: <https://docs.aws.amazon.com/memorydb/latest/devguide/snapshots.html>, `snapshots-automatic`, `snapshots-final`, `snapshots-restoring`, `snapshots-constraints`
- Multi-Region: <https://docs.aws.amazon.com/memorydb/latest/devguide/multi-region.html>, `multi-region.prereq`
- SNS notifications: <https://docs.aws.amazon.com/memorydb/latest/devguide/memorydbsns.html>
- Engine versions: <https://docs.aws.amazon.com/memorydb/latest/devguide/engine-versions.html>
- Supported node types: <https://docs.aws.amazon.com/memorydb/latest/devguide/nodes.supportedtypes.html>
- Data tiering: <https://docs.aws.amazon.com/memorydb/latest/devguide/data-tiering.html>
- Subnet groups and IP capacity: <https://docs.aws.amazon.com/memorydb/latest/devguide/subnetgroups.html>, `subnetgroups.ipcapacity`
- Metrics: <https://docs.aws.amazon.com/memorydb/latest/devguide/metrics.memorydb.html>, `metrics.HostLevel`, `metrics.whichshouldimonitor`, `cloudwatchmetrics`
- Quotas: <https://docs.aws.amazon.com/memorydb/latest/devguide/quota-limits.html>
- Service-linked role: <https://docs.aws.amazon.com/memorydb/latest/devguide/using-service-linked-roles.html>
- KMS conditions: <https://docs.aws.amazon.com/kms/latest/developerguide/conditions-kms.html>
- AWS Backup feature availability: <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>
- Provider: `hashicorp/aws` 6.75.0, `website/docs/r/memorydb_cluster.html.markdown`, `memorydb_acl`,
  `memorydb_user`, `memorydb_parameter_group`, `memorydb_subnet_group`; data sources `memorydb_acl`,
  `memorydb_snapshot`.
