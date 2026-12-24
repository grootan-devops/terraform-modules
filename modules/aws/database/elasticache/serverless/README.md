# AWS ElastiCache Serverless Module

Creates one ElastiCache Serverless cache: a cache in memory that grows and shrinks by itself, with Valkey, Redis OSS or Memcached. There are
no nodes to choose. For a cache with nodes of a fixed size, use [`database/elasticache/cluster`](../cluster).

With only the required inputs you get a private Valkey cache over the zones of your subnets, encrypted with your key and only with TLS. Your
apps log in as the users you name, with IAM. AWS makes a backup each day and keeps it for one day. There is no limit, and alarms are off.

> **Without `usage_limits` the size and the bill have no upper end.** You pay for the stored data and for the requests, and also for an
> empty cache: at least for 100 MB with Valkey, and for 1 GB with the others. See [prices](https://aws.amazon.com/elasticache/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app["App with a client for clusters"] -->|"endpoint, TLS, ports 6379 and 6380"| cache[aws_elasticache_serverless_cache.this]
  role[security/iam/role of the app] -->|connect_policy_json| cache
  subnets["network/vpc"] -->|subnet_ids| cache
  sg["network/security-group"] -->|security_group_ids| cache
  key["security/kms"] -->|kms_key_arn| cache
  users["users"] --> user[aws_elasticache_user.this] --> group["aws_elasticache_user_group.this[0]"] -->|user_group_id| cache
  secret["security/secrets-manager"] -->|"users[*].password.secret_arn, read during the apply"| user
  cache --> alarms[observability/cloudwatch/alarm]
  cache -->|events| rule[aws_cloudwatch_event_rule.alert] --> topic["integration/sns"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_elasticache_serverless_cache.this` | Always | `engine`, `engine_version`, `cluster_name`, `usage_limits`, network, key and backup inputs |
| `aws_elasticache_user.this[<label>]` | For each entry | `users` |
| `aws_elasticache_user.default[0]` | Redis OSS with `users` | A user `default` that is off, see [Users](#users) |
| `aws_elasticache_user_group.this[0]` | With `users` | `users` |
| `terraform_data.created` | Always | Nothing in AWS. It stops a change of the Region, and from or to Memcached |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | For each entry | `alerts` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

#### Serverless or nodes

| | This module | [`database/elasticache/cluster`](../cluster) |
| --- | --- | --- |
| Size | Grows by itself | You choose nodes, shards and replicas |
| You pay for | Data and requests | Every node and hour, also without traffic |
| Fits | Traffic that changes or that nobody knows yet | Steady, high traffic |
| The app needs a client for clusters | Yes, for Valkey and Redis OSS | Only with `cluster_mode` |
| Logs, own settings of the engine, copy in another Region, lasting writes | No | Yes |
| Encryption of Memcached at rest | Yes | No |
| Address on the internet | Possible | No |

#### Engines and versions

| `engine` | `engine_version` | Users | Remarks |
| --- | --- | --- | --- |
| `valkey` | `9`, `8`, `7` | IAM or password | **Take this one.** The open successor of Redis OSS, with the same commands and a lower price |
| `redis` | `7` (AWS runs 7.1) | IAM or password | For apps that really need it. AWS offers no newer one |
| `memcached` | `1.6` | **None** | Simple keys and values. Everybody who reaches the port can read and write everything |

- You choose only the major version. AWS installs minor versions and patches by itself, without an interruption.
- A higher major version of Valkey is in place and keeps the data. **There is no way back.**
- None of these versions is in extended support. That is paid support for old versions: Redis OSS 4 and 5 are in it since February 2026,
  and 6 goes there in February 2027. ElastiCache Serverless has none of them.

#### Connect an app

1. The security group of the cache allows **both** ports from the app: 6379 and 6380, or 11211 and 11212 for Memcached. Many clients connect
   to both, also when they read only from the first.
2. The role of the app gets `connect_policy_json["<label>"]`. It can log in only as this user and only at this cache.
3. The app gets `endpoint`, `port`, `user_names["<label>"]` and `id`. It uses TLS and a client for clusters, such as Valkey GLIDE 2.2 or
   later, which makes the IAM token itself.
4. Other clients need a token as the password: it is signed for the name of the cache in `id`, and is valid for 15 minutes. AWS cuts the
   connection after 12 hours if the app does not log in again.

Reads at `reader_port` go to a copy in the zone of the app. They are faster, but can be some milliseconds old.

#### Users

`users` makes users in ElastiCache and puts them into one group for this cache. The name in AWS is `<name of the cache>-<label>`, and the module
`database/elasticache/cluster` uses the same form.

| You want | Write |
| --- | --- |
| An app that may do everything | `app = { access_string = "on ~* +@all" }` |
| Only reads, and only keys that start with `orders:` | `reports = { access_string = "on ~orders:* -@all +@read +@connection +cluster\|slots +cluster\|shards" }` |
| A client without IAM | The same, with `password = { secret_arn = "..." }` |
| The same users for several caches | `user_group_id` of a group that you made, in place of `users` |

- **IAM is the default.** There is no password that somebody can lose. It needs TLS, which is always on.
- **Write `access_string` in this order:** `on`, keys (`~`), channels (`&`), then `-@all` or `+@all`, then single commands. AWS stores the text
  in its own order. If yours differs, every plan shows a change that never ends.
- `~orders:*` is a pattern for keys. A client for clusters also needs the commands that show the cluster, as in the second row. The two example
  strings with `cluster` were not tried in AWS.
- **Passwords** come from a secret of yours, never from an input. Store it first, for example with
  [`security/secrets-manager`](../../../security/secrets-manager): JSON with the key `password`, or only the password, with 16 to 128
  characters and without `,` `"` `/` `@`. Terraform reads it during the apply and never saves it in the state. Whoever runs Terraform needs
  `secretsmanager:GetSecretValue`, and `kms:Decrypt` for the key of the secret.
- **New password:** store it in the secret, raise `password_version`, apply. Connections stay open. Without a higher `password_version` nothing
  happens. For a short time without errors, give the app a second user, and remove the old one later.
- Change a user from IAM to a password, or back, with a new label. AWS does not say how a change in place behaves.
- **The user `default`** exists in every Redis OSS group, because AWS wants it. The module adds one that is switched off
  (`off ~keys* -@all +get`), so nobody gets in without a name. A Valkey group has no such user, and AWS turns the built-in one off.
- Removing a user cuts its connections.

**Memcached has no users at all.** Only the network protects it: name the security groups of the apps in the rule of the cache, never an address
range that others use.

#### Public access

`public_access = true` gives the cache an address on the internet, without a VPC. It is off by default. AWS offers it only for Valkey 9 and
later.

- Then only the login protects the data. Every user must log in with IAM, and the plan refuses passwords. For an own `user_group_id` you must
  check that yourself.
- The client needs TLS 1.3, and the network of the client must allow outgoing port 6379.
- It cannot be changed later, in both directions.
- For normal apps take the private cache. The public one is for tests from a laptop, or for apps outside AWS.

#### Limits

| Input | At `max` | `min` |
| --- | --- | --- |
| `usage_limits.storage_gb` | AWS removes items that have a TTL. If there are none, writes fail | Is always ready, and paid also when it is empty |
| `usage_limits.ecpu_per_second` | AWS slows down requests | The same. Set it an hour before a known peak, because AWS needs up to 60 minutes |

An ECPU is the unit for work: about 1 KB that is read or written. For the numbers of your app look at the metric
`ElastiCacheProcessingUnits`.

**To take a single number away**, remove the whole `usage_limits`, apply, and set the rest again. AWS keeps a limit that is only left out next to
others. Removing the whole input removes all limits.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. Key, secrets, subnets and topics must be in that account |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the two ports. Make a role in this account with `connect_policy_json` that the other account may assume. See `partner_role` in the complete example |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS for serverless caches. `database/elasticache/cluster` has a global datastore |

#### Changes that need a new cache

AWS cannot change these inputs. A new cache would be empty, and the provider cannot ask for a last backup. So the module never lets Terraform delete the old
one for it:

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name` or `cluster_name`, so that the name of the cache changes | The plan stops |
| `kms_key_arn`, `encryption` | The plan stops. If the key is made in the same run, the apply stops. The cache keeps its key |
| `subnet_ids`, `network_type`, `public_access` | The plan stops |
| `engine` from or to `memcached`, another Region of the provider | The plan stops |
| `engine_version` to a lower number, for example when somebody takes back an upgrade | **The plan shows `must be replaced`. The apply fails with "already exists", and nothing is deleted.** Set the version of AWS again |
| A cache that Terraform marked as `tainted`, for example because it took too long to make | The same. If the cache is fine: `terraform untaint 'module.<name>.aws_elasticache_serverless_cache.this'` |
| Everything else | In place |

**Why "already exists":** with `create_before_destroy` Terraform makes the new cache first. It has the same name, so AWS refuses it, and the old one is never
touched. This also protects imported caches, from the first plan on.

**The way without losing data:** add a second call of the module with another `name`. Fill it with `restore` from a manual backup of the
old cache, move the apps, then remove the old call. Do not change only `cluster_name`: alarms and rules have the long name, and both calls would use the same ones.

**If you want a new cache with the same name:** make a backup by hand if you need the data, then delete the old cache with
`terraform destroy -target='module.<name>.aws_elasticache_serverless_cache.this'`, and apply with the new inputs. For a change from or to Memcached, or of the Region,
add `-target='module.<name>.terraform_data.created'`. The cache is gone in between. We tested the order in Terraform, but have not run it in AWS. `-replace` does not work,
because the name is taken.

#### From Redis OSS to Valkey

The data and the endpoint stay. The user group can change only after the cache, so it needs two steps:

1. `aws elasticache modify-serverless-cache --serverless-cache-name <name> --engine valkey --major-engine-version 8`. Wait until the status is
   `available`. A Valkey cache may use a group for Redis OSS.
2. Set `engine = "valkey"` and `engine_version = "8"`, and apply. Terraform changes the group and removes the locked user `default`.

If you change the inputs first, AWS refuses the change of the group, and the cache stays as it is. The existing users keep the engine
`redis` in AWS, which works in a Valkey group. With an own `user_group_id` only the first step and the two inputs are needed.

#### Backup and restore

- AWS makes a backup each day and keeps it for `backup_retention_days`, 1 by default. This works for all three engines, also for Memcached.
- **Count on it that AWS deletes these backups together with the cache.** AWS says so for caches with nodes, and nothing for serverless.
  Before you remove the module, make one by hand:
  `aws elasticache create-serverless-cache-snapshot --serverless-cache-name <name> --serverless-cache-snapshot-name <name>-final`.
- To restore, make a **new** cache with `restore`, then give its endpoint to the apps. A running cache cannot be filled from a backup.
- `restore` counts only once. Terraform ignores later changes, so you can take it out.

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
| `aws_elasticache_user` | `user_id`, `user_name` | The name of the cache and the label in `users` |
| | `access_string` | `users[*].access_string` |
| | `passwords_wo`, `passwords_wo_version` | `users[*].password` |
| | `authentication_mode` | `iam`, for users without `password` |
| | `no_password_required` | Only for the locked user `default` |
| | `engine`, `tags` | `engine`, `tags` |
| | `passwords`, `authentication_mode.passwords` | Never used: the password would be in the state |
| `aws_elasticache_user_group` | `user_group_id`, `user_ids`, `engine`, `tags` | `users`, `engine`, `tags` |
| All | `region`, `timeouts` | Not inputs: the Region of the provider and its default times |

#### Not covered

| Left out | Reason |
| --- | --- |
| Manual snapshots | The provider has no resource for them. See [Backup and restore](#backup-and-restore) |
| `aws_elasticache_user_group_association` | The group already lists its users. Both together would work against each other |
| Reserved capacity | A purchase, not a setting |
| Logs | AWS has none for serverless caches |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Final backup when the cache is deleted (`FinalSnapshotName`) | Make a backup by hand before, see [Backup and restore](#backup-and-restore) | Do it before each removal |
| DynamoDB caching (`Integrations`), Valkey 9 and later | `aws elasticache create-serverless-cache --integrations`, only when the cache is made | For a cache in front of DynamoDB see also `database/dax` |
| Online move from an own Valkey or Redis server | AWS CLI, see [Online migration](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/migration-to-serverless.html) | |

#### What Terraform does not show

- The minor version. AWS changes it by itself. The console shows it.
- A password that somebody changed by hand.
- Who is logged in. Use the command `ACL WHOAMI` or `CLIENT LIST`.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app cannot connect | Timeout | Open **both** ports, in the group of the app too |
| `WRONGPASS` | Error in the app | The token is older than 15 minutes, the role has not `connect_policy_json`, or the user name is not from `user_names` |
| `NOAUTH`, or errors with `CROSSSLOT` or `MOVED` | Error in the app | The client is not one for clusters, or sends commands before the login |
| `NOPERM` | Error in the app, alarms `denied_commands` and `denied_keys` | Add the command or the keys to `access_string` |
| Too few free addresses in a subnet | The apply fails | Each subnet needs at least three |
| The first apply failed before the cache existed, and you corrected `engine` or the Region | The plan stops | Run the next apply with `-replace='module.<name>.terraform_data.created'` |
| "Already exists" | The apply fails | A change needs a new cache, see [Changes that need a new cache](#changes-that-need-a-new-cache) |
| The secret has no value yet | The apply fails: secret not found | Store the value first, then apply |
| Every plan shows a change of `access_string` | The plan | Write it as AWS shows it: `aws elasticache describe-users` |
| The KMS key is disabled or deleted | Alert `snapshot_failed`; later the cache cannot recover | Keep the key as long as the cache and its backups |
| A zone fails | Some errors for a short time | Let the client connect again. The data is in more than one zone |
| The cache is gone | Errors in the app | The app must work without a cache, slower. Fill a new one with `restore` |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Serverless caches in a Region | 40 | See Service Quotas in the console |
| Users in a Region | 2,000 | The same |
| User groups in a Region | 200 | The same |
| Users in a group | 100 | The same |
| Storage of one slot of the keys | 32 GB. Many keys with the same `{tag}` are in one slot | No. Alert `limit_near` |

See [quotas](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/quota-limits.html).

### Security & Compliance Guardrails

- **Private by default.** The module opens no port. `public_access` is your choice.
- **Never open without a login:** for Valkey and Redis OSS the plan stops without `users` or `user_group_id`.
- **Encryption cannot be off**, at rest or in transit.
- **No password in the state, a plan or an output.** The module takes only the ARN of a secret.
- **The name of the cache is public.** AWS writes it into a public list of certificates. Never write a customer or a secret in it.

#### Encryption

| `encryption` | Result | `kms_key_arn` |
| --- | --- | --- |
| `customer_key` (default) | Your key encrypts the data and the backups | Required |
| `aws_key` | The key that AWS owns | Must be left out |

- The key must be symmetric, enabled, and in the account and Region of the cache. The module checks that at plan. An ID is refused, because
  AWS answers with the ARN, and the two would never be equal.
- ElastiCache uses the key through a grant that it makes with the rights of whoever runs Terraform: `kms:CreateGrant` and `kms:DescribeKey` for
  this person or role. A key from `security/kms` allows that through IAM policies.
- If the key policy has a condition with `kms:ViaService`, AWS wants both names: `elasticache.<region>.amazonaws.com` and
  `dax.<region>.amazonaws.com`.
- The key policy never needs an output of this module, so key and cache can be made in one run.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for ElastiCache. No change of an input deletes the cache: the plan stops, or AWS refuses the new one. Removing the module deletes it |
| Backup and recovery | One backup each day, kept for 1 day. `backup_retention_days`, `restore` |
| KMS encryption | Always on, with your key by default, or `aws_key` |
| Encryption in transit | Always TLS, there is no switch |
| Logs | AWS has none for serverless caches |
| Alarms and alerts | `alarms` and `alerts`, off by default |
| IAM | No role. `connect_policy_json` for each user names only this cache and this user |
| Public access | Off. `public_access = true` for Valkey 9, only with IAM users |
| High availability | Always over the two or three zones of your subnets |
| Secrets | Only the ARN of a secret, read during the apply. Nothing is saved |
| Cost | No limit by default. `usage_limits` sets one. `min` costs money also without traffic |

#### Alarms

Off by default. `create = true` turns on every alarm with a default. Each one looks at one minute, and fires when three of the last five are above the
threshold.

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
- An encrypted topic must allow `cloudwatch.amazonaws.com`, also in its key policy. The complete example shows it.

#### Alerts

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

#### Sandbox test

- Needs `us-east-1` with the zones `a` and `b`. The caches cost money while the test runs, some minutes each.
- It creates a VPC, a security group and a KMS key, then Valkey, Redis OSS, Memcached and a public cache. It raises Valkey from 8 to 9, sets
  limits, alarms and alerts, and goes back.
- It checks that AWS accepts the users, the locked user, the access strings, the backups of Memcached and the public address. **It does not log
  in**, and it has no user with a password, because the secret needs a value by hand.
- The KMS key is deleted 7 days later. The role `AWSServiceRoleForElastiCache` stays in the account and costs nothing.

#### AWS references

- [Deployment options](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/WhatIs.deployment.html), [versions](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/engine-versions.html), [extended support](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/extended-support-versions.html)
- [Subnets and ports](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/getting-started-valkey-vpc.html), [public endpoint](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-public-endpoints-chapter.html), [network type](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-network-type.html), [read replicas](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/ReadReplicas.html)
- [Users and access strings](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Clusters.RBAC.html), [IAM login](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth-iam.html)
- [Encryption at rest](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/at-rest-encryption.html), [in transit](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/in-transit-encryption.html), [limits](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/Scaling-serverless.html), [backups](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/backups.html)
- [Metrics and events](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/serverless-metrics-events-redis.html), [events in EventBridge](https://docs.aws.amazon.com/eventbridge/latest/ref/events-ref-elasticache.html)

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
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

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

### Complete Production Example

1. `orders_cache` uses every input except `user_group_id` and `public_access`: Valkey with limits, backups, alarms and alerts. It starts
   with the data of an older cache. `app` and `partner` log in with IAM, and `old-reports` with a password, because its client has no IAM.
2. `orders_app_role` is the app. `partner_role` lets a role of another account read. The networks must be connected for that, which is not part
   of the example.
3. `sessions_cache` has Redis OSS, the key of AWS, and a user group that you made yourself.
4. `pages_cache` has Memcached, without users. Only the security group protects it.
5. `demo_cache` is on the internet, with small limits, and only for an IAM user.

The snapshot, the secret with its value and the group `company-redis-users` must exist before. All IDs are placeholders.

These cannot be combined: `users` with `user_group_id`; both of them with Memcached; `public_access` with `subnet_ids`, `security_group_ids`,
passwords, or another engine than Valkey 9.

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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "caches"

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
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "orders"
  cluster_name          = "shop-prod-orders"
  description           = "Cache of the orders app"
  tags                  = { Team = "orders" }
  engine                = "valkey"
  engine_version        = "9"
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  network_type          = "ipv4"
  subnet_ids            = module.vpc.subnet_ids["cache"]
  security_group_ids    = [module.cache_security_group.id]
  backup_retention_days = 7
  backup_window         = "03:00"
  restore               = { snapshot_arns = ["arn:aws:elasticache:${local.region}:${local.account_id}:serverlesscachesnapshot:shop-prod-orders-before-move"] }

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
    connect-to-cache = { json = module.orders_cache.connect_policy_json["app"] }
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
    connect-to-cache = { json = module.orders_cache.connect_policy_json["partner"] }
  }
}

module "sessions_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine             = "redis"
  engine_version     = "7"
  encryption         = "aws_key"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  user_group_id      = "company-redis-users"
}

module "pages_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "pages"
  engine             = "memcached"
  engine_version     = "1.6"
  kms_key_arn        = module.kms.arn
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
}

module "demo_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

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
    name      = module.orders_cache.id
    endpoint  = module.orders_cache.endpoint
    port      = module.orders_cache.port
    user_name = module.orders_cache.user_names["app"]
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change stops the plan: it needs a new cache. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change stops the plan: it needs a new cache. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change stops the plan: it needs a new cache. | `string` | **Required** | Yes |
| `cluster_name` | Own name of the cache, for when `<application>-<environment>-<name>` is longer than the 40 characters that AWS allows. It is part of the endpoint, of the user names and of public certificate logs, so never write a secret or customer name in it. A change stops the plan: it needs a new cache. | `string` | `null` | No |
| `tags` | Additional tags of the cache, the users, the alarms and everything else with tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `description` | Text about the cache, at most 255 characters. The default is "Cache `<name of the cache>`". | `string` | `null` | No |
| `engine` | valkey (default, cheaper and the choice of AWS), redis (Redis OSS) or memcached. From redis to valkey the data stays, but in two steps: see the README. A change from or to memcached stops the plan: it needs a new cache. | `string` | `"valkey"` | No |
| `engine_version` | Major version: 7, 8 or 9 for Valkey, 7 for Redis OSS, 1.6 for Memcached. AWS keeps the minor version new by itself. A higher number for Valkey is in place and cannot be undone. For a lower number the apply fails, and the cache stays. | `string` | **Required** | Yes |
| `encryption` | Encryption at rest: customer_key (default) uses kms_key_arn, aws_key uses the key that AWS owns. It can never be off. A change stops the plan: it needs a new cache. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key in this account and Region. Required while encryption is customer_key. Create it with security/kms. A change stops the plan: it needs a new cache. | `string` | `null` | No |
| `public_access` | false (default): the cache has only private addresses in your VPC. true: it has an address on the internet, without subnets and security groups, so only the IAM login protects it. Needs Valkey 9 and only IAM users. A change stops the plan: it needs a new cache. | `bool` | `false` | No |
| `subnet_ids` | Two or three private subnets of one VPC, each in another zone. Each needs at least three free addresses. Required, except with public_access. A change stops the plan: it needs a new cache. | `list(string)` | `[]` | No |
| `security_group_ids` | Your security groups for the cache. They must allow the ports from the apps: 6379 and 6380, or 11211 and 11212 for Memcached. The module opens nothing itself. Required, except with public_access. | `list(string)` | `[]` | No |
| `network_type` | ipv4 (default), ipv6 or dual_stack. The subnets must fit: ipv6 needs subnets with only IPv6, dual_stack needs both. A change stops the plan: it needs a new cache. | `string` | `"ipv4"` | No |
| `users` | Users for Valkey and Redis OSS, by a label of yours. AWS gets the name `<name of the cache>-<label>`. access_string says what the user may do, such as "on ~* +@all" for everything; write it in the order on, keys, channels, -@all or +@all, commands. Without password the user logs in with IAM: give the role of the app connect_policy_json[`<label>`]. password = { secret_arn, secret_version_id, password_version } reads the password from your secret: JSON with the key password, or only the password. Raise password_version to send the new value. At least one user, or user_group_id. | `map(object({...}))` | `{}` | No |
| `user_group_id` | ID of a user group that you made, in place of users, for example to use the same users for several caches. Its engine must fit: a Redis OSS cache needs a REDIS group. The module does not check who is in it. | `string` | `null` | No |
| `usage_limits` | Limits for the size and the traffic. By default there are none, and the cache grows with the use and the bill. storage_gb: 1 to 5000. ecpu_per_second: 1000 to 15000000. max is the most you pay for: above it AWS removes items or slows down requests. min is always ready, and you pay for it also without traffic. To take away one number, see the README. | `object({...})` | `null` | No |
| `backup_retention_days` | Days that the daily backup is kept, 0 to 35. 0 turns the backups off. The default is 1. Count on it that AWS deletes them together with the cache. | `number` | `1` | No |
| `backup_window` | Time in UTC when the daily backup starts, such as 03:00. By default AWS picks it. Removing it later keeps the last time. | `string` | `null` | No |
| `restore` | Fills a new cache from backups: snapshot_arns are ARNs of ElastiCache snapshots of this account and Region, or of RDB files in S3. It counts only when the cache is made; later changes are ignored. | `object({...})` | `null` | No |
| `alarms` | CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. storage and ecpu exist with a max in usage_limits or an entry in thresholds; connections, evictions, hit_rate, read_latency and write_latency only with an entry in thresholds. The README lists all keys. | `object({...})` | `{}` | No |
| `alerts` | Messages about this cache to an SNS topic, by your own label, off by default. events: failed (a change did not work), deleted, limit_near, snapshot_failed and changed (made, changed, backup done); default all but changed. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the cache, which is its ID in AWS. IAM users sign their token with it. | No |
| `arn` | ARN of the cache. | No |
| `endpoint` | Address of the cache, always with TLS. Pass it with port to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `reader_endpoint` | Address for reads that may be some milliseconds old. Use it with reader_port. Null when AWS gives none. | No |
| `port` | Port of the cache: 6379, or 11211 for Memcached. Pass it to the rule of the cache in network/security-group. | No |
| `reader_port` | Port for reads: 6380, or 11212 for Memcached. Open it too in network/security-group: many clients connect to both ports. | No |
| `user_names` | Label of users to the name that the app uses for the login, for its environment variables. Empty without users. | No |
| `connect_policy_json` | Label of each IAM user to the IAM policy that logs in as this user, at this cache only. For inline_policies of security/iam/role. Users with a password are not in it. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
