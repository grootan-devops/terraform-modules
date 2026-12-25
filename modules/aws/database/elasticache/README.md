# AWS ElastiCache Module

Creates one ElastiCache cache: a cache in memory with Valkey, Redis OSS or Memcached. `type` says if it grows by itself (`serverless`, the
default) or runs on nodes of a size that you choose (`cluster`).

With only the required inputs you get a private Valkey cache without nodes, over the zones of your subnets, encrypted with your key and only
with TLS. Your apps log in as the users you name, with IAM. AWS makes a backup each day and keeps it for one day. Alarms are off.

> **Serverless without `usage_limits` has no upper end for the size and the bill.** You pay for the stored data and for the requests, and also
> for an empty cache: at least for 100 MB with Valkey, and for 1 GB with the others. **A cluster costs money for every node and every hour, also without
> traffic.** For tests of a cluster use `cache.t4g.micro` with `replicas = 0`. See [prices](https://aws.amazon.com/elasticache/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app["App"] -->|"endpoint, TLS"| cache["serverless: aws_elasticache_serverless_cache.this[0]<br/>cluster: aws_elasticache_replication_group.this[0]<br/>Memcached: aws_elasticache_cluster.this[0]"]
  role[security/iam/role of the app] -->|connect_policy_json| cache
  subnets["network/vpc"] -->|subnet_ids| cache
  sg["network/security-group"] -->|security_group_ids| cache
  key["security/kms"] -->|kms_key_arn| cache
  users["users"] --> user[aws_elasticache_user.this] --> usergroup["aws_elasticache_user_group.this[0]"] --> cache
  secret["security/secrets-manager"] -->|"users[*].password.secret_arn, read during the apply"| user
  cache --> alarms[observability/cloudwatch/alarm]
  cache -->|"serverless: alerts"| rule[aws_cloudwatch_event_rule.alert] --> topic["integration/sns"]
  settings["cluster: parameters, cluster_mode"] --> parameters["aws_elasticache_parameter_group.this[0]"] --> cache
  scaling["cluster: auto_scaling"] --> target["aws_appautoscaling_target, aws_appautoscaling_policy"] --> cache
  cache -->|"cluster: global.create"| global["aws_elasticache_global_replication_group.this[0]"] -->|global_id| second["This module in another Region, global.id"]
  cache -->|"cluster: logs"| logs[observability/cloudwatch/log-group]
  cache -->|"cluster: notification_topic_arn"| plain["Your SNS topic, not encrypted"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_elasticache_serverless_cache.this[0]` | `type = "serverless"` | `engine`, `engine_version`, `cluster_name`, `usage_limits`, network, key and backup inputs |
| `aws_elasticache_replication_group.this[0]` | `type = "cluster"`, Valkey and Redis OSS | `engine`, `engine_version`, `node_type`, `cluster_mode`, `shards`, `replicas` and most other inputs |
| `aws_elasticache_cluster.this[0]` | `type = "cluster"`, Memcached | `memcached`, `engine_version`, `node_type` |
| `aws_elasticache_subnet_group.this[0]` | `type = "cluster"` | `subnet_ids` |
| `aws_elasticache_parameter_group.this[0]` | `type = "cluster"`, unless `global.id` | `parameters`, `cluster_mode`, `engine_version` |
| `aws_elasticache_user.this[<label>]`, `aws_elasticache_user_group.this[0]` | With `users` | `users` |
| `aws_elasticache_user.default[0]` | Redis OSS with `users` | A user `default` that is off, see [Users](#users) |
| `aws_elasticache_global_replication_group.this[0]` | With `global.create` | `global` |
| `aws_appautoscaling_target.this`, `aws_appautoscaling_policy.this` | With `auto_scaling` | `auto_scaling` |
| `aws_appautoscaling_scheduled_action.this["<shards or replicas>/<label>"]` | One for each schedule | `auto_scaling.shards.schedules`, `auto_scaling.replicas.schedules` |
| `terraform_data.scaling_limits`, `terraform_data.schedule_limits` | With `auto_scaling`. They make the scaling new when `min` or `max` changes. Nothing in AWS | - |
| `terraform_data.created` | Always | Nothing in AWS. It remembers that the first apply is over, and stops a change of `type`, of the Region, from or to Memcached, and of `global.id` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | For each entry | `alerts` |
| `module.log_group` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | With `logs.create` | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

#### Serverless or cluster

| | `type = "serverless"` (default) | `type = "cluster"` |
| --- | --- | --- |
| Size | Grows and shrinks by itself | You choose `node_type`, `shards` and `replicas` |
| You pay for | Data and requests | Every node and hour, also without traffic |
| Fits | Traffic that changes or that nobody knows yet, small apps, first versions | Steady, high traffic |
| The app needs a client for clusters | Yes, for Valkey and Redis OSS | Only with `cluster_mode` |
| Ports to open | 6379 and 6380, Memcached 11211 and 11212 | 6379, Memcached 11211, or `port` |
| Logs, own settings of the engine, copy in another Region, lasting writes | No | Yes |
| Encryption of Memcached at rest | Yes | No |
| Address on the internet | Possible, `public_access` | No |
| `engine_version` | Major version, such as `9` | With the minor version, such as `9.1` |
| `backup_window` | A time, `03:00` | A window, `03:00-04:00` |
| `restore` | `snapshot_arns` | `snapshot_name` or `s3_arns` |
| Only here | `public_access`, `usage_limits`, `alerts` | `node_type` (required), `cluster_mode`, `shards`, `replicas`, `memcached`, `port`, `parameters`, `durability`, `auto_scaling`, `global`, `final_snapshot`, `maintenance_window`, `apply_immediately`, `logs`, `notification_topic_arn` |

- **Serverless is the default** because it needs no size, is always over several zones, encrypts every engine and costs little for a small app. Set
  `usage_limits` in production.
- An input of the other type stops the plan with a message that says what to use.
- **`type` cannot change later: the plan stops.** Another type is another cache in AWS. To move, make a second call with another `name`, fill it with
  `restore`, move the apps, and remove the old call.

The smallest cluster:

```hcl
module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine_version     = "9.1"
  node_type          = "cache.t4g.small"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  users = {
    app = { access_string = "on ~* +@all" }
  }
}
```

#### Engines and versions

| `engine` | `engine_version`, serverless | `engine_version`, cluster | Remarks |
| --- | --- | --- | --- |
| `valkey` | `9`, `8`, `7` | `9.2`, `9.1`, `9.0`, `8.2`, `8.1`, `8.0`, `7.2` | **Take this one.** The open successor of Redis OSS, with the same commands and a lower price |
| `redis` | `7` (AWS runs 7.1) | `7.1`, `7.0` | For apps that really need it. AWS offers no newer one |
| `memcached` | `1.6` | `1.6.22`, `1.6.17`, `1.6.12`, `1.6.6` | Simple keys and values, **without users**. On nodes also no encryption at rest, no backups, no replicas and no logs |

**Serverless:** you choose only the major version. AWS installs minor versions and patches by itself, without an interruption. A higher major version of
Valkey is in place and keeps the data. **There is no way back.**

**Cluster:**

- **Redis OSS 6 and older are refused.** Versions 4 and 5 are in extended support since 2026-02-01: AWS then takes extra money for an old
  version. Version 6 goes there on 2027-02-01. AWS names no such date for Valkey, Redis OSS 7 and Memcached.
- `engine_version` has no default, because the version decides about commands and clients.
- A higher version is in place, one node after the other. With `apply_immediately = false` it waits for the maintenance window. For Memcached it
  empties the cache.
- **AWS does not raise the version by itself:** the module turns `auto_minor_version_upgrade` off. Otherwise AWS would go from 9.1 to 9.2,
  Terraform would want 9.1 back, and that means a new, empty cache. Security updates of the nodes still come in the maintenance window.
- If you apply a service update of the type `engine-update`, or change the version in the console, set `engine_version` to the new
  version **before** the next apply.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Not to think about the size | `type = "serverless"`, with `usage_limits` |
| A test of a cluster | `node_type = "cache.t4g.micro"`, `replicas = 0` |
| A cluster for production | `cache.r7g.large` or larger, `replicas = 1` or 2. This is the default apart from the size |
| More reads | More `replicas`, and `reader_endpoint` in the app |
| More data or writes than one node can hold | `cluster_mode = "enabled"` and more `shards`. The app needs a client for clusters |
| Much data that is seldom read | A type with `gd`, such as `cache.r7gd.xlarge`: values that are not used go to a disk |
| Numbers that follow the traffic | `auto_scaling` |
| Writes that must not be lost | `durability` |
| Reads near users in another Region, or a second Region for a disaster | `global` |
| The simplest cache, and lost data does not matter | `engine = "memcached"`, in both types |

Everything below the first row is for `type = "cluster"`.

**Node types:** `m`, `r` and `c` are for steady traffic: `r` has the most memory, `c` the fastest network. `t3` and `t4g` are small and share their
CPU. The module takes the families t3, t4g, m5, m6g, m7g, m8g, r5, r6g, r7g, r8g, c7gn, c8gn, r6gd, r7gd and r8gd. AWS has no m8g, r8g, c8gn, r7gd and
r8gd for Redis OSS. The older m4 and r4 still exist and are refused. t2 is retired: AWS makes no new ones.

#### One for many, or one each?

You pay for the nodes of a cluster, not for each app. Apps can share one cache.

| Situation | Better |
| --- | --- |
| Several apps with Valkey or Redis OSS | One cache, and one entry in `users` for each app, with its own keys: `"on ~orders:* -@all +@read +@write +@connection"` |
| One app fills the memory or has much load | One each: all apps share the memory. When it is full, keys of the other apps can be removed too |
| Memcached | One each. It has no users, so every app can read and delete everything |
| A small app that is often idle | `type = "serverless"`, one for each app |

#### Limits of a serverless cache

| Input | At `max` | `min` |
| --- | --- | --- |
| `usage_limits.storage_gb` | AWS removes items that have a TTL. If there are none, writes fail | Is always ready, and paid also when it is empty |
| `usage_limits.ecpu_per_second` | AWS slows down requests | The same. Set it an hour before a known peak, because AWS needs up to 60 minutes |

An ECPU is the unit for work: about 1 KB that is read or written. For the numbers of your app look at the metric
`ElastiCacheProcessingUnits`.

**To take a single number away**, remove the whole `usage_limits`, apply, and set the rest again. AWS keeps a limit that is only left out next to
others. Removing the whole input removes all limits.

#### Public access of a serverless cache

`public_access = true` gives the cache an address on the internet, without a VPC. It is off by default. AWS offers it only for Valkey 9 and
later.

- Then only the login protects the data. Every user must log in with IAM, and the plan refuses passwords. For an own `user_group_id` you must
  check that yourself.
- The client needs TLS 1.3, and the network of the client must allow outgoing port 6379.
- It cannot be changed later, in both directions.
- For normal apps take the private cache. The public one is for tests from a laptop, or for apps outside AWS.

#### Shards and replicas

Only for `type = "cluster"`.

| `cluster_mode` | Data | Endpoint for the app |
| --- | --- | --- |
| `disabled` (default) | All on one primary, copied to the replicas | `endpoint` for writes, `reader_endpoint` for reads |
| `enabled` | Spread over `shards`, each with its own replicas | `endpoint` only. The client finds the nodes |
| `compatible` | One shard. The step between the two | `endpoint` changes to the one for clusters |

- `shards` and `replicas` can change while the cache runs. AWS moves the data.
- **From `disabled` to `enabled`** without losing data, for Valkey and for Redis OSS 7: set `compatible`, apply, move all apps to a client
  for clusters and to the new `endpoint`, set `enabled`, apply. Use `apply_immediately = true`, at least one replica, and no other change in the
  same apply. The app may only use database 0. There is no way back from `enabled`.
- With a replica, AWS makes it the primary when the primary fails. **Without a replica the data is gone.**
- With a replica the nodes are always in more than one zone, so give subnets in at least two.
- To go from or to `replicas = 0`, set `apply_immediately = true`, because AWS changes the failover first.

#### Auto scaling

Only for `type = "cluster"`.

`auto_scaling` changes `shards`, `replicas` or both between `min` and `max`.

- It needs `cluster_mode = "enabled"` and a size of `large`, `xlarge` or `2xlarge`, and does not work in a global datastore.
- `shards` and `replicas` are the numbers at the first apply. After that only auto scaling changes them, and **the next plan does not undo it**:
  Terraform sends no numbers any more.
- If you turn it on for a running cache, the numbers stay as they are.
- **Before you turn it off**, set `shards` and `replicas` to the present numbers from the console, or Terraform changes them to the old ones.
- `metric = "memory"` works best with `parameters = { maxmemory-policy = "noeviction" }`. With `gd` types it counts the disk too.
- AWS adds at least 20 percent of the shards at a time, and takes shards away only when the use is below 75 percent of the target.
  `scale_in = false` never takes any away.
- **By time:** `schedules` set another `min` and `max` at a time, such as more in the morning and less at night. They stay until the next schedule. A higher `min` works at once, without waiting for load,
  and a lower `max` takes nodes away. `expression` is `cron(...)` with six fields, `rate(...)` or `at(...)` for one time.
- Terraform does not set back what a schedule changed. A new `min` or `max` makes the scaling again with the normal limits, until the next schedule runs. The nodes stay as they are.
  A schedule with a lower `max` takes shards away also with `scale_in = false`.
- AWS makes two alarms for each policy, and the role `AWSServiceRoleForApplicationAutoScaling_ElastiCacheRG`. Do not change them.
- For `replicas` the target is 35 to 70 percent. We did not find a range for shards.

#### Data tiering

Only for `type = "cluster"`.

A `node_type` with `gd` keeps the keys and the values in use in memory, and moves the others to a disk in the node. It is made for apps that use up to 20
percent of their data often. The module turns it on by itself, because AWS always wants it for these types.

- It needs Valkey 7.2, or Redis OSS with `r6gd`.
- You cannot change between types with and without `gd`: the plan stops. A backup of a `gd` cache fits only into another `gd` cache.
- `maxmemory-policy` can be `volatile-lru`, `allkeys-lru`, `noeviction`, `volatile-lfu` or `allkeys-lfu`. In a running cache AWS allows only a change
  within the first three, or within the last two.
- The alarm `memory` counts memory and disk together.

#### Durability

Only for `type = "cluster"`.

By default a cache can lose the last writes when a node fails. With Valkey 9, `durability` writes them also into a log over several zones.

| `durability` | A write is confirmed | Can be lost |
| --- | --- | --- |
| Not set, or `disabled` | At once | Writes that no replica has yet. All data, if every node of a shard fails |
| `async` | At once. If the log is more than 10 seconds behind, the cache refuses writes | Up to 10 seconds |
| `sync` | After it is in the log, some milliseconds later | Nothing that was confirmed |

- It needs `cluster_mode = "enabled"`, at least one replica and one of the families m6g, m7g, m8g, r6g, r7g, r8g, c7gn or c8gn. It works
  neither with `gd` types nor with `global`. One primary takes up to 100 MB of writes for each second.
- Set `maxmemory-policy = "noeviction"`, or AWS still removes items with a TTL when the memory is full.
- **To change it for a running cache**, use the AWS CLI first, because the provider would make a new, empty cache:
  `aws elasticache modify-replication-group --replication-group-id <name> --durability sync`. Wait until the status is `available`, and check that
  `EffectiveDurability` has the new value. Then set `durability` to the same value: the plan shows no change. Without the command the plan stops and
  prints it.

#### Memcached on nodes

| | |
| --- | --- |
| Users | **None.** Everybody who reaches the port can read, change and delete everything. Name the security groups of the apps, never a wide address range |
| Encryption at rest | **Not possible on nodes.** You must write `encryption = "off"` to show that you know it. A serverless cache encrypts Memcached |
| Encryption in transit | `memcached.tls`, on by default. Turn it off only when your client has no TLS. It cannot be changed later |
| Nodes | `memcached.nodes`. Each node has another part of the items. If one fails, its part is gone, and the others go on |
| Backups | None. The cache starts empty after a new version or another size |
| Client | One with auto discovery finds the nodes through `endpoint`. Others need the list of nodes |

Inputs that do nothing for Memcached are refused: `cluster_mode`, `shards`, `replicas`, `users`, `user_group_id`, `kms_key_arn`, `durability`,
`auto_scaling`, `global`, `logs`, the backup inputs and `restore`.

A serverless cache with Memcached has backups, encryption at rest and always TLS, but no users either.

#### Connect an app

1. The security group of the cache allows the port from the app: 6379, or 11211 for Memcached. **A serverless cache needs both ports:** 6379 and 6380, or
   11211 and 11212. Many clients connect to both, also when they read only from the first.
2. The role of the app gets `connect_policy_json["<label>"]`. It can log in only as this user and only at this cache.
3. The app gets `endpoint`, `port`, `user_names["<label>"]` and `id`. It uses TLS. A serverless cache, and a cluster
   with `cluster_mode`, need a client for clusters. Valkey GLIDE 2.2 or later makes the IAM token itself.
4. Other clients need a token as the password: it is signed for the name of the cache in `id`, and is valid for 15 minutes. AWS cuts the
   connection after 12 hours if the app does not log in again.

Reads at `reader_endpoint` and `reader_port` go to a copy: in the zone of the app for a serverless cache, or to a replica of a cluster. They are faster, but can
be a little old.

#### Users

`users` makes users in ElastiCache and puts them into one group for this cache. The name in AWS is `<name of the cache>-<label>`. Two caches in one Region,
also of different types, cannot have the same name.

| You want | Write |
| --- | --- |
| An app that may do everything | `app = { access_string = "on ~* +@all" }` |
| Only reads, and only keys that start with `orders:` | `reports = { access_string = "on ~orders:* -@all +@read +@connection" }` |
| The same for a serverless cache, or with `cluster_mode` | Add `+cluster\|slots +cluster\|shards`, which the client needs to find the nodes |
| A client without IAM | The same, with `password = { secret_arn = "..." }` |
| The same users for several caches | `user_group_id` of a group that you made, in place of `users` |

- **IAM is the default.** There is no password that somebody can lose. It needs TLS, which is always on.
- **Write `access_string` in this order:** `on`, keys (`~`), channels (`&`), then `-@all` or `+@all`, then single commands. AWS stores the text
  in its own order. If yours differs, every plan shows a change that never ends. The example strings with `cluster` were not tried in AWS.
- **Passwords** come from a secret of yours, never from an input. Store it first, for example with
  [`security/secrets-manager`](../../security/secrets-manager): JSON with the key `password`, or only the password, with 16 to 128
  characters and without `,` `"` `/` `@`. Terraform reads it during the apply and never saves it in the state. Whoever runs Terraform needs
  `secretsmanager:GetSecretValue`, and `kms:Decrypt` for the key of the secret.
- **New password:** store it in the secret, raise `password_version`, apply. Connections stay open. Without a higher `password_version` nothing
  happens. For a short time without errors, give the app a second user, and remove the old one later.
- Change a user from IAM to a password, or back, with a new label. AWS does not say how a change in place behaves.
- **The user `default`** exists in every Redis OSS group, because AWS wants it. The module adds one that is switched off
  (`off ~keys* -@all +get`), so nobody gets in without a name. A Valkey group has no such user, and AWS turns the built-in one off.
- Removing a user cuts its connections.
- **No `auth_token`:** one password for everybody with all rights. AWS says that users replace it, and one cache cannot have both. An old client
  that can send only a password, without a name, does not work with this module.
- **Memcached has no users at all.** Only the network protects it: name the security groups of the apps in the rule of the cache, never an address
  range that others use.

#### Global datastore

Only for `type = "cluster"`.

One call of the module is one cluster in one Region. The first call makes the global datastore, and up to two more calls in other Regions
join it. All of them can be in one run, as in the complete example:

| | First cluster | Second cluster |
| --- | --- | --- |
| Input | `global = { create = true }` | `global = { id = module.<first>.global_id }` and `providers` for the other Region |
| Reads and writes | Both | Only reads, at `endpoint` with `cluster_mode`, else at `reader_endpoint` |
| `engine_version`, `node_type`, `shards`, `parameters`, `restore` | Its own | Refused: they come from the first |
| `engine`, `cluster_mode` | Its own | Must be the same as in the first |
| `replicas` | Its own | Its own number, but 0 only if the first has 0 too |
| `users`, key, network, backups, logs, alarms | Its own | Its own. Users and keys exist only in one Region |

- It needs a size of `large` or more, not `t3` or `t4g`, and works only with IPv4 and in one account.
- A new `node_type`, `engine_version` or number of `shards` in the first call changes all clusters.
- **`parameters` count only at the start.** AWS copies the settings into its own groups with the name `global-datastore-...`. Change these later
  with the AWS CLI: a change in one Region goes to all.
- **If the first Region fails**, AWS does not switch by itself. Make the second one the primary:
  `aws elasticache failover-global-replication-group --global-replication-group-id <global_id> --primary-region <region> --primary-replication-group-id <id>`.
  Then give the other endpoint to the apps. **The next plan does not undo it:** Terraform ignores which cluster is the primary.
- Joining empties a cluster. So a cluster that exists already cannot join: the plan stops. Make a new one.
- To take the second cluster away, remove its call first, and `global.create` after it. Do not take it out of the global datastore by hand: the
  next apply would fail with "already exists".
- **Before you remove anything after a failover, make the first cluster the primary again.** Terraform takes the joined cluster out first, and AWS allows that
  only for a cluster that is not the primary.
- The copy is a little behind. The alarm `global_lag` shows how much.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. Key, secrets, subnets and topics must be in that account |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the ports. Make a role in this account with `connect_policy_json` that the other account may assume. See `partner_role` in the complete example |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `global`, see [Global datastore](#global-datastore). Only for `type = "cluster"`, and not for Memcached. AWS cannot copy a serverless cache |

#### Changes that need a new cache

The provider cannot change these inputs in a running cache. A new cache would be empty, so the module never lets Terraform delete the old one for it:

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name` or `cluster_name`, so that the name of the cache changes | The plan stops |
| `type` | The plan stops |
| `kms_key_arn`, `encryption`, `network_type`, `port` | The plan stops. If the key is made in the same run, the apply stops. The cache keeps its key |
| Serverless: `subnet_ids`, `public_access` | The plan stops |
| `node_type` between types with and without `gd` | The plan stops |
| `durability` | The plan stops and prints the command, see [Durability](#durability) |
| `engine` from or to `memcached`, setting or removing `global.id`, another Region of the provider | The plan stops |
| Memcached: `memcached.tls` | The plan stops |
| Memcached: `node_type` | The plan stops and prints the command that changes the size in place. This empties the cache |
| `engine_version` lower than the version in AWS, for example when somebody takes back an upgrade | **The plan shows `must be replaced`. The apply fails with "already exists", and nothing is deleted.** Set the version of AWS again |
| `engine` from `valkey` back to `redis` | The same |
| A cache that Terraform marked as `tainted`, for example because it took too long to make | The same. If the cache is fine: `terraform untaint 'module.<name>.aws_elasticache_replication_group.this[0]'`, or `aws_elasticache_serverless_cache.this[0]` |
| Everything else | In place |

**Why "already exists":** with `create_before_destroy` Terraform makes the new cache first. It has the same name, so AWS refuses it, and the old one is never
touched. This also protects imported and moved caches, from the first plan on.

**The way without losing data:** add a second call of the module with another `name`, and fill it with `restore` from a backup of the old
cache. Move the apps, then remove the old call. Do not change only `cluster_name`: alarms and logs have the long name, and both calls would use the same ones.

**If you want a new cache with the same name:** delete the old one first, then apply with the new inputs. The cache is gone in between.

- Cluster: `terraform destroy -target='module.<name>.terraform_data.created'`. AWS makes the last backup.
- Serverless: make a backup by hand if you need the data, then
  `terraform destroy -target='module.<name>.aws_elasticache_serverless_cache.this[0]' -target='module.<name>.terraform_data.created'`.

We tested the order in Terraform, but have not run it in AWS. `-replace` does not work, because the name is taken.

These changes of a cluster are in place, but the apps notice them:

| Change | What happens |
| --- | --- |
| `node_type`, `engine_version` | AWS replaces the nodes one after the other. Connections break for a short time. Without a replica the cache is down, and can be empty |
| `users`, `user_group_id` | Users that are no longer in the group lose their connections |
| `security_group_ids`, `parameters` | At once. `activerehashing` and `databases` count only after a restart of the nodes: `aws elasticache reboot-cache-cluster`. For Memcached AWS names more of them |
| From `users` to `user_group_id`, or back | Set `apply_immediately = true`. Else AWS waits for the maintenance window, and Terraform cannot delete the old group |
| `logs` | Needs `apply_immediately = true` |

#### From Redis OSS to Valkey

The data and the endpoint stay. The user group can change only after the cache, so it needs two steps:

1. Serverless: `aws elasticache modify-serverless-cache --serverless-cache-name <name> --engine valkey --major-engine-version 8`.
   Cluster: `aws elasticache modify-replication-group --replication-group-id <name> --engine valkey --engine-version 8.2 --cache-parameter-group-name default.valkey8 --apply-immediately`,
   or `default.valkey8.cluster.on` with `cluster_mode`. Wait until the status is `available`. A Valkey cache may use a user group for Redis OSS.
2. Set `engine = "valkey"` and `engine_version = "8.2"`, or `"8"` for a serverless cache, and apply. Terraform puts back the parameter group of a cluster, changes the user group, and
   removes the locked user `default`.

If you change the inputs first, AWS refuses the change of the user group, and the cache stays as it is. The existing users keep the engine `redis`
in AWS, which works in a Valkey group. With an own `user_group_id` only the first step and the two inputs are needed.

**With `global`** these steps end in a plan that always fails, because the provider allows new settings only together with a new version. So first remove the
calls with `global.id`, then set `global = null` in the first one. Do the two steps, and add both again. The second cluster is made new and gets the
data from the first. A change of `cluster_mode`, or a major version that was raised in the console, needs the same. A major version that you raise in
`engine_version` works without it.

#### Backup and restore

- AWS makes a backup each day and keeps it for `backup_retention_days`, 1 by default. **AWS deletes these backups together with the cache.** AWS says
  so for clusters, and nothing for serverless: count on it.
- **Serverless has no last backup:** the provider cannot ask for one. Before you remove the module, make one by hand:
  `aws elasticache create-serverless-cache-snapshot --serverless-cache-name <name> --serverless-cache-snapshot-name <name>-final`.
- Backups of Memcached exist only for a serverless cache.
- `final_snapshot`, only for a cluster, makes a last backup with the name `<name of the cache>-final-<8 characters>` when the cache is deleted. The 8 characters belong to this
  cache, so the next one with the same name gets another backup. Nobody deletes it for you, and its storage costs money. Whoever runs Terraform also
  needs `elasticache:CreateSnapshot`.
- To change `final_snapshot`, apply it before you delete: Terraform deletes with the last applied value.
- To restore, make a **new** cache with `restore`, then give its endpoint to the apps. A running cache cannot be filled from a backup.
- `restore` counts only once. Terraform ignores later changes, so you can take it out.
- For a file in S3, AWS needs the right to read it: see [the steps](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/backups-seeding-redis.html).

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_elasticache_serverless_cache` | `name` | `application`, `environment`, `name`, or `cluster_name` |
| | `description`, `engine`, `network_type`, `subnet_ids`, `security_group_ids` | Same name |
| | `major_engine_version` | `engine_version` |
| | `connection_type` | `public_access` |
| | `kms_key_id` | `kms_key_arn` |
| | `user_group_id` | `users`, or `user_group_id` |
| | `cache_usage_limits` | `usage_limits` |
| | `snapshot_retention_limit`, `daily_snapshot_time` | `backup_retention_days`, `backup_window` |
| | `snapshot_arns_to_restore` | `restore.snapshot_arns` |
| | `tags` | `tags` plus the governance tags |
| `aws_elasticache_replication_group` | `replication_group_id` | `application`, `environment`, `name`, or `cluster_name` |
| | `description`, `engine`, `engine_version`, `node_type`, `port`, `cluster_mode`, `durability`, `security_group_ids`, `network_type`, `maintenance_window`, `apply_immediately` | Same name |
| | `num_cache_clusters`, `num_node_groups`, `replicas_per_node_group` | `shards`, `replicas` |
| | `automatic_failover_enabled` | On with a replica or with shards |
| | `multi_az_enabled` | On with a replica |
| | `data_tiering_enabled` | On for `gd` types |
| | `at_rest_encryption_enabled`, `kms_key_id` | Always on, `encryption` and `kms_key_arn` |
| | `transit_encryption_enabled`, `transit_encryption_mode` | Always on, always `required` |
| | `user_group_ids` | `users`, or `user_group_id` |
| | `snapshot_retention_limit`, `snapshot_window`, `final_snapshot_identifier` | `backup_retention_days`, `backup_window`, `final_snapshot` |
| | `snapshot_name`, `snapshot_arns` | `restore` |
| | `log_delivery_configuration` | `logs`, always JSON to CloudWatch |
| | `notification_topic_arn` | Same name |
| | `global_replication_group_id` | `global.id` |
| | `subnet_group_name`, `parameter_group_name` | The groups of the module |
| | `ip_discovery` | From `network_type` |
| | `auto_minor_version_upgrade` | Always off, see [Engines and versions](#engines-and-versions) |
| | `auth_token`, `auth_token_wo`, `auth_token_wo_version`, `auth_token_update_strategy` | Not used, see [Users](#users) |
| | `preferred_cache_cluster_azs`, `node_group_configuration`, `security_group_names`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_elasticache_cluster` | `cluster_id`, `engine`, `engine_version`, `node_type`, `port`, `security_group_ids`, `network_type`, `maintenance_window`, `apply_immediately` | As above |
| | `num_cache_nodes`, `transit_encryption_enabled` | `memcached` |
| | `az_mode` | Several zones with more than one node |
| | `ip_discovery`, `notification_topic_arn`, `subnet_group_name`, `parameter_group_name` | As above |
| | `log_delivery_configuration`, `snapshot_*`, `final_snapshot_identifier`, `auto_minor_version_upgrade`, `replication_group_id` | Not used: they are not for Memcached |
| | `availability_zone`, `preferred_availability_zones`, `outpost_mode`, `preferred_outpost_arn`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_elasticache_global_replication_group` | `global_replication_group_id_suffix` | The name of the cache |
| | `engine`, `engine_version`, `cache_node_type`, `num_node_groups`, `automatic_failover_enabled`, `parameter_group_name`, `global_replication_group_description` | The inputs of the first cluster |
| | `primary_replication_group_id` | The first cluster. Later changes are ignored |
| `aws_elasticache_parameter_group` | `name`, `family` | The name of the cache and `engine_version` |
| | `parameter` | `parameters`, and `cluster-enabled` |
| `aws_elasticache_user` | `user_id`, `user_name` | The name of the cache and the label in `users` |
| | `access_string` | `users[*].access_string` |
| | `passwords_wo`, `passwords_wo_version` | `users[*].password` |
| | `authentication_mode` | `iam`, for users without `password` |
| | `no_password_required` | Only for the locked user `default` |
| | `engine`, `tags` | `engine`, `tags` |
| | `passwords`, `authentication_mode.passwords` | Never used: the password would be in the state |
| `aws_elasticache_user_group` | `user_group_id`, `user_ids`, `engine`, `tags` | `users`, `engine`, `tags` |
| `aws_elasticache_subnet_group` | `name`, `subnet_ids` | The name of the cache, and `subnet_ids` |
| `aws_appautoscaling_target`, `aws_appautoscaling_policy` | Target tracking with the metrics of AWS | `auto_scaling` |
| All | `tags`, `region` | `tags` plus the governance tags. The Region is the one of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| The zone of each node (`preferred_cache_cluster_azs`, `node_group_configuration`, `preferred_availability_zones`) | AWS spreads the nodes itself. A later change would make a new cache or does nothing |
| Own slots for each shard | The same. AWS shares the keys evenly |
| `security_group_names` | For networks before VPC, which no longer exist |
| Outposts and Local Zones | Rare, and most features do not work there |
| `cache.i8ge.48xlarge` (cache for language models) | It has other rules for nearly everything: no replicas, no backups, one zone, no change of the size |
| Logs to Data Firehose, or as text | CloudWatch with JSON is enough. `observability/cloudwatch/log-group` can send them on |
| Scaling with own metrics | Add an `aws_appautoscaling_policy` with the output `id` |
| Auto scaling of Memcached | Taking a node away loses its part of the items |
| `aws_elasticache_user_group_association` | The group already lists its users. Both together would work against each other |
| Reserved nodes (`aws_elasticache_reserved_cache_node`) | A purchase, not a setting |
| Manual snapshots | The provider has no resource for them. See [Backup and restore](#backup-and-restore) |
| An existing subnet group or parameter group | Each cache has its own, so a change never touches another cache |
| Reserved capacity of a serverless cache | A purchase, not a setting |
| Logs and own settings of a serverless cache | AWS has none |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Restart of a node | `aws elasticache reboot-cache-cluster` | Only after a change of the few settings that need it |
| When a service update runs | Console, under Service Updates | Apply security updates soon. AWS installs critical ones itself in the maintenance window |
| Turning off the messages to a topic (`NotificationTopicStatus`) for Valkey and Redis OSS | `aws elasticache modify-replication-group --notification-topic-status inactive` | See [Messages of AWS](#messages-of-aws) |
| Final backup of a serverless cache when the cache is deleted (`FinalSnapshotName`) | Make a backup by hand before, see [Backup and restore](#backup-and-restore) | Do it before each removal |
| DynamoDB caching (`Integrations`), Valkey 9 and later | `aws elasticache create-serverless-cache --integrations`, only when the cache is made | For a cache in front of DynamoDB see also `database/dax` |
| Online move from an own Valkey or Redis server | AWS CLI, see [Online migration](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/OnlineMigration.html), or [to serverless](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/migration-to-serverless.html) | |

#### What Terraform does not show

- The numbers of `shards` and `replicas` with auto scaling, and which cluster of a global datastore is the primary. Look in the console.
- A password that somebody changed by hand.
- A topic that AWS switched off.
- The events of the cache: `aws elasticache describe-events`.
- The minor version of a serverless cache. AWS changes it by itself.
- Who is logged in. Use the command `ACL WHOAMI` or `CLIENT LIST`.

#### Move from 3.1.0

This module replaces `database/elasticache/valkey` of release 3.1.0. The running cache can stay, because the main resource has the same address. Terraform
moves it to `[0]` by itself. Do it first with a copy of the cache in a test account.

1. Change the source, and set these inputs so that nothing is replaced:

   | 3.1.0 | Now |
   | --- | --- |
   | A cache on nodes | Set `type = "cluster"` |
   | No `name` | Set any `name`, and `cluster_name` to the present name `<application>-<environment>` |
   | A name of more than 40 characters | Cannot exist: AWS refuses it |
   | `engine_version`, default `9.0` | Set the **present** version of the cache |
   | `node_type`, default `cache.t4g.micro` | Set the present type |
   | `num_cache_clusters` | `replicas` is one less. With 1 set `replicas = 0`. With a replica the nodes now need several zones |
   | `kms_key_id` | `kms_key_arn`, the ARN of the **same** key |
   | `port` | Same name and value |
   | `parameters`, a list | A map: `{ maxmemory-policy = "allkeys-lru" }` |
   | `parameter_group_family` | Gone. It comes from `engine_version` |
   | `vpc_id`, `allowed_cidr_blocks`, `egress_cidr_blocks` | Gone. `security_group_ids` of your own groups |
   | Changes at once | Set `apply_immediately = true` for the same behaviour |

2. **The old module made a security group.** Take it out of the module before the first plan, and pass its ID in `security_group_ids`:
   `terraform state mv 'module.<name>.aws_security_group.this' 'aws_security_group.<name>'`, with a resource of this name in your stack.
3. **3.1.0 had no login. Now every app must log in**, so this is a cut for the apps. Prepare them: name, role and token as in
   [Connect an app](#connect-an-app). Then apply and start the new version of the apps at the same time.
4. Read the plan. The replication group must show `will be updated in-place`. If it shows `must be replaced` or the plan stops, an input is wrong; the module
   deletes nothing. The subnet group keeps its name. The parameter
   group is made new under another name, which is fine.
5. Do this without `auto_scaling` and `global`. Add them in a later apply.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app cannot connect | Timeout | Open the port in both security groups, **both ports** for a serverless cache, and use TLS |
| `WRONGPASS` | Error in the app | The token is older than 15 minutes, the role has not `connect_policy_json`, or the user name is not from `user_names` |
| `NOPERM` | Error in the app, alarms `denied_commands` and `denied_keys` | Add the command or the keys to `access_string` |
| `MOVED`, `CROSSSLOT` or `NOAUTH` | Error in the app | A serverless cache, and `cluster_mode`, need a client for clusters. `NOAUTH`: it sends commands before the login |
| The memory is full | Alarm `memory`, errors with `OOM` | Shorter TTL, `allkeys-lru`, more shards or a larger type |
| A zone of a serverless cache fails | Some errors for a short time | Let the client connect again. The data is in more than one zone |
| The cache is gone | Errors in the app | The app must work without a cache, slower. Fill a new one with `restore` |
| The primary fails | Alert, short errors | With a replica AWS switches by itself. Let the client connect again |
| Too few free addresses in a subnet | The apply or the auto scaling fails | Each node needs one address, and a serverless cache three in each subnet. Use larger subnets |
| The secret has no value yet | The apply fails: secret not found | Store the value first, then apply |
| Every plan shows a change of `access_string` | The plan | Write it as AWS shows it: `aws elasticache describe-users` |
| The first apply failed before the cache existed, and you use `auto_scaling` or `global.create`, or you corrected `type`, `engine`, `global` or the Region | `node_type is required`, an error about replicas, one shard until auto scaling lifts it to `min`, or the plan stops | Run the next apply with `-replace='module.<name>.terraform_data.created'`. **Only while there is no cache:** else it sends the numbers of the start again |
| "Already exists" | The apply fails | A change needs a new cache, see [Changes that need a new cache](#changes-that-need-a-new-cache) |
| The KMS key is disabled or deleted | Alert `snapshot_failed`. Backups fail; the cache cannot recover. With `durability` it stops within 12 hours | Keep the key as long as the cache and its backups |
| A change waits | The plan is empty, but the version is old | It runs in the maintenance window, or use `apply_immediately` |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Serverless caches in a Region | 40 | See Service Quotas in the console |
| Storage of one slot of the keys in a serverless cache | 32 GB. Many keys with the same `{tag}` are in one slot | No. Alert `limit_near` |
| Nodes in a Region | 300 | See Service Quotas in the console |
| Nodes in one cache with `cluster_mode` | 90, for example 45 shards with one replica each | Yes, up to 500 |
| Nodes in one Memcached cluster | 60 | See Service Quotas in the console |
| Replicas of a shard | 5 | No |
| Parameter groups, subnet groups in a Region | 300 each. Each cluster needs one | See Service Quotas in the console |
| Users in a Region, users in a group | 2,000 and 100 | The same |
| User groups in a Region | 200 | The same |

See [quotas](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/quota-limits.html).

### Security & Compliance Guardrails

- **Private by default.** The module opens no port. Only a serverless cache can have a public address, with `public_access` and only for IAM users.
- **Never open without a login:** for Valkey and Redis OSS the plan stops without `users` or `user_group_id`.
- **Encryption is always on**, at rest and in transit, with one exception: Memcached on nodes. It needs `encryption = "off"`, so that the missing encryption is visible in
  your code.
- **No password in the state, a plan or an output.** The module takes only the ARN of a secret.
- **The name of the cache is public.** AWS writes it into a public list of certificates. Never write a customer or a secret in it.
- The scanner `trivy` reports `AWS-0045` and `AWS-0051` (encryption at rest and in transit) for a cluster with `global.id`. The code skips both: the provider refuses the settings
  there, because the cluster takes them from the first one, where both are always on.

#### Encryption

| `encryption` | Result | `kms_key_arn` |
| --- | --- | --- |
| `customer_key` (default) | Your key encrypts the data on disk, the backups and the logs | Required |
| `aws_key` | The key that AWS owns | Must be left out |
| `off` | Only for Memcached with `type = "cluster"`, and the only value for it | Must be left out |

- The key must be symmetric, enabled, and in the account and Region of the cache. The module checks that at plan. An ID is refused, because
  AWS answers with the ARN, and the two would never be equal.
- ElastiCache uses the key through a grant that it makes with the rights of whoever runs Terraform: `kms:CreateGrant` and `kms:DescribeKey` for
  this person or role. A key from `security/kms` allows that through IAM policies.
- If the key policy has a condition with `kms:ViaService`, AWS wants both names: `elasticache.<region>.amazonaws.com` and
  `dax.<region>.amazonaws.com`.
- With `logs` the key policy must also allow `logs.<region>.amazonaws.com` for the log groups
  `/aws/vendedlogs/elasticache/<application>-<environment>-<name>/*`. The complete example shows the statement. It uses the names, not an output, so
  key and cache can be made in one run.

#### Baseline features

| Feature | Serverless | Cluster |
| --- | --- | --- |
| Deletion protection | AWS has none for ElastiCache. No change of an input deletes the cache: the plan stops, or AWS refuses the new one. Removing the module deletes it | The same, but with a last backup |
| Backup and recovery | One backup each day, kept for 1 day. `backup_retention_days`, `restore` | The same, and `final_snapshot` on delete. Memcached has none |
| KMS encryption | Always on, with your key by default, or `aws_key` | The same for Valkey and Redis OSS. Not possible for Memcached |
| Encryption in transit | Always TLS, there is no switch | Always TLS for Valkey and Redis OSS. For Memcached on by default, `memcached.tls` |
| Logs | AWS has none | `logs`, off by default: slow commands and engine messages, 3 days, with the key of the module. Not for Memcached |
| Alarms and alerts | `alarms` and `alerts`, off by default | `alarms` and `notification_topic_arn`, off by default. No `alerts`: AWS sends no events of a cache with nodes to EventBridge |
| IAM | No role. `connect_policy_json` for each user names only this cache and this user | The same |
| Public access | Off. `public_access = true` for Valkey 9, only with IAM users | Never. AWS has no public address for it |
| High availability | Always over the two or three zones of your subnets | Two nodes in two zones by default. `replicas`, and `global` for another Region |
| Secrets | Only the ARN of a secret, read during the apply. Nothing is saved | The same |
| Cost | No limit by default. `usage_limits` sets one. `min` costs money also without traffic | Each node costs money for each hour. `auto_scaling` has a `max`. Logs end after 3 days |

#### Logs

Only for `type = "cluster"`.

| `types` | What it has | Log group |
| --- | --- | --- |
| `slow` | Commands that took longer than the setting `slowlog-log-slower-than`, 10 ms by default. AWS leaves out keys and values | `/aws/vendedlogs/elasticache/<application>-<environment>-<name>/slow` |
| `engine` | Important events, such as failover, replication and backups. No data | `.../engine` |

Whoever runs Terraform needs `logs:CreateLogDelivery`, `logs:GetLogDelivery`, `logs:UpdateLogDelivery`, `logs:DeleteLogDelivery` and `logs:ListLogDeliveries`.

#### Alarms

Off by default. `create = true` turns on every alarm with a default. Each one looks at one minute, and fires when three of the last five are above the
threshold.

**Serverless:**

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `throttled` | `ThrottledCmds` | More requests were slowed down | 0 |
| `storage` | `BytesUsedForCache` | More GB are stored | 75 percent of `usage_limits.storage_gb.max`, else only with a threshold |
| `ecpu` | `ElastiCacheProcessingUnits` | More ECPU for each second | 75 percent of `usage_limits.ecpu_per_second.max`, else only with a threshold |
| `login_failures` | `AuthenticationFailures` | More failed logins | 0 |
| `denied_commands`, `denied_keys` | `CommandAuthorizationFailures`, `KeyAuthorizationFailures` | More refused commands or keys | 0 |
| `iam_throttled` | `IamAuthenticationThrottling` | More IAM logins were slowed down | 0 |
| `evictions` | `Evictions` | More items were pushed out | Only with a threshold |
| `connections` | `CurrConnections` | More clients | Only with a threshold |
| `read_latency`, `write_latency` | `SuccessfulReadRequestLatency`, `SuccessfulWriteRequestLatency` | More microseconds | Only with a threshold |
| `hit_rate` | `CacheHits` and `CacheMisses`, or `GetHits` and `GetMisses` for Memcached | **Less** than this percent of the reads find their key, for 15 minutes | Only with a threshold |

- 75 percent is the advice of AWS. The other defaults are our choice.
- Memcached has no alarms about logins and rights: `login_failures`, `denied_commands`, `iam_throttled` and `denied_keys` are refused.

**Cluster:**

| Key | Metric | For | Fires when | Default |
| --- | --- | --- | --- | --- |
| `engine_cpu` | `EngineCPUUtilization` | The cache | More percent of the engine thread | 90 |
| `memory` | `DatabaseMemoryUsageCountedForEvictPercentage`, with the disk for `gd` types | The cache | More percent of the space | 80 |
| `global_lag` | `GlobalDatastoreReplicationLag` | The cache, only with `global.id` | More seconds behind the first cluster | Only with a threshold |
| `cpu` | `CPUUtilization` | Each node | More percent CPU | 45 for sizes up to `large`, else 90 |
| `traffic` | `TrafficManagementActive` | Each node | AWS slows down the requests | 0 |
| `replica_lag` | `ReplicationLag` | Each node | More seconds behind the primary | 30 |
| `login_failures` | `AuthenticationFailures` | Each node | More failed logins | 0 |
| `durability_lag` | `DurabilityLag` | Each node, only with `async` | More milliseconds of writes are not safe yet | 5000 |
| `denied_commands`, `denied_keys` | `CommandAuthorizationFailures`, `KeyAuthorizationFailures` | Each node | More refused commands or keys | Only with a threshold |
| `evictions` | `Evictions` | Each node | More items were pushed out | Only with a threshold |
| `connections` | `CurrConnections` | Each node | More clients | Only with a threshold |

- `disabled` and `thresholds` take these keys. In `alarm_arns` an alarm for a node has its number too: `cpu_001`, or `cpu_0002-001` for the first node of
  the second shard.
- **Each node has its own alarms, and each alarm costs money.** The default with two nodes is 10 alarms. With 10 shards of two nodes it is 82.
- 90 and 45 percent CPU are the advice of AWS: nodes with 2 vCPUs use one of them for the engine. The other defaults are our choice.
- **With auto scaling, only the nodes of the start have own alarms.** `engine_cpu` and `memory` always cover the whole cache.
- `denied_commands` and `denied_keys` have no default here, unlike for a serverless cache, because each of them is one more alarm for each node.
- The alarms expect the nodes 001, 002 and so on. After you took replicas away and added new ones, or changed `cluster_mode`, AWS may use other numbers. An alarm for
  a node that is gone stays quiet for ever. Look once at the names of the nodes after such a change.
- Memcached has only `cpu`, `evictions` and `connections`, for the whole cluster.
- An encrypted topic must allow `cloudwatch.amazonaws.com`, also in its key policy. The complete example shows it.

#### Alerts of a serverless cache

Messages from EventBridge for things that no metric shows. Each entry makes one rule on the default bus, only for this cache.

| Event | When | In the default |
| --- | --- | --- |
| `failed` | Making or changing the cache did not work | Yes |
| `deleted` | The cache was deleted | Yes |
| `limit_near` | A slot uses most of its 32 GB | Yes |
| `snapshot_failed` | A backup did not work, for example because the key is disabled | Yes |
| `changed` | The cache was made or changed, or a backup is done | No |

- The topic and its key must allow `events.amazonaws.com`. For the key policy only `kms:EncryptionContext:aws:sns:topicArn` works as a condition.
- AWS sends these events as well as it can, but does not promise it.
- When Terraform removes the cache and the rule together, `deleted` may not arrive.
- AWS writes that a new major version also sends an event, but not its name. It is not in the list.

#### Messages of AWS

Only for `type = "cluster"`.

Only API calls reach EventBridge, through CloudTrail, but not a failover or a replaced node. AWS sends those only to one SNS topic: `notification_topic_arn`. It gets
all messages, also about a failed backup, a new service update and every planned change. You cannot choose.

- **The topic must not be encrypted.** AWS says that ElastiCache cannot write to an encrypted topic: at the first message it switches the topic off,
  without a word. `integration/sns` always encrypts, so make this topic by hand. The messages have only names and events, no data.
- The topic must be in the account and Region of the cache, and its policy must allow `sns:Publish` for `elasticache.amazonaws.com` with
  `aws:SourceAccount`. The plan checks the account and Region, but it cannot see the encryption.
- To stop the messages, remove the input. For Valkey and Redis OSS the provider then sends an empty topic, and we did not find what
  AWS does with it. Check with `aws elasticache describe-cache-clusters`, and switch it off with `--notification-topic-status inactive` if needed.
- The alarms do not need this topic, and work with an encrypted one.

#### Sandbox test

Two files in `tests/sandbox`: `integration.tftest.hcl` for serverless and `cluster.tftest.hcl` for clusters. Run one with
`-filter=tests/sandbox/<file>`.

**Serverless:**

- Needs `us-east-1` with the zones `a` and `b`. The caches cost money while the test runs, some minutes each.
- It creates a VPC, a security group and a KMS key, then Valkey, Redis OSS, Memcached and a public cache. It raises Valkey from 8 to 9, sets
  limits, alarms and alerts, and goes back.
- It checks that AWS accepts the users, the locked user, the access strings, the backups of Memcached and the public address. **It does not log
  in**, and it has no user with a password, because the secret needs a value by hand.
- The KMS key is deleted 7 days later. The role `AWSServiceRoleForElastiCache` stays in the account and costs nothing.

**Cluster:**

- Needs `us-east-1` and `eu-west-1`, each with the zones `a` and `b`. It takes more than an hour, because AWS needs many minutes for each change. The nodes
  cost money while the test runs.
- It creates two VPCs, then a small cache that it changes, tries to break with another port, and changes back, one with shards, `durability` and auto scaling, one with Redis OSS, one with
  Memcached, and a global datastore over both Regions.
- It checks that AWS accepts the names, users, parameter groups, logs and policies, and that the changes are in place. **It does not log in**, it has no
  user with a password, no key of yours and no `gd` type.
- The roles `AWSServiceRoleForElastiCache` and `AWSServiceRoleForApplicationAutoScaling_ElastiCacheRG` stay in the account and cost nothing.

#### AWS references

**Serverless:**

- [Deployment options](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/WhatIs.deployment.html), [versions](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/engine-versions.html), [extended support](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/extended-support-versions.html)
- [Subnets and ports](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/getting-started-valkey-vpc.html), [public endpoint](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-public-endpoints-chapter.html), [network type](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-network-type.html), [read replicas](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/ReadReplicas.html)
- [Users and access strings](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Clusters.RBAC.html), [IAM login](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth-iam.html)
- [Encryption at rest](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/at-rest-encryption.html), [in transit](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/in-transit-encryption.html), [limits](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Scaling-serverless.html), [backups](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/backups.html)
- [Metrics and events](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-metrics-events-redis.html), [events in EventBridge](https://docs.aws.amazon.com/eventbridge/latest/ref/events-ref-elasticache.html)

**Cluster:**

- [Engines compared](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/SelectEngine.html), [versions](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/engine-versions.html), [extended support](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/extended-support-versions.html), [node types](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/CacheNodes.SupportedTypes.html), [service updates](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Self-Service-Updates.html)
- [Users and access strings](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Clusters.RBAC.html), [IAM login](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth-iam.html), [AUTH](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth.html)
- [Encryption at rest](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/at-rest-encryption.html), [in transit](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/in-transit-encryption.html)
- [Multi-AZ](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/AutoFailover.html), [cluster mode](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/modify-cluster-mode.html), [auto scaling](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/AutoScaling.html), [global datastore](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Redis-Global-Datastores-Getting-Started.html)
- [Data tiering](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/data-tiering.html), [durability](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/durability.html), [backups](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/backups.html), [settings](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/ParameterGroups.Engine.html)
- [Logs](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Log_Delivery.html), [metrics](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/CacheMetrics.WhichShouldIMonitor.html), [dimensions](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/CloudWatchMetrics.Dimensions.html), [messages to SNS](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/ECEvents.SNS.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 ElastiCache was in none of the AWS
lists of retired services, and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine_version     = "9"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  users = {
    app = { access_string = "on ~* +@all" }
  }
}
```

A minimal cluster is in [Serverless or cluster](#serverless-or-cluster).

### Complete Production Example

1. `orders_cache` is a cluster with every input that fits a single primary: two replicas, backups, logs, alarms, settings, and a global datastore.
   `orders_cache_ireland` is its copy in another Region. `app` and `partner` log in with IAM, and `old-reports` with a password, because its client
   has no IAM.
2. `search_cache` is a serverless cache with every input except `user_group_id` and `public_access`: limits, backups, alarms and alerts.
3. `orders_app_role` is the app. `partner_role` lets a role of another account read. The networks must be connected for that, which is not part
   of the example.
4. `sessions_cache` (cluster) has Redis OSS with shards and auto scaling, and `tokens_cache` (serverless) the same engine. Both use a user group that you made
   yourself.
5. `carts_cache` keeps every confirmed write with `durability`.
6. `pages_cache` (cluster) and `snippets_cache` (serverless) have Memcached, without users. Only the security group protects them.
7. `demo_cache` is on the internet, with small limits, and only for an IAM user.

The snapshots, the secrets with their values, the topic `cache-messages`, which must not be encrypted, and the group `company-redis-users` must exist before. All IDs are placeholders.

These cannot be combined: inputs of one type with the other type; `users` with `user_group_id`; both of them with Memcached; `public_access` with
`subnet_ids`, `security_group_ids`, passwords, or another engine than Valkey 9; `global` or `gd` types with `durability`; `global` with
`auto_scaling`; `restore.s3_arns` with `cluster_mode`.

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
  alias  = "ireland"
  region = "eu-west-1"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-cache-alerts"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app   = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    cache = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
  }
}

module "vpc_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app   = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.16.0/20", eu-west-1b = "10.30.32.0/20", eu-west-1c = "10.30.48.0/20" } }
    cache = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.64.0/24", eu-west-1b = "10.30.65.0/24", eu-west-1c = "10.30.66.0/24" } }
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
    valkey     = { security_group_id = module.cache_security_group.id, from_port = 6379 }
    reads      = { security_group_id = module.cache_security_group.id, from_port = 6380 }
    memcached  = { security_group_id = module.cache_security_group.id, from_port = 11211 }
    more-reads = { security_group_id = module.cache_security_group.id, from_port = 11212 }
  }
}

module "cache_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "caches"
  description = "Caches of the shop"
  vpc_id      = module.vpc.id

  ingress = {
    valkey     = { security_group_id = module.app_security_group.id, from_port = 6379 }
    reads      = { security_group_id = module.app_security_group.id, from_port = 6380 }
    memcached  = { security_group_id = module.app_security_group.id, from_port = 11211 }
    more-reads = { security_group_id = module.app_security_group.id, from_port = 11212 }
  }
}

module "cache_security_group_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "caches"
  description = "Caches of the shop"
  vpc_id      = module.vpc_ireland.id

  ingress = {
    apps = { cidr_ipv4 = "10.30.0.0/18", from_port = 6379 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "caches"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/elasticache/shop-prod-orders/*"] },
      ]
    }
  }

  service_principals = {
    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "caches"
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cache-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type                   = "cluster"
  application            = "shop"
  environment            = "prod"
  name                   = "orders"
  cluster_name           = "shop-prod-orders"
  description            = "Cache of the orders app"
  tags                   = { Team = "orders" }
  engine                 = "valkey"
  engine_version         = "9.1"
  node_type              = "cache.r7g.large"
  cluster_mode           = "disabled"
  replicas               = 2
  subnet_ids             = module.vpc.subnet_ids["cache"]
  security_group_ids     = [module.cache_security_group.id]
  network_type           = "ipv4"
  port                   = 6379
  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  parameters             = { maxmemory-policy = "allkeys-lru" }
  global                 = { create = true }
  backup_retention_days  = 7
  backup_window          = "02:00-03:00"
  final_snapshot         = true
  restore                = { snapshot_name = "shop-prod-orders-before-move" }
  maintenance_window     = "sun:03:00-sun:04:00"
  apply_immediately      = false
  notification_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:cache-messages"

  users = {
    app     = { access_string = "on ~* +@all" }
    partner = { access_string = "on ~orders:* -@all +@read +@connection +cluster|slots +cluster|shards" }

    old-reports = {
      access_string = "on ~reports:* -@all +@read +@write +@connection"

      password = {
        secret_arn        = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-old-reports-AbCdEf"
        secret_version_id = "11111111-1111-4111-8111-111111111111"
        password_version  = 1
      }
    }
  }

  logs = {
    create         = true
    types          = ["engine", "slow"]
    retention_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["traffic"]
    thresholds    = { connections = 5000, evictions = 0, memory = 75 }
  }
}

module "orders_cache_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"
  providers = { aws = aws.ireland }

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  global             = { id = module.orders_cache.global_id }
  replicas           = 1
  subnet_ids         = module.vpc_ireland.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group_ireland.id]
  kms_key_arn        = module.kms_ireland.arn

  users = {
    app = { access_string = "on ~* +@all" }
  }

  alarms = {
    create     = true
    thresholds = { global_lag = 5 }
  }
}

module "search_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type                  = "serverless"
  application           = "shop"
  environment           = "prod"
  name                  = "search"
  cluster_name          = "shop-prod-search"
  description           = "Cache of the search"
  tags                  = { Team = "search" }
  engine                = "valkey"
  engine_version        = "9"
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  network_type          = "ipv4"
  subnet_ids            = module.vpc.subnet_ids["cache"]
  security_group_ids    = [module.cache_security_group.id]
  backup_retention_days = 7
  backup_window         = "03:00"
  restore               = { snapshot_arns = ["arn:aws:elasticache:${local.region}:${local.account_id}:serverlesscachesnapshot:shop-prod-search-before-move"] }

  users = {
    app     = { access_string = "on ~* +@all" }
    partner = { access_string = "on ~search:* -@all +@read +@connection +cluster|slots +cluster|shards" }

    old-reports = {
      access_string = "on ~reports:* -@all +@read +@write +@connection"

      password = {
        secret_arn        = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-old-reports-AbCdEf"
        secret_version_id = "11111111-1111-4111-8111-111111111111"
        password_version  = 1
      }
    }
  }

  usage_limits = {
    storage_gb      = { min = 1, max = 100 }
    ecpu_per_second = { min = 1000, max = 50000 }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["iam_throttled"]
    thresholds    = { connections = 5000, evictions = 0, hit_rate = 60 }
  }

  alerts = {
    problems = { sns_topic_arn = module.alerts.arn }
    changes  = { sns_topic_arn = module.alerts.arn, events = ["changed"], enabled = false }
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
    connect-to-cache  = { json = module.orders_cache.connect_policy_json["app"] }
    connect-to-search = { json = module.search_cache.connect_policy_json["app"] }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-cache"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    connect-to-cache  = { json = module.orders_cache.connect_policy_json["partner"] }
    connect-to-search = { json = module.search_cache.connect_policy_json["partner"] }
  }
}

module "sessions_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine             = "redis"
  engine_version     = "7.1"
  node_type          = "cache.r7g.large"
  cluster_mode       = "enabled"
  shards             = 2
  replicas           = 1
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  kms_key_arn        = module.kms.arn
  user_group_id      = "company-redis-users"

  auto_scaling = {
    shards = { min = 2, max = 6, metric = "memory", target_percent = 60, scale_in = false }

    replicas = {
      min            = 1
      max            = 3
      target_percent = 60

      schedules = {
        morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 2, max = 3 }
        evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 1, max = 2 }
      }
    }
  }
}

module "carts_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "carts"
  engine_version     = "9.1"
  node_type          = "cache.m7g.large"
  cluster_mode       = "enabled"
  durability         = "sync"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  encryption         = "aws_key"
  parameters         = { maxmemory-policy = "noeviction" }

  users = {
    app = { access_string = "on ~* +@all" }
  }
}

module "pages_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "pages"
  engine             = "memcached"
  engine_version     = "1.6.22"
  node_type          = "cache.t4g.medium"
  memcached          = { nodes = 3, tls = true }
  encryption         = "off"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
}

module "tokens_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "tokens"
  engine             = "redis"
  engine_version     = "7"
  encryption         = "aws_key"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  user_group_id      = "company-redis-users"
}

module "snippets_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "snippets"
  engine             = "memcached"
  engine_version     = "1.6"
  kms_key_arn        = module.kms.arn
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
}

module "demo_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application    = "shop"
  environment    = "dev"
  name           = "demo"
  engine_version = "9"
  kms_key_arn    = module.kms.arn
  public_access  = true

  users = {
    laptop = { access_string = "on ~* +@all" }
  }

  usage_limits = {
    storage_gb      = { max = 1 }
    ecpu_per_second = { max = 1000 }
  }
}

output "orders_cache" {
  description = "What the orders app needs to connect."
  value = {
    name            = module.orders_cache.id
    endpoint        = module.orders_cache.endpoint
    reader_endpoint = module.orders_cache.reader_endpoint
    port            = module.orders_cache.port
    user_name       = module.orders_cache.user_names["app"]
  }
}

output "search_cache" {
  description = "What the search needs to connect."
  value = {
    name        = module.search_cache.id
    endpoint    = module.search_cache.endpoint
    port        = module.search_cache.port
    reader_port = module.search_cache.reader_port
    user_name   = module.search_cache.user_names["app"]
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change stops the plan: it needs a new cache. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change stops the plan: it needs a new cache. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change stops the plan: it needs a new cache. | `string` | **Required** | Yes |
| `type` | serverless (default) grows and shrinks by itself and is paid by use, without nodes to choose. cluster has nodes of a size that you choose in node_type, paid by the hour. An input that does not fit the type stops the plan. A change of type stops the plan: it needs a new cache. | `string` | `"serverless"` | No |
| `cluster_name` | Own name of the cache, for when `<application>-<environment>-<name>` is longer than the 40 characters that AWS allows. It is part of the endpoint, of the user names and of public certificate logs, so never write a secret or customer name in it. A change stops the plan: it needs a new cache. | `string` | `null` | No |
| `tags` | Additional tags of the cache, the users, the alarms and everything else with tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `description` | Text about the cache, at most 255 characters. The default is "Cache `<name of the cache>`". | `string` | `null` | No |
| `engine` | valkey (default, cheaper and the choice of AWS), redis (Redis OSS) or memcached. From redis to valkey the data stays, but in two steps: see the README. A change from or to memcached stops the plan: it needs a new cache. | `string` | `"valkey"` | No |
| `engine_version` | serverless: only the major version, 7, 8 or 9 for Valkey, 7 for Redis OSS, 1.6 for Memcached; AWS keeps the minor version new by itself. cluster: 7.2, 8.0 or later for Valkey, such as 9.1; 7.0 or 7.1 for Redis OSS; 1.6.6 or later for Memcached, such as 1.6.22. A higher version is in place and cannot be undone, but empties Memcached on nodes. For a lower one the apply fails, and the cache stays. Required, except with global.id. | `string` | `null` | No |
| `encryption` | Encryption at rest: customer_key (default) uses kms_key_arn, aws_key uses the key that AWS owns. off is only for Memcached with type cluster, which takes only off: AWS cannot encrypt it on nodes. A change stops the plan: it needs a new cache. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key in this account and Region, for the cache, its backups and its logs. Required while encryption is customer_key. Create it with security/kms. A change stops the plan: it needs a new cache. | `string` | `null` | No |
| `subnet_ids` | Private subnets of one VPC. serverless: two or three, each in another zone and with at least three free addresses, and a change stops the plan. cluster: at least two in different zones, except for a single node; AWS spreads the nodes over their zones, and a subnet with a node cannot be taken away. Required, except with public_access. | `list(string)` | `[]` | No |
| `security_group_ids` | Your security groups for the cache. They must allow the ports from the apps. serverless: 6379 and 6380, or 11211 and 11212 for Memcached. cluster: 6379, or 11211 for Memcached, or your port. The module opens nothing itself. Required, except with public_access. | `list(string)` | `[]` | No |
| `network_type` | ipv4 (default), ipv6 or dual_stack. The subnets must fit: ipv6 needs subnets with only IPv6, dual_stack needs both. Clients find the nodes of a cluster over IPv6 only with ipv6. A change stops the plan: it needs a new cache. | `string` | `"ipv4"` | No |
| `users` | Users for Valkey and Redis OSS, by a label of yours. AWS gets the name `<name of the cache>-<label>`. access_string says what the user may do, such as "on ~* +@all" for everything; write it in the order on, keys, channels, -@all or +@all, commands. Without password the user logs in with IAM: give the role of the app connect_policy_json[`<label>`]. password = { secret_arn, secret_version_id, password_version } reads the password from your secret: JSON with the key password, or only the password. Raise password_version to send the new value. At least one user, or user_group_id. | `map(object({...}))` | `{}` | No |
| `user_group_id` | ID of a user group that you made, in place of users, for example to use the same users for several caches. Its engine must fit: a Redis OSS cache needs a REDIS group. The module does not check who is in it. | `string` | `null` | No |
| `backup_retention_days` | Days that the daily backup is kept, 0 to 35. The default is 1. 0 turns the backups off. AWS deletes these backups together with the cache; the final_snapshot of a cluster stays. Not for Memcached with type cluster, which has no backups. | `number` | `null` | No |
| `backup_window` | Daily time for the backup in UTC. serverless: the start, such as 03:00. cluster: at least 60 minutes, such as 03:00-04:00. By default AWS picks it. Removing it later keeps the last one. | `string` | `null` | No |
| `restore` | Fills a new cache from backups. serverless: snapshot_arns are ARNs of ElastiCache snapshots of this account and Region, or of RDB files in S3. cluster: snapshot_name is the name of an ElastiCache snapshot of this account and Region, or s3_arns are RDB files in S3, only with cluster_mode disabled. It counts only when the cache is made; later changes are ignored. | `object({...})` | `null` | No |
| `public_access` | Only for type serverless. false (default): the cache has only private addresses in your VPC. true: it has an address on the internet, without subnets and security groups, so only the IAM login protects it. Needs Valkey 9 and only IAM users. A change stops the plan: it needs a new cache. | `bool` | `false` | No |
| `usage_limits` | Only for type serverless. Limits for the size and the traffic. By default there are none, and the cache grows with the use and the bill. storage_gb: 1 to 5000. ecpu_per_second: 1000 to 15000000. max is the most you pay for: above it AWS removes items or slows down requests. min is always ready, and you pay for it also without traffic. To take away one number, see the README. | `object({...})` | `null` | No |
| `node_type` | Only for type cluster. Size of every node, such as cache.t4g.small for tests and cache.r7g.large for steady traffic. A type with gd, such as cache.r7gd.xlarge, also keeps data on a disk (data tiering). Another size is in place for Valkey and Redis OSS; for Memcached, and between types with and without gd, the plan stops. Required, except with global.id. | `string` | `null` | No |
| `cluster_mode` | Only for type cluster. Valkey and Redis OSS: disabled (default) keeps all data on one primary. enabled spreads it over shards, and the app needs a client for clusters. compatible is only the step between them for a running cache. There is no way back from enabled. | `string` | `"disabled"` | No |
| `shards` | Only for type cluster. Number of shards with cluster_mode enabled, 1 to 500. The default is 1. More than 90 nodes in all need a higher quota. Can change at any time. With auto_scaling.shards it is only the number at the start. | `number` | `null` | No |
| `replicas` | Only for type cluster. Copies of the primary, for each shard, 0 to 5, for reads and for a failure. The default is 1. With a replica the nodes are in several zones, and a replica takes over when the primary fails. 0 is for tests: a failure of the node empties the cache. With auto_scaling.replicas it is only the number at the start. | `number` | `null` | No |
| `memcached` | Only for type cluster with Memcached. nodes: 1 to 60, over several zones; each one has another part of the items, so a lost node loses its part. tls: true (default) encrypts the connection; false when your client has no TLS, then everybody on the network path can read the items. A change of tls stops the plan. | `object({...})` | `null` | No |
| `port` | Only for type cluster. Port of every node. The default is 6379, or 11211 for Memcached. A change stops the plan: it needs a new cache. | `number` | `null` | No |
| `parameters` | Only for type cluster. Settings of the engine, by name, such as { maxmemory-policy = "allkeys-lru" }. Most count at once, some only after a restart of the nodes: see the README. cluster-enabled is set by cluster_mode. | `map(string)` | `{}` | No |
| `durability` | Only for type cluster. Valkey 9 keeps writes also in a log over several zones. sync: no confirmed write is lost, but writes are slower. async: up to 10 seconds can be lost. disabled: off. By default the module sends nothing, and AWS keeps it off. Needs cluster_mode enabled, a replica, and the families m6g, m7g, m8g, r6g, r7g, r8g, c7gn or c8gn. A change stops the plan: see the README. | `string` | `null` | No |
| `auto_scaling` | Only for type cluster. Changes the number of shards or replicas by itself, off by default. min and max: the limits. target_percent: the use that AWS aims at. shards.metric: cpu (default) or memory. scale_in = false never takes nodes away. Needs cluster_mode enabled, a size of large, xlarge or 2xlarge, and no global datastore. Then shards and replicas are only the numbers at the start. schedules: another min and max at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours. | `object({...})` | `{}` | No |
| `global` | Only for type cluster. Global datastore, off by default: a second cluster in another Region gets a copy of all writes. First call: create = true. Second call, with the provider of the other Region: id, the output global_id of the first call; this cluster can only be read. Needs a node_type of the size large or more, not t3 or t4g, and the same cluster_mode in both calls, both with replicas or both without. Setting or removing id later stops the plan. | `object({...})` | `null` | No |
| `final_snapshot` | Only for type cluster. true (default): AWS makes a last backup with the name `<name of the cache>`-final-`<8 characters>` when the cache is deleted. It costs money until you delete it. Apply a change of this input before you delete the cache. Not for Memcached. | `bool` | `null` | No |
| `maintenance_window` | Only for type cluster. Weekly time for updates in UTC, 1 to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks an hour. Removing it later keeps the last window. | `string` | `null` | No |
| `apply_immediately` | Only for type cluster. false (default): a new node_type or engine_version waits for the maintenance window. true: it starts at once. Set it to true also when you change logs or cluster_mode, go from or to replicas = 0, or change between users and user_group_id. | `bool` | `false` | No |
| `logs` | Only for type cluster. Logs of Valkey and Redis OSS in CloudWatch, off by default. types: slow (slow commands, without keys and values) and engine (such as failover and backups). retention_days: 3 by default, 0 never ends. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them; some exist only with an entry in thresholds. The keys differ by type, and most alarms of a cluster are for each node: the README lists all keys. | `object({...})` | `{}` | No |
| `alerts` | Only for type serverless. Messages about this cache to an SNS topic, by your own label, off by default. events: failed (a change did not work), deleted, limit_near, snapshot_failed and changed (made, changed, backup done); default all but changed. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |
| `notification_topic_arn` | Only for type cluster. SNS topic for messages of ElastiCache itself, such as a failover, a node that is replaced or a backup that failed. All messages, without a filter. It must be a standard topic of this account and Region WITHOUT encryption: with an encrypted one AWS stops without a word. Off by default. | `string` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the cache, which is its ID in AWS. IAM users sign their token with it. | No |
| `arn` | ARN of the cache: a serverless cache, a replication group, or a cluster for Memcached on nodes. | No |
| `endpoint` | Address of the cache. For a cluster it is the primary, the configuration endpoint with cluster_mode, or the discovery endpoint for Memcached. Pass it with port to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `reader_endpoint` | Address for reads, which may be a little old. serverless: use it with reader_port; null when AWS gives none. cluster: it spreads reads over the replicas; null with cluster_mode, where the client finds the replicas itself, and for Memcached. | No |
| `port` | Port of the cache. Pass it to the rule of the cache in network/security-group. | No |
| `reader_port` | Port for reads: 6380, or 11212 for Memcached, with type serverless. Open it too in network/security-group: many clients connect to both ports. For a cluster it is the same as port. | No |
| `user_names` | Label of users to the name that the app uses for the login, for its environment variables. Empty without users. | No |
| `connect_policy_json` | Label of each IAM user to the IAM policy that logs in as this user, at this cache only. For inline_policies of security/iam/role. Users with a password are not in it. | No |
| `global_id` | ID of the global datastore, for global.id of a second call in another Region. Null without global.create. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. The key is `<alarm>_<number of the node>` for alarms of one node of a cluster. Empty when alarms are off. | No |
