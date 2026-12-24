# AWS MemoryDB Module

Creates one MemoryDB cluster: a database in memory that speaks the language of Valkey or Redis OSS. Unlike a cache, it is safe as the main place of your
data: AWS writes every change to a log in several zones before it answers. One cluster can also run in up to five Regions.

With only the required inputs you get one shard with one replica in another zone, encrypted with your key and with TLS, users that log in with IAM,
a snapshot each day for 7 days, and a last snapshot when the cluster is deleted. Alarms and alerts are off.

> **Read this first.**
>
> - **You pay for every node and every hour, also without traffic**, and for the data you write. For tests use `db.t4g.small` with `replicas = 0`.
>   See [prices](https://aws.amazon.com/memorydb/pricing/).
> - **MemoryDB has no deletion protection.** `terraform destroy` deletes the cluster. The last snapshot keeps the data. See [Deletion](#deletion).
> - AWS cannot change the name, the key, data tiering or the network type of a cluster. The plan **stops** then, so that Terraform never deletes your data.
>   See [Changes that delete data](#changes-that-delete-data).
> - Your app needs a client that knows **cluster mode** and TLS.

### Architecture & Managed Resources

```mermaid
flowchart LR
  app["App, client in cluster mode"] -->|"endpoint, TLS port 6379"| cluster["aws_memorydb_cluster.this[0]"]
  role["security/iam/role of the app"] -->|connect_policy_json| user[aws_memorydb_user.this]
  user --> acl[aws_memorydb_acl.this] -->|acl_name| cluster
  hand["Users made by hand"] -->|existing_users| acl
  vpc["network/vpc"] -->|subnet_ids| group[aws_memorydb_subnet_group.this] --> cluster
  sg["network/security-group"] -->|security_group_ids| cluster
  kms["security/kms"] -->|kms_key_arn| cluster
  parameters["aws_memorydb_parameter_group.this[0]"] --> cluster
  cluster --> alarms["observability/cloudwatch/alarm"]
  cluster --> alert[aws_cloudwatch_event_rule.alert] --> topic[Your SNS topic]
  global["aws_memorydb_multi_region_cluster.this[0]"] -->|multi_region_cluster_name| member["aws_memorydb_cluster.member[0]"]
  global -->|global_id| other["Second call, other Region"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_memorydb_cluster.this[0]` | Without `global` | Most inputs |
| `aws_memorydb_cluster.member[0]` | With `global` | The same inputs. Size, shards and version come from the multi-Region cluster |
| `aws_memorydb_multi_region_cluster.this[0]` | With `global.create` | `global`, `engine_version`, `node_type`, `shards` |
| `aws_memorydb_subnet_group.this` | Always | `subnet_ids` |
| `aws_memorydb_user.this` | One for each entry | `users` |
| `aws_memorydb_acl.this` | Always, also when `open_access` does not use it | `users`, `existing_users` |
| `aws_memorydb_parameter_group.this[0]` | With `parameters` | `parameters`, `engine` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One for each entry | `alerts` |
| `terraform_data.created` | Always | Nothing in AWS. It remembers the Region, `global` and vector search of the first apply, and gives the last snapshot a name of its own |

With the first cluster of an account, AWS also makes the role `AWSServiceRoleForMemoryDB`. Whoever runs Terraform needs
`iam:CreateServiceLinkedRole` for that.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Production | `db.r7g.large` or larger, `replicas = 1` or more, subnets in three zones |
| A test or a small app | `db.t4g.small`, `replicas = 0` |
| More memory, or more writes | More `shards`, or a larger `node_type` |
| More reads | More `replicas`. The app must read from replicas (`READONLY`), and can then get data that is a little old |
| Much data, of which little is used each day | `db.r6gd` nodes: AWS keeps values that are not used on an SSD (data tiering). There is no switch, the node type decides |
| Keys that go when the memory is full, as in a cache | `parameters = { maxmemory-policy = "allkeys-lru" }`. By default MemoryDB refuses writes instead |
| Vector search | `parameters = { search-enabled = "yes" }`, one shard, only for a new cluster |
| Reads and writes in several Regions | [`global`](#clusters-in-several-regions) |
| Only a cache, where lost data does not matter | ElastiCache |

**Versions:** today AWS has `7.3` and `7.2` for `valkey`, `7.1` and `7.0` for `redis`. A later 7.x passes the plan, so that you can use it when AWS has it. You always write the version, so you see what runs and nothing changes by itself.
AWS installs patches, and this module turns off the automatic step to a new version: the next plan would try to go back. Redis OSS 6.2 is refused: it has no IAM
login. The AWS docs name no end date for any of these versions.

#### One for many, or one each?

You pay for the nodes, not for each app. Apps can share one cluster.

| Situation | Better |
| --- | --- |
| Several apps | One cluster, and one entry in `users` for each app, with its own keys: `~orders:*` in `access_string` |
| One app needs much memory or has much load | One each: all apps share the memory and the nodes |
| Apps that need their own restore | One each. A snapshot always holds the data of all apps |

#### Users

There is no main user and no password. Each entry of `users` is a user that logs in with IAM:

1. The app gets a role with `connect_policy_json["<label>"]`. It may log in to this cluster as this user, and nothing else.
2. The app makes a token from its role and uses it as the password, with the name in `user_names["<label>"]`. AWS has
   [code for Java and Python](https://docs.aws.amazon.com/memorydb/latest/devguide/auth-iam.html).
3. A token works for 15 minutes, a connection for 12 hours. A client with a credentials provider takes care of both. IAM login does not work inside `MULTI` and `EXEC`.

What a user may do is in `access_string`, with the rules of [Valkey](https://valkey.io/topics/acl/):

| User | `access_string` |
| --- | --- |
| Reads and writes keys that start with `orders:` | `on ~orders:* -@all +@read +@write +@connection -@dangerous +cluster\|slots +cluster\|shards +info` |
| Only reads them | `on ~orders:* -@all +@read +@connection -@dangerous +cluster\|slots +cluster\|shards +info` |
| Everything, also `FLUSHALL` | `on ~* &* +@all` |
| Blocked | `off ~* +@all` |

- Rules count from left to right, so `-@dangerous` after `+@write` takes `FLUSHALL` and `KEYS` away again.
- Publish and subscribe also needs channels, such as `&orders:*`. Scripts and transactions need `+@scripting` and `+@transaction`.
- **Try the string with your client.** Clients in cluster mode ask the cluster for its shards, and some use more commands than others.
- Write `on` yourself: without it AWS blocks the user. Passwords, `nopass` and `reset` are refused.
- A removed user loses its open connections. A changed one keeps them.

**Users with a password** are made by hand, because the Terraform provider would write the password into the state. Put the password in a secret of yours, then:

```bash
aws memorydb create-user --user-name shop-prod-old-batch --access-string "on ~orders:* +@read" \
  --authentication-mode "Type=password,Passwords=$(aws secretsmanager get-secret-value --secret-id <secret ARN> --query SecretString --output text)"
```

Write the name in `existing_users`. A password has 16 to 128 characters without `,` `"` `/` `@`. Somebody with access to your computer can see it while the command runs.

**`open_access = true`** lets everybody who reaches the port do everything, without a login. Only for tests.

#### Connect an app

1. The security group of the cluster allows TCP port 6379 from the app. The complete example shows both sides. The module opens no port.
2. The app gets `endpoint`, `port` and `user_names`. There is one endpoint for reads and writes; the client finds the nodes itself.
3. Only clients in the VPC or in a connected network reach the cluster.

#### Clusters in several Regions

Every Region reads and writes. AWS copies the data to the others, mostly within a second. One call of the module is one Region:

```hcl
locals {
  sessions = { engine_version = "7.3", node_type = "db.r7g.xlarge", shards = 1 }
}

module "sessions_virginia" {
  # ...
  engine_version = local.sessions.engine_version
  node_type      = local.sessions.node_type
  shards         = local.sessions.shards
  global         = { create = true }
}

module "sessions_oregon" {
  # ...
  providers      = { aws = aws.oregon }
  engine_version = local.sessions.engine_version
  node_type      = local.sessions.node_type
  shards         = local.sessions.shards
  global         = { id = module.sessions_virginia.global_id }
}
```

| Setting | Belongs to |
| --- | --- |
| `engine_version`, `node_type`, `shards`, TLS, parameters | All Regions together. **Write the same values in every call**, best from one `locals` as above |
| Key, users, snapshots, windows, `replicas`, tags, alarms, network | Each Region alone |

- **Needs** `valkey` 7.3, and `db.r7g.xlarge` or larger. At most five Regions, one cluster in each, all in one account. AWS offers it in N. Virginia, Ohio, Oregon, N. California, Ireland,
  Frankfurt, London, Tokyo, Sydney, Mumbai, Seoul and Singapore.
- **The name:** AWS puts letters in front, one set for each Region, such as `ldgnf-shop-prod-sessions`. The rest is the name of the cluster of the first call. The output `global_id` has the whole name.
- **It is not the same database as in one Region.** No expiry of keys (TTL), no lists, streams, vector search, data tiering or commands such as `APPEND`. When two Regions
  write the same key at the same time, the last write wins. See [commands](https://docs.aws.amazon.com/memorydb/latest/devguide/multi-Region.SupportedCommands.html).
- **When a Region fails**, nothing switches by itself, and Terraform has nothing to do: send your users to another Region, for example with DNS. There is no main Region that could move.
- **A cluster that already exists cannot join.** AWS does not allow it. Make a new one with `global.create`, and fill it with `restore`.

**Changes:**

| Change | How |
| --- | --- |
| `shards`, `engine_version` | Change them for all calls. The call with `create` does it for all Regions, and the others follow. If a joined call warns about `shards`, look at the next plan: the warning must be gone. A joined call says nothing about another `engine_version`, so use one value for all |
| `node_type` | The provider would delete everything, so the plan stops. Run `aws memorydb update-multi-region-cluster --multi-region-cluster-name <global_id> --node-type <new>`, wait until it is done, change `node_type` in all calls and plan: there must be no change. A provider fix is [open](https://github.com/hashicorp/terraform-provider-aws/pull/48832) |
| `replicas`, users, snapshots | In place, in this Region |
| A new Region | One more call with `global.id` |

**Deletion:**

- AWS deletes a multi-Region cluster only when no Region is left. In one stack, Terraform deletes the joined Regions first, then the first one, then the multi-Region cluster.
- **With two or more Regions the first run can fail** with `InvalidClusterStateFault ... has status updating`, because AWS is still busy with the Region before
  ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/41623)). Run it again.
- In separate stacks, remove the joined Regions first. Do not remove the call with `create` while others exist: it also holds the multi-Region cluster.
- Keep the KMS key of a Region until its cluster is gone.

#### Changes that delete data

For these changes AWS needs a new cluster, and the provider would delete the old one first. The module **stops the plan** and says what to do. A later plan does not delete anything either.

| Change | What to do |
| --- | --- |
| `application`, `environment`, `name`, `cluster_name` | Set `cluster_name` to the name in AWS |
| `encryption`, `kms_key_arn` | Set them as they were, or [move to a new cluster](#move-to-a-new-cluster) |
| `node_type` to or from `db.r6gd` | Stay in the family, or move. A snapshot of a `db.r6gd` cluster fits only `db.r6gd` nodes |
| `network_type` | Set it as it was, or move |
| `search-enabled` in `parameters` | Set it as it was, or move |
| `global` set, removed, or changed between `create` and `id` | Set it as it was, or move |
| `global.id` | Set it as it was |
| Another Region in the provider | Use the old provider for this call, and a second call for the new Region |

- Terraform checks names, keys and network at the plan. If the new key is made in the same run, the check comes only during the apply. The cluster stays also then.
- Should a replacement still come, for example for a `tainted` cluster, Terraform makes the new cluster first (`create_before_destroy`). The name is taken, so AWS answers `ClusterAlreadyExistsFault`, the apply
  fails, and the old cluster is not touched. This is on purpose.
- **You want an empty new cluster with the same name:** `terraform destroy -target='module.<name>.terraform_data.created'` deletes the cluster, with its last snapshot. A normal apply then makes the new one, and its last
  snapshot gets another name. Not tried in AWS.

##### Move to a new cluster

1. Stop the writes of the app. What is written after step 2 is lost.
2. `aws memorydb create-snapshot --cluster-name <old> --snapshot-name <snapshot>`
3. Add a second call with **another `name`**, the new settings and `restore = { snapshot_name = "<snapshot>" }`.
4. Give its `endpoint` to the app, and remove the old call.

Another `cluster_name` alone is not enough: alarms and alert rules take their names from `name`. With the same `name` the new call would write over those of the old one, and removing the old call
would delete them.

#### Deletion

MemoryDB has no deletion protection: neither the API nor the provider has a setting. This is what saves the data:

- **`final_snapshot = true`** (default). When the cluster goes, AWS first makes the snapshot `<cluster name>-final-<8 characters>` and then deletes the cluster. Whoever runs Terraform also needs `memorydb:CreateSnapshot`.
- The 8 characters belong to this cluster. A cluster that you make later with the same name gets others, so a second deletion works too.
- Nobody deletes this snapshot for you, and its storage costs money. It needs the KMS key, so keep the key too.
- **The daily snapshots go together with the cluster.** They do not help after a deletion.
- To change `final_snapshot`, apply it before you delete: Terraform deletes with the last applied value.
- To stop people, deny `memorydb:DeleteCluster` in their IAM policy, or in a policy of the organization.

#### Snapshots and restore

- AWS makes one snapshot each day and keeps it `backup_retention_days` days, 7 by default. There is no point-in-time recovery, and AWS Backup does not list MemoryDB.
- A lost node or zone loses no data, also without snapshots and replicas. Snapshots are for data that somebody deleted or overwrote.
- **Restore always makes a new cluster.** Set `restore` in a new call with another `name`, and give the new `endpoint` to the app.
- Later changes of `restore` are ignored. You can remove it after the first apply.

| Source | Input | Needs |
| --- | --- | --- |
| Snapshot of MemoryDB | `snapshot_name` | The same account and Region. The daily ones are in `aws memorydb describe-snapshots` |
| `.rdb` files of Valkey, Redis OSS or ElastiCache | `s3_arns` | A bucket best in the same Region, files with no encryption but SSE-S3, only one database (number 0) in the files, and this bucket policy: |

```json
{
  "Effect": "Allow",
  "Principal": { "Service": "us-east-1.memorydb-snapshot.amazonaws.com" },
  "Action": ["s3:GetObject", "s3:ListBucket", "s3:GetBucketAcl"],
  "Resource": ["arn:aws:s3:::shop-old-redis", "arn:aws:s3:::shop-old-redis/orders.rdb"]
}
```

The new cluster must have enough memory for the data. If not, it ends as `restore-failed` and you start again.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. The key must be in that account |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow port 6379. Make a role in this account with `connect_policy_json` that the other account may assume. See `partner_role` in the complete example. MemoryDB has no resource policy |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The key must be in that Region |
| Copy it to other Regions | [`global`](#clusters-in-several-regions), for new clusters. AWS has no copy that only reads |

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| Everything in [Changes that delete data](#changes-that-delete-data) | The plan stops |
| `node_type`, `shards`, `replicas` | In place, while the cluster works. AWS starts at once, not in the maintenance window. Fewer shards or smaller nodes work only if the data fits |
| `engine_version` up, `engine` from `redis` to `valkey` | In place and at once. Writes stop for some seconds in each shard. **There is no way back** |
| `parameters` | In place and at once, without a restart. The first and the last parameter change the group of the cluster |
| `users`, `existing_users`, `open_access` | In place. A new user name makes a new user |
| `subnet_ids` of the same VPC | In place. AWS probably refuses to remove a subnet that has a node |
| `subnet_ids` of another VPC | AWS refuses it. Move to a new cluster |
| `security_group_ids`, windows, `backup_retention_days`, `description`, `tags` | In place |

- **Change one big thing at a time**: AWS refuses a larger node type while an upgrade runs, and the other way round. Change users in an apply of their own, because the cluster is busy for a moment.
- Removing `backup_window` or `maintenance_window` keeps the last one.
- Failover changes the role of nodes, not the endpoint. Terraform does not see it and does not undo it.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_memorydb_cluster` | `name` | `application`, `environment`, `name`, or `cluster_name` |
| | `description`, `engine`, `engine_version`, `node_type`, `security_group_ids`, `kms_key_arn`, `network_type`, `maintenance_window` | Same name |
| | `ip_discovery` | `ipv6` with `network_type = "ipv6"`, else `ipv4` |
| | `num_shards`, `num_replicas_per_shard` | `shards`, `replicas` |
| | `data_tiering` | On with `db.r6gd` nodes |
| | `acl_name` | The list of the module, or `open_access` |
| | `subnet_group_name`, `parameter_group_name` | The groups of the module, or the default parameters of AWS |
| | `snapshot_retention_limit`, `snapshot_window`, `final_snapshot_name` | `backup_retention_days`, `backup_window`, `final_snapshot` |
| | `snapshot_name`, `snapshot_arns` | `restore` |
| | `sns_topic_arn` | `notification_topic_arn` |
| | `multi_region_cluster_name` | `global`. The cluster then takes `engine` and `engine_version` from the multi-Region cluster |
| | `tls_enabled`, `auto_minor_version_upgrade` | Always `true`, always `false` |
| | `port`, `name_prefix`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_memorydb_multi_region_cluster` | `multi_region_cluster_name_suffix` | The name of the cluster |
| | `description`, `engine`, `engine_version`, `node_type`, `num_shards`, `tls_enabled` | As for the cluster |
| | `multi_region_parameter_group_name`, `update_strategy`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_memorydb_user` | `user_name`, `access_string` | `users` |
| | `authentication_mode` | Always `iam`. `passwords` would be in the state |
| `aws_memorydb_acl` | `name`, `user_names` | The name of the cluster, `users` and `existing_users` |
| `aws_memorydb_subnet_group` | `name`, `description`, `subnet_ids` | The name of the cluster, a fixed text, `subnet_ids` |
| `aws_memorydb_parameter_group` | `name`, `description`, `family` | The name of the cluster with the engine, a fixed text, `memorydb_valkey7` or `memorydb_redis7` |
| | `parameter` | `parameters` |
| All | `tags` | `tags` plus the governance tags |
| | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Users with a password | The provider writes the password into the state. Use `existing_users` |
| A cluster without TLS | It could only have open access, and TLS can never be turned on later |
| `auto_minor_version_upgrade` | AWS would change the version, and the next plan would try to go back. The provider also makes a new cluster for a change of it. Patches still come |
| `port` | 6379 is what every client expects |
| `ip_discovery` as an input | It matters only with `dual_stack`, where the cluster tells its clients the IPv4 addresses. For IPv6 use `network_type = "ipv6"` |
| Own names of users | Always `<cluster name>-<label>`. A shorter `cluster_name` or label solves a name that is too long |
| An existing access list, subnet group or parameter group | Each cluster has its own, so a change never touches another cluster |
| `multi_region_parameter_group_name` | AWS has only its default group `default.memorydb-valkey7.multiregion`: the API cannot make another one |
| `update_strategy` | AWS uses `coordinated`: all Regions change, or none. `uncoordinated` can leave Regions with different sizes for a long time |
| `name_prefix`, `timeouts` | Names are fixed, and the provider waits two hours |
| Snapshots by hand (`aws_memorydb_snapshot`) | Terraform would delete them again. Use the AWS CLI |
| Reserved nodes | A purchase, and the provider has no resource for it |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Service updates (patches) | `aws memorydb describe-service-updates`, `aws memorydb batch-update-cluster` | Install them soon, at a quiet time |
| Test of a failover | `aws memorydb failover-shard --cluster-name <name> --shard-name 0001` | Try it once before production |
| Other type for a multi-Region cluster | See [Clusters in several Regions](#clusters-in-several-regions) | |

#### What Terraform does not show

- Events, such as a failover: `aws memorydb describe-events --source-name <name> --source-type cluster`.
- What changed in a user made by hand, and in its password.
- Slow commands: `SLOWLOG GET` in the cluster. Refused logins and commands: `ACL LOG`.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app cannot connect | Timeout | Port 6379 in both security groups, and TLS in the client |
| `WRONGPASS` or `NOAUTH` | Error in the app, alarm `login_failures` | The name from `user_names`, a new token, and `connect_policy_json` in the role |
| `NOPERM` | Error in the app, alarms `denied_commands` and `denied_keys` | The `access_string` of the user |
| `MOVED` or `CROSSSLOT` | Error in the app | A client in cluster mode, and keys of one command with the same `{tag}` |
| The memory is full | Alarm `memory`, then writes fail with `OOM` | More `shards`, a larger `node_type`, or a `maxmemory-policy` that removes keys |
| A node fails | Alarm, message of `notification_topic_arn` | Nothing: a replica takes over in seconds. With `replicas = 0` the shard takes no writes until the node is back. No data is lost |
| No capacity in a zone (`InsufficientClusterCapacityFault`) | The apply fails | Another `node_type`, or more zones |
| A subnet in a zone without MemoryDB | The apply fails | [Zones that work](https://docs.aws.amazon.com/memorydb/latest/devguide/subnetgroups.html): in `us-east-1` not `use1-az3` |
| Not enough free addresses in a subnet | Scaling fails | Larger subnets |
| The KMS key is off or deleted | The cluster cannot be changed or repaired, and is lost after a hardware failure | Never delete the key while a cluster or snapshot uses it |
| The plan says that the cluster `is tainted` | A first apply ran too long or failed. The next one stops with `already exists`, and nothing is deleted | If the cluster is fine: `terraform untaint 'module.<name>.aws_memorydb_cluster.this[0]'` (`member[0]` with `global`). If not, for example `restore-failed`: delete it with `aws memorydb delete-cluster` and apply again. The same way for an access list, user or subnet group |
| The first apply failed before the cluster was made, and you correct `global`, `search-enabled` or the Region | The plan stops, although there is no cluster | Apply with `-replace='module.<name>.terraform_data.created'`. **Only while there is no cluster.** Other inputs can just be corrected |
| A deletion fails with `SnapshotAlreadyExistsFault` | An earlier try already made the last snapshot, but did not delete the cluster | Delete that snapshot with the AWS CLI, and run again |
| The multi-Region cluster is behind | Alarm `global_lag` | Look at the health of the other Region, and send users to a healthy one |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Nodes in a cluster | 90. The plan allows 500, for accounts with a higher quota | Yes |
| Nodes in an account and Region | 300 | Ask AWS |
| Nodes in a shard | 6: one primary and 5 replicas | No |
| Parameter groups, subnet groups in a Region | 150 or 300 each: two AWS pages differ | Ask AWS |
| Subnets in a subnet group | 20 | Ask AWS |
| Users in a Region, access lists in a Region | 2000, 200 | Ask AWS |
| Users in an access list | 100 | Ask AWS |
| Regions in a multi-Region cluster | 5 | No |

See [MemoryDB quotas](https://docs.aws.amazon.com/memorydb/latest/devguide/quota-limits.html).

### Security & Compliance Guardrails

- **Only named users**, with IAM and without passwords. `open_access` is a visible choice.
- **TLS cannot be off.** AWS accepts 1.2 and newer.
- **Never public:** the nodes have only private addresses in your VPC, and the module opens no port.
- **No secret in the state.** A password in `access_string` stops the plan.
- **The name of the cluster is public.** AWS makes a certificate for it, and all public certificates are in a public list (Certificate Transparency). Never write a customer or a secret in it.

#### Encryption

- MemoryDB always encrypts what it writes to disk: the log, snapshots and the SSD of `db.r6gd`. `encryption` chooses only the key: `customer_key` (default) or `aws_key`. It can never change.
- The key must be symmetric, enabled, in this account and Region. The plan checks it. A replica of a multi-Region key works too, by its own ARN.
- **Key policy:** MemoryDB makes one grant for the cluster and one for each snapshot, with the rights of whoever runs Terraform. That role needs at least
  `kms:DescribeKey` and `kms:CreateGrant` (AWS has no list for MemoryDB, so this is not confirmed). A key from `security/kms` lets IAM policies decide, so nothing has to be added. To limit it, use the condition `kms:ViaService` with `memorydb.<region>.amazonaws.com`.
- AWS changes the key material each year, if you turn that on in the key. Another key needs a new cluster.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for MemoryDB. `final_snapshot` is on by default, and changes that would delete the cluster stop the plan |
| Backup and recovery | A snapshot each day for 7 days, and `restore`. No AWS Backup: its list of services does not have MemoryDB |
| KMS encryption | Your key by default, or the key of AWS. Never off |
| Encryption in transit | Always TLS |
| Logs | MemoryDB writes no logs to CloudWatch: neither the API nor the provider has a setting. Slow commands stay in the cluster (`SLOWLOG`). CloudTrail records changes |
| Alarms and alerts | `alarms`, `alerts` and `notification_topic_arn`, off by default |
| IAM | One policy for each user, for this cluster only. The module needs no role |
| Public access | Never. AWS has no public endpoint for a cluster |
| High availability | One replica in another zone by default. `global` for other Regions |
| Secrets | None |
| Cost | Each node costs money for each hour, also without traffic. One snapshot for each cluster is free. They end after 7 days, but the last one stays |

#### Alarms

Off by default. `create = true` turns on every alarm with a default. Each looks at the worst node of the cluster, also when nodes come and go.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `cpu` | `CPUUtilization` | Above it for 15 minutes, in percent. AWS says 90 divided by the number of CPUs | 45 with 2 CPUs (`db.t4g`, `large`), else only with a threshold |
| `engine_cpu` | `EngineCPUUtilization` | Above it for 15 minutes, in percent | 90 |
| `memory` | `DatabaseCapacityUsagePercentage` | Above it for 15 minutes, in percent, with the SSD of `db.r6gd` | 80 |
| `free_memory` | `FreeableMemory` | **Less** than this for 15 minutes, in bytes | 100000000 |
| `login_failures` | `AuthenticationFailures` | More failed logins in one minute | 0 |
| `denied_commands`, `denied_keys` | `CommandAuthorizationFailures`, `KeyAuthorizationFailures` | More refused requests in one minute | 0 |
| `replica_lag` | `ReplicationLag` | A replica is more seconds behind for 15 minutes. Only with `replicas` | 30 |
| `write_throughput` | `MaxReplicationThroughput` | More bytes each second at the peak, for 15 minutes. Above 100 MB AWS slows down writes | 100000000 |
| `global_lag` | `MultiRegionClusterReplicationLag` | More milliseconds behind another Region for 15 minutes. Only with `global` | 60000 |
| `evictions` | `Evictions` | More keys removed in one minute, for 15 minutes | Only with a threshold |
| `connections` | `CurrConnections` | More clients on one node for 15 minutes. AWS allows 65000 | Only with a threshold |

- **Check once after the apply that `memory` leaves the state "Insufficient data".** AWS documents the metrics, but shows their dimensions only in an old example. The alarms use
  a query on `ClusterName`, which is in that example. For `global_lag` AWS names no dimension at all, so it is **not confirmed** that this alarm gets data.
- The thresholds of `memory`, `replica_lag` and `global_lag` are our choice, the others follow the AWS docs.
- An encrypted topic must allow `cloudwatch.amazonaws.com`, also in its key policy. The complete example shows it.

#### Alerts and messages

| | `alerts` | `notification_topic_arn` |
| --- | --- | --- |
| Tells you | Who changed or deleted something: `deleted`, `access_changed` (users and access list), `changed` (other settings, not in the default) | What AWS did: failover, a node replaced, a snapshot failed, scaling done |
| How | EventBridge rules on calls in CloudTrail. Needs a trail in this Region | MemoryDB itself |
| Topics | One for each entry, encrypted or not. The topic and its key must allow `events.amazonaws.com` | **One, in this account and Region, and without encryption** |
| Choose events | `events` | No, all of them |

- AWS says clearly: do not use an encrypted topic for `notification_topic_arn`. It must be in this account; that it must be in this Region too is our rule, AWS says nothing about it. `integration/sns` always encrypts, so make this topic yourself. The messages have names of clusters and nodes, no data. If AWS turns the topic
  off, each plan shows a change of `sns_topic_arn`.
- MemoryDB sends no failover events to EventBridge, [only calls](https://docs.aws.amazon.com/eventbridge/latest/ref/events-ref-memorydb.html).
- `alerts` also come when Terraform makes the change. They do not see changes of the multi-Region cluster.
- AWS shows the CloudTrail fields for clusters and users. For the access list the field `aCLName` comes from the call `CreateCluster`; that `UpdateACL` has the same is not confirmed.

#### Sandbox test

- Needs `us-east-1` with the zones `a` and `b`, and `us-west-2` with the zone `a`. If MemoryDB is not in one of them, change the zone in the file.
- It runs two `db.t4g.small` nodes, then two to four `db.r7g.xlarge` nodes in two Regions. **They cost money while the test runs**, and it takes hours.
- It checks that AWS accepts the names, the key, the access string, the parameters and the alarms, that a second plan is empty, and that a second Region joins and follows a change of the shards.
  **It does not log in**, because that needs a client in the VPC.
- Deleting the two Regions can fail once, see [Clusters in several Regions](#clusters-in-several-regions). Then delete the rest by hand.
- The role `AWSServiceRoleForMemoryDB` stays. The KMS key is deleted after 7 days.

#### AWS references

- [Engine versions](https://docs.aws.amazon.com/memorydb/latest/devguide/engine-versions.html), [node types](https://docs.aws.amazon.com/memorydb/latest/devguide/nodes.supportedtypes.html), [data tiering](https://docs.aws.amazon.com/memorydb/latest/devguide/data-tiering-prerequisites.html), [parameters](https://docs.aws.amazon.com/memorydb/latest/devguide/parametergroups.redis.html), [vector search](https://docs.aws.amazon.com/memorydb/latest/devguide/vector-search-limits.html)
- [Users and access lists](https://docs.aws.amazon.com/memorydb/latest/devguide/clusters.acls.html), [IAM login](https://docs.aws.amazon.com/memorydb/latest/devguide/auth-iam.html), [encryption at rest](https://docs.aws.amazon.com/memorydb/latest/devguide/at-rest-encryption.html), [in transit](https://docs.aws.amazon.com/memorydb/latest/devguide/in-transit-encryption.html)
- [Snapshots](https://docs.aws.amazon.com/memorydb/latest/devguide/snapshots.html), [files from S3](https://docs.aws.amazon.com/memorydb/latest/devguide/snapshots-seeding-redis.html), [deletion](https://docs.aws.amazon.com/memorydb/latest/devguide/getting-started.html)
- [Several Regions](https://docs.aws.amazon.com/memorydb/latest/devguide/multi-region.html), [their limits](https://docs.aws.amazon.com/memorydb/latest/devguide/multi-region.prereq.html), [scaling them](https://docs.aws.amazon.com/memorydb/latest/devguide/multi-Region.Scaling.html)
- [Metrics](https://docs.aws.amazon.com/memorydb/latest/devguide/metrics.memorydb.html), [what to watch](https://docs.aws.amazon.com/memorydb/latest/devguide/metrics.whichshouldimonitor.html), [messages to SNS](https://docs.aws.amazon.com/memorydb/latest/devguide/memorydbsns.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 MemoryDB was in none of the AWS lists of retired services, and none of the
arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_db" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine_version     = "7.3"
  node_type          = "db.t4g.small"
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]

  users = {
    app = { access_string = "on ~orders:* -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info" }
  }
}
```

### Complete Production Example

1. `orders_db` uses every input except `open_access` and `global`: two shards with two replicas, two users with IAM and one made by hand, filled from a file of an old Redis.
   The full name would be too long, so it has a `cluster_name`.
2. `orders_app_role` is the app. `partner_role` lets a role of another account read. The networks must be connected for that, which is not part of the example.
3. `sessions_virginia` and `sessions_oregon` are one cluster in two Regions, made in one run.
4. `search_test` is a small Redis OSS cluster with vector search and open access, without snapshots, for tests.

These must exist before: the user `shop-prod-old-batch`, the topic `memorydb-messages` without encryption, the bucket `shop-old-redis` with its policy, a CloudTrail trail, and the subnets and security group
in Oregon. All IDs are placeholders.

These cannot be combined: `users` or `existing_users` with `open_access`, `parameters` with `global`, `restore` with `global.id`, `kms_key_arn` with `aws_key`.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = local.region
}

provider "aws" {
  alias  = "oregon"
  region = "us-west-2"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-db-alerts"
  app_access = "-@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info"
  sessions   = { engine_version = "7.3", node_type = "db.r7g.xlarge", shards = 1 }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    db  = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id

  egress = {
    db = { security_group_id = module.db_security_group.id, from_port = 6379 }
  }
}

module "db_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-db"
  description = "MemoryDB clusters of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 6379 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-db"

  service_principals = {
    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "kms_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.oregon }

  application = "shop"
  environment = "prod"
  name        = "orders-db"
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "db-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders_db" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application            = "shop"
  environment            = "prod"
  name                   = "orders-and-customers-of-all-shops"
  cluster_name           = "shop-prod-orders"
  description            = "Orders and customers"
  tags                   = { Team = "orders" }
  engine                 = "valkey"
  engine_version         = "7.3"
  node_type              = "db.r7g.large"
  shards                 = 2
  replicas               = 2
  subnet_ids             = module.vpc.subnet_ids["db"]
  security_group_ids     = [module.db_security_group.id]
  network_type           = "ipv4"
  parameters             = { maxmemory-policy = "volatile-lru", timeout = "300" }
  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  backup_retention_days  = 14
  backup_window          = "01:00-02:00"
  final_snapshot         = true
  maintenance_window     = "sun:03:00-sun:04:00"
  notification_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:memorydb-messages"
  restore                = { s3_arns = ["arn:aws:s3:::shop-old-redis/orders.rdb"] }

  users = {
    app     = { access_string = "on ~orders:* ~customers:* ${local.app_access}" }
    reports = { access_string = "on ~orders:* -@all +@read +@connection -@dangerous +cluster|slots +cluster|shards +info" }
  }

  existing_users = ["shop-prod-old-batch"]

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["denied_keys"]
    thresholds    = { connections = 5000, evictions = 100, engine_cpu = 80 }
  }

  alerts = {
    team = { sns_topic_arn = module.alerts.arn, events = ["access_changed", "changed", "deleted"], enabled = true }
  }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    connect-to-db = { json = module.orders_db.connect_policy_json["app"] }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-orders"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    connect-to-db = { json = module.orders_db.connect_policy_json["reports"] }
  }
}

module "sessions_virginia" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine_version     = local.sessions.engine_version
  node_type          = local.sessions.node_type
  shards             = local.sessions.shards
  subnet_ids         = module.vpc.subnet_ids["db"]
  security_group_ids = [module.db_security_group.id]
  kms_key_arn        = module.kms.arn
  global             = { create = true }
  users              = { app = { access_string = "on ~* ${local.app_access}" } }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { global_lag = 30000 }
  }
}

module "sessions_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"
  providers = { aws = aws.oregon }

  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine_version     = local.sessions.engine_version
  node_type          = local.sessions.node_type
  shards             = local.sessions.shards
  replicas           = 2
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = module.kms_oregon.arn
  global             = { id = module.sessions_virginia.global_id }
  users              = { app = { access_string = "on ~* ${local.app_access}" } }
}

module "search_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application           = "shop"
  environment           = "dev"
  name                  = "search"
  engine                = "redis"
  engine_version        = "7.1"
  node_type             = "db.t4g.medium"
  replicas              = 0
  subnet_ids            = module.vpc.subnet_ids["db"]
  security_group_ids    = [module.db_security_group.id]
  encryption            = "aws_key"
  open_access           = true
  parameters            = { search-enabled = "yes" }
  backup_retention_days = 0
  final_snapshot        = false
}

output "orders_db" {
  description = "Give it to the orders app."
  value       = { host = module.orders_db.endpoint, port = module.orders_db.port, user = module.orders_db.user_names["app"] }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change stops the plan, unless cluster_name is set. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change stops the plan, unless cluster_name is set. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change stops the plan, unless cluster_name is set. | `string` | **Required** | Yes |
| `cluster_name` | Own name of the cluster, for when `<application>-<environment>-<name>` is longer than the 40 characters that AWS allows. It is part of the endpoint and of public certificate logs, so never write a secret or customer name in it. A change stops the plan. | `string` | `null` | No |
| `tags` | Additional tags of everything that the module makes. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `description` | Text about the cluster, at most 255 characters. Not encrypted. | `string` | `null` | No |
| `engine` | Engine: valkey (default) or redis. redis can change to valkey in place, together with engine_version. AWS cannot go back. | `string` | `"valkey"` | No |
| `engine_version` | Version of the engine: 7.2 or later for valkey (AWS has 7.2 and 7.3), 7.0 or later for redis (7.0 and 7.1). A higher one is an upgrade in place, a lower one is refused by AWS. AWS installs patches itself, but never a new version. In a call with global.id it changes nothing: the call with global.create decides for all Regions. | `string` | **Required** | Yes |
| `node_type` | Size of every node: db.r7g.* or db.r6g.* (large to 16xlarge), db.r6gd.* (xlarge to 8xlarge) with data tiering, db.t4g.small or db.t4g.medium for tests and small apps. A change is made in place, but to or from db.r6gd stops the plan. With global: db.r7g.xlarge or larger, and a change needs an AWS CLI command first, see the README. | `string` | **Required** | Yes |
| `shards` | Number of shards, 1 by default. Each shard has a part of the data, so more shards give more memory and more writes. Can change while the cluster runs. AWS allows 90 nodes in a cluster before you ask for more. In a call with global.id it counts only for the start: the call with global.create changes it for all Regions. | `number` | `1` | No |
| `replicas` | Copies of each shard in other zones, 0 to 5. They answer reads and take over when the primary fails. 1 by default. With 0 no data is lost when a node fails, but the shard takes no writes until AWS has a new node. You pay for every node and hour. | `number` | `1` | No |
| `subnet_ids` | Private subnets for the nodes, all in one VPC and in zones that MemoryDB supports. At least two in different zones with replicas. A change of the VPC needs a new cluster. | `list(string)` | **Required** | Yes |
| `security_group_ids` | Your security groups for the nodes. They must allow TCP port 6379 from the apps. The module opens nothing itself. | `list(string)` | **Required** | Yes |
| `network_type` | Addresses of the nodes: ipv4 (default), ipv6 or dual_stack. The subnets must fit. A change stops the plan. | `string` | `"ipv4"` | No |
| `users` | Users with IAM login, by a label of yours. There are no passwords. access_string: what the user may do, such as "on ~orders:* -@all +@read +@write +@connection -@dangerous +cluster\|slots +cluster\|shards +info"; the README explains it. The name for the login is `<cluster name>-<label>`, at most 40 characters. At least one user, except with existing_users or open_access. | `map(object({...}))` | `{}` | No |
| `existing_users` | Names of MemoryDB users that you made by hand, for example with a password. They must be in the same account and Region. The module only adds them to the access list. It never knows a password. | `set(string)` | `[]` | No |
| `open_access` | true lets everybody who reaches the port read, change and delete all data, without a login (access list open-access of AWS). false by default. TLS stays on. | `bool` | `false` | No |
| `parameters` | Settings of the engine, such as { maxmemory-policy = "allkeys-lru" }. Without any, the cluster has the defaults of AWS. They work at once, without a restart. search-enabled = "yes" turns on vector search, only for a new cluster. Not with global, where AWS allows only its defaults. | `map(string)` | `{}` | No |
| `encryption` | Encryption at rest: customer_key (default) uses kms_key_arn, aws_key uses the key of the service. MemoryDB always encrypts. A change stops the plan. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key in this Region. Required while encryption is customer_key. Create it with security/kms and pass its arn. Snapshots use it too, so keep the key as long as you need them. A change stops the plan. | `string` | `null` | No |
| `backup_retention_days` | How many days AWS keeps the snapshot of each day, 0 to 35. 7 by default, 0 turns the daily snapshots off. AWS deletes them together with the cluster. | `number` | `7` | No |
| `backup_window` | Time of day for the daily snapshot in UTC, at least one hour, such as 01:00-02:00. By default AWS picks it. Removing it later keeps the last window. | `string` | `null` | No |
| `final_snapshot` | true (default) makes a last snapshot when the cluster is deleted, with the name `<cluster name>-final-<8 characters>`. MemoryDB has no deletion protection, so this snapshot is what saves the data. Nobody deletes it for you, and its storage costs money. Apply a change before you delete the cluster. | `bool` | `true` | No |
| `restore` | Fills a new cluster with data: snapshot_name is a MemoryDB snapshot in this account and Region, s3_arns are ARNs of .rdb files in S3. Exactly one of them. Counts only when the cluster is made, later changes are ignored. | `object({...})` | `null` | No |
| `maintenance_window` | Weekly time for updates in UTC, 1 to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks an hour. Removing it later keeps the last window. | `string` | `null` | No |
| `global` | One cluster over several Regions, where each Region reads and writes. null (default): a cluster in one Region. create = true: this call makes the multi-Region cluster and its first Region. id: this call adds its Region; pass the output global_id of the first call. The multi-Region cluster has the name of the cluster of the first call, with letters from AWS in front. Needs valkey 7.3 and db.r7g.xlarge or larger. Setting or removing it later stops the plan. | `object({...})` | `null` | No |
| `notification_topic_arn` | SNS topic for messages of MemoryDB itself, such as a failover, a node that is replaced or a snapshot that failed. All messages, without a filter. It must be a standard topic of this account and Region WITHOUT encryption: AWS does not support an encrypted one here. Off by default. | `string` | `null` | No |
| `alarms` | CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. connections and evictions exist only with an entry in thresholds, because only you know what is normal, and so does cpu on nodes with 4 or more CPUs. The README lists all keys. | `object({...})` | `{}` | No |
| `alerts` | Messages about changes of this cluster to an SNS topic, by your own label, off by default. events: deleted, access_changed (users and access list) and changed (all other settings, also by Terraform); default all but changed. enabled = false pauses it. They need a CloudTrail trail in this Region. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the cluster, which is its ID in AWS. | No |
| `arn` | ARN of the cluster. | No |
| `endpoint` | Address of the cluster, for a client in cluster mode with TLS. There is one for reads and writes. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `port` | Port of the cluster, 6379. Pass it to the rule of the cluster in network/security-group. | No |
| `connect_policy_json` | IAM policy that may log in to this cluster as one user, by the label in users. For inline_policies of security/iam/role. | No |
| `user_names` | Label in users to the name for the login. Pass it to the environment variables of the app. | No |
| `global_id` | Name of the multi-Region cluster in AWS, with the letters that AWS puts in front. Pass it to global.id of this module in another Region. Null without global. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
