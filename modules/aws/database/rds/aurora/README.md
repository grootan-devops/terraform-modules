# AWS Aurora Module

Creates one Aurora cluster in one Region, with PostgreSQL or MySQL. All instances share one storage that keeps the data in three zones and grows
by itself. A second call in another Region makes a global database.

With only the required inputs you get two private serverless instances, a writer and a reader. They grow with the load up to 4 ACU (about 8 GiB of
memory each) and pause after 5 minutes without a connection. The data is encrypted with your key, TLS is forced, backups go back 7 days, IAM login
works, and nobody can delete the cluster by accident.

> **The first connection after a pause waits about 15 seconds, and 30 seconds or more after a day.** Give the app a longer connection timeout and let
> it try again. For a database that must always answer at once, set `serverless = { min_capacity = 0.5 }` or more, or use a fixed `instance_class`.

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App] -->|"endpoint, reader_endpoint, TLS"| cluster[aws_rds_cluster.this]
  app -->|"proxy.endpoint, TLS"| proxy["module.proxy[0]"] --> cluster
  secret["Your secret"] -->|"master_user.secret_arn, write-only"| cluster
  key["security/kms"] -->|kms_key_arn| cluster
  subnets["network/vpc"] -->|subnet_ids| group[aws_db_subnet_group.this] --> cluster
  sg["network/security-group"] -->|security_group_ids| cluster
  parameters[aws_rds_cluster_parameter_group.this] --> cluster
  cluster --> instances["aws_rds_cluster_instance.this, one for each entry of instances"]
  instances --> endpoints[aws_rds_cluster_endpoint.this]
  scaling[aws_appautoscaling_policy.readers] -->|more readers| cluster
  global["aws_rds_global_cluster.this[0]"] --> cluster
  global -->|global_id| second["Second call in another Region"]
  cluster --> stream[aws_rds_cluster_activity_stream.this] --> kinesis[Kinesis]
  cluster --> etl[aws_rds_integration.this] --> redshift[Redshift]
  cluster --> logs[observability/cloudwatch/log-group]
  cluster --> alarms[observability/cloudwatch/alarm]
  rules[aws_cloudwatch_event_rule.alert] --> topic[SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_rds_cluster.this` | Always | Most inputs |
| `aws_rds_cluster_instance.this[<label>]` | Always, except with `limitless` | `instances`, `instance_class`, `public_access` |
| `aws_db_subnet_group.this`, `aws_rds_cluster_parameter_group.this` | Always | `subnet_ids`, `parameters` |
| `terraform_data.created` | Always | Remembers the version and the kind of key at the start. Not in AWS |
| `aws_rds_shard_group.this[0]` | With `limitless` | `limitless`, `public_access` |
| `aws_rds_cluster_endpoint.this[<label>]` | With `endpoints` | `endpoints` |
| `aws_appautoscaling_target.readers[0]`, `aws_appautoscaling_policy.readers[0]` | With `reader_auto_scaling` | `reader_auto_scaling` |
| `aws_appautoscaling_scheduled_action.readers["<label>"]` | One for each schedule | `reader_auto_scaling.schedules` |
| `terraform_data.scaling_limits[0]` | With `reader_auto_scaling`. It makes the scaling new when its limits change. Nothing in AWS | - |
| `aws_rds_global_cluster.this[0]` | With `global.create` | `global` |
| `aws_rds_cluster_role_association.this[<feature>]` | With `associated_roles` | `associated_roles` |
| `aws_rds_cluster_activity_stream.this[0]` | With `activity_stream` | `activity_stream` |
| `aws_rds_integration.this[<label>]` | With `integrations` | `integrations` |
| `module.role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | With `enhanced_monitoring`, unless you set `role` | `managed_policy_arns`, `permissions_boundary_arn` |
| `module.proxy[0]` ([`database/rds/proxy`](../proxy/README.md)) | With `proxy` | `proxy` |
| `module.log_group[<type>]` ([`observability/cloudwatch/log-group`](../../../observability/cloudwatch/log-group/README.md)) | With `logs.create` | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert[<label>]` and its target | With `alerts` | `alerts` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| A database for tests, or one that is often idle | The defaults, with `instances = { a = {} }` for one instance |
| A small database that always answers at once | `serverless = { min_capacity = 0.5 }` |
| Steady load | A fixed `instance_class`, such as `db.r8g.large` |
| More reads, and the load changes | Serverless readers, or `reader_auto_scaling` with fixed instances |
| Reports that must not slow down the app | One instance with `promotion_tier = 15`, and an entry in `endpoints` for it |
| A copy of production for a test | `restore = { source_cluster_id = "...", clone = true }` |
| To undo a mistake | `restore` into a second cluster, to the second before it |
| A copy in another Region | `global`, see [Several Regions](#several-regions) |
| Many reads and writes to storage | `io_optimized`: AWS says it pays off when I/O is 25 percent or more of the bill |
| More writes than the largest instance can take, or more than 256 TiB | `limitless`, see [Limitless](#limitless) |
| Many short connections, such as from Lambda | `proxy = {}` and `iam_users`, see [Proxy](#proxy). The cluster then never pauses |

#### One for many, or one each?

You pay for the instances and the storage, not for each database in the cluster. Small apps can share one.

| Situation | Better |
| --- | --- |
| Several small apps, tests, internal tools | One cluster. Make a database and a user for each app with SQL |
| Apps that are idle at different times | One each, serverless with `min_capacity = 0`: a shared cluster pauses only when nobody uses it |
| An app with much load, or its own version, restore or Region | One each. An upgrade and a restore are always for the whole cluster |
| Data that other teams must never reach | One each, with its own key and security group |

`iam_users` are users of the whole cluster. What each may do in which database, you set with SQL.

#### Before the first apply

**The password must be in the secret first.** Make the secret with `security/secrets-manager` (`terraform apply -target=module.database_password`),
store the value by hand, then apply the rest. The secret holds `{"password": "..."}`, or only the password: 8 to 41 characters, without spaces,
`/`, `"` and `@`. The user guide of AWS allows more characters for PostgreSQL, but the API reference does not, so the module takes the smaller limit.
The same counts for the 16 characters of `master_user.name`.

**Terraform reads the secret in every plan and apply**, but sends the password only when the cluster is made or `password_version` goes up. Every role
that runs plan or apply needs `secretsmanager:GetSecretValue`, and `kms:Decrypt` for the key of the secret. If the secret is empty or has a
password that AWS does not take, every plan stops, also for other changes.

- The password goes to AWS through a write-only argument. **It is not in the state, not in the plan and not in an output.**
- For a new password: store it in the secret, then raise `master_user.password_version`. It changes at once.

**The security group** must allow the output `port` from the app. The module opens nothing.

#### Instances

- **AWS decides who is the writer**: at the start the first one that is ready, later the one with the lowest `promotion_tier` when the writer
  fails. Terraform does not care which one it is, so a failover changes nothing in the plan. To choose: `aws rds failover-db-cluster
  --db-cluster-identifier <name> --target-db-instance-identifier <instance>`.
- **Zones:** AWS picks "an appropriate zone" for each instance. If you must be sure, name them with `availability_zone`. With one instance, a
  failure means a wait of some minutes until AWS has made a new one. The data is safe in both cases.
- Renaming a label makes a new instance and deletes the old one. Add the new one first, in an apply of its own.
- `db.t3` and `db.t4g` are for tests. A global database, the Data API and the activity stream do not work with them.

#### Serverless

- One ACU is about 2 GiB of memory with the CPU for it. You pay for what each instance uses, not for `max_capacity`.
- **PostgreSQL has at most 2,000 connections with a `min_capacity` of 0 or 0.5.** AWS advises at least 2 ACU when you use Database Insights.
- After a change of `max_capacity`, some parameters such as `max_connections` need a restart.
- A mix works: fixed and `db.serverless` instances in one cluster.

- **Versions:** the pause needs at least PostgreSQL 15.7, 16.3, 17.4 or 18.3, or MySQL 3.08.0. For an older one set `min_capacity = 0.5`, the plan tells
  you. More than 128 ACU needs at least 15.5, 16.1 or 3.06.0, and the plan does not check that.

**These things prevent the pause**, and AWS gives no error:

| What | Which instances stay awake |
| --- | --- |
| An open connection, also from a connection pool | The instance |
| A proxy, from this module or another one | All |
| A global database | In the primary the writer, and readers with `promotion_tier` 0 or 1. In the other Regions all |
| `integrations`, logical replication or binlog | The writer, and readers with `promotion_tier` 0 or 1 |
| A reader that is awake | The writer |

A reader with `promotion_tier` 0 or 1, like the default 1, pauses and grows together with the writer. From 2 on, it does so by itself. Jobs of
`pg_cron` or the MySQL event scheduler do **not** wake up a paused instance: they are skipped.

#### Reader auto scaling

- AWS adds readers with names like `application-autoscaling-...`. **Terraform does not know them.** The next plan is empty, and AWS removes only
  readers that it made itself. They get the tags of the writer, but `alerts` do not name them.
- A new reader has the class of the writer. So give the writer and its replacements the same class.
- **Before `terraform destroy`:** set `reader_auto_scaling = null` and apply, then delete the readers `application-autoscaling-...` of this cluster
  by hand: `aws rds delete-db-instance --db-instance-identifier <name>`. The provider does not delete them, and AWS refuses to delete a cluster
  that still has one. Look for them too when you only turn the scaling off.
- **By time:** `schedules` set another `min` and `max` at a time, such as more in the morning and less at night. They stay until the next schedule. A higher `min` works at once, without waiting for load,
  and a lower `max` takes readers that AWS made away. `expression` is `cron(...)` with six fields, `rate(...)` or `at(...)` for one time.
- Terraform does not set back what a schedule changed. A new `max_readers`, or another number of `instances`, makes the scaling again with the normal limits, until the next schedule runs. No reader is removed by that.
- `max_readers` counts all readers. The ones in `instances` always stay: add an entry there for a larger minimum.

#### Several Regions

A global database copies everything to other Regions, usually in less than a second. One call of this module is one cluster in one Region:

```hcl
module "orders_virginia" {
  # ...
  cluster_name = "shop-prod-orders-virginia"
  global       = { create = true }
}

module "orders_ireland" {
  # ...
  providers    = { aws = aws.ireland }
  cluster_name = "shop-prod-orders-ireland"
  global       = { id = module.orders_virginia.global_id, primary_region = "us-east-1" }
}
```

- The global database is `<cluster name>-global`. Both calls can be in the same run. The cluster names must differ, also over Regions.
- The second call has no `master_user` and no `database_name`: it gets all data and users from the first. It needs its own key, network, parameters,
  roles, logs and alarms. Keep `engine_version` and `parameters` the same in all calls.
- Up to 10 more Regions, and only one cluster in each.
- **A running cluster can become global**: add `global = { create = true }`. The module sees that the cluster is there and makes it the primary.
- **Writes** go only to the primary. The output `global_endpoint` always points to it. With `write_forwarding = true` a reader in another Region
  passes simple writes on.

**When a Region fails, or you want to move:**

1. Planned: `aws rds switchover-global-cluster --global-cluster-identifier <global id> --target-db-cluster-identifier <ARN>`. No data is lost.
   In an emergency: `aws rds failover-global-cluster ... --allow-data-loss`.
2. **The next plan does not undo it.** The module ignores which cluster is the primary.
3. Keep `engine_version`. While the first cluster is not the primary, change nothing in it that only a writer can do, such as `password_version`, `integrations` or
   `reader_auto_scaling`. Zero-ETL stops after a failover and must be made again. Auto scaling does not work there.
4. `primary_region` can stay as it is: it only counts when the cluster is made.

If somebody detaches a cluster, it stays alone, and every plan warns you. AWS cannot add a running cluster again: make a new second one.

**Delete it** in this order: set `deletion_protection = false` in all calls and apply. Then remove the calls of the other Regions, then the first
one. In one `terraform destroy` Terraform does the same by itself. Switch back to the first cluster before, because AWS deletes the primary last.

**To keep the clusters and only end the global database:** first apply `deletion_protection = false` in all calls. Then, in one more apply, remove
`global` from all calls, and give the other Regions a `master_user` with the user name of the first cluster. This sets their password again. If AWS
refuses that while a cluster is still leaving, apply once more. Then turn the protection on again.

#### Upgrades

| Upgrade | What to do |
| --- | --- |
| Minor version, one Region | AWS does it in the maintenance window (`updates.auto_minor`). Or raise `engine_version`: it also waits for the window, or runs at once with `updates.immediately` |
| Minor version, global | AWS never does it by itself. Raise `engine_version` in all calls. The global database upgrades all clusters, at once |
| Major version | `updates = { allow_major = true, immediately = true }` and the new `engine_version`, in all calls. **There is no way back.** Try it on a clone first |

- When AWS already has a newer minor version than `engine_version`, the plan stays empty. In a global database the plan stops and tells you the version.
- Before a major version, stop the activity stream and look at replication slots and at the parameters: the module makes a new parameter group for
  the new version. In a global database AWS puts the default parameters in place first, and Terraform changes them back at the end of the apply. Restart
  the instances after it.
- Blue/green deployments are the way with the shortest outage. See [What this module cannot set](#what-this-module-cannot-set).

#### Parameters

One parameter group for the whole cluster. These change **without a restart**, when the group is already in use:

- PostgreSQL: `idle_in_transaction_session_timeout`, `lock_timeout`, `log_autovacuum_min_duration`, `log_connections`, `log_disconnections`,
  `log_lock_waits`, `log_min_duration_statement`, `log_statement`, `log_temp_files`, `random_page_cost`, `ssl_min_protocol_version`,
  `statement_timeout`, `timezone`, `work_mem`
- MySQL: `general_log`, `innodb_lock_wait_timeout`, `innodb_print_all_deadlocks`, `interactive_timeout`, `long_query_time`, `max_allowed_packet`,
  `server_audit_events`, `server_audit_excl_users`, `server_audit_incl_users`, `server_audit_logging`, `slow_query_log`, `wait_timeout`

`ssl_min_protocol_version` and `tls_version` take only TLS 1.2 and 1.3.

**All others wait for a restart of each instance**, also if AWS could change them at once: `aws rds reboot-db-instance --db-instance-identifier
<instance>`. A new cluster starts with all of them. The module always sets `rds.force_ssl` or `require_secure_transport`, and you cannot turn them off.

#### Log in with IAM

1. Name the users in `iam_users`, and give the output `connect_policy_json` to the role of the app.
2. Make the user in the database. PostgreSQL: `CREATE USER orders_app; GRANT rds_iam TO orders_app;`. MySQL: `CREATE USER orders_app IDENTIFIED WITH
   AWSAuthenticationPlugin AS 'RDS';`.
3. The app asks for a token (`aws rds generate-db-auth-token`) and uses it as the password, with TLS. It is good for 15 minutes.

An administrator of the account can log in as any such user. IAM login needs 300 to 1000 MiB of memory.

#### Proxy

`proxy = {}` puts an RDS Proxy in front of the cluster: a pool of open connections that many clients share. It logs in to the database with IAM as the
users in `iam_users`, so there is no password. Give the app the output `proxy.endpoint`, and its role `proxy.user_connect_policy_json["<user>"]`.

| It helps with | It does not help with |
| --- | --- |
| Many short connections, such as from Lambda | A few apps that keep their own connections open |
| More clients than the database can take | Sessions with `SET`, temporary tables or locks: they hold a connection for themselves |
| Shorter errors when the writer fails | A database that shall pause to save money |

- **It costs money every hour, also without traffic**: for each vCPU of the instances, or for each ACU of serverless ones with a minimum of eight. Each
  entry in `proxy.endpoints` costs extra.
- **Serverless instances never pause behind a proxy**, because it keeps connections open. With `min_capacity = 0`, also the default, every plan
  warns. Set `serverless = { min_capacity = 0.5 }` or more, and the warning ends.
- **Security groups:** the proxy uses those of the database, if you set none, and takes at most 5. Then this group needs a rule in and a rule out for itself, on the port of
  the database, and a rule in from the app on `proxy.port`. An own group for the proxy is clearer, see the complete example.
- `proxy.port` is always 5432 or 3306, also when the database has another `port`.
- **Passwords:** `proxy.secrets` for users that have one. `proxy.role`, `managed_policy_arns` and `permissions_boundary_arn` are only for the role of
  the proxy, not for the one of Enhanced Monitoring.
- **Endpoints:** `proxy.endpoint` goes to the writer. For reads add `endpoints = { reader = {} }`: it needs a second instance. A proxy uses all readers: the
  parts in the input `endpoints` of the cluster do not work through it.
- **Global database:** use one proxy in each Region. In a Region that is not the primary the main address refuses every query, so an address for reads is
  required there. After a failover send the writes to the proxy of the new primary. With `write_forwarding`, lower `pool.max_connections_percent`
  by the value of `aurora_fwd_writer_max_connections_pct`.
- **New subnets mean a new proxy**, with an outage of some minutes. To change only those of the database, first set `proxy.subnet_ids` to the old ones.
- **Restore:** a restored cluster needs its own proxy, its address is new, and the call needs another `name`: see [Restore](#restore). The users come with
  the data.
- **Order:** the proxy is made after the instances, and deleted before them. Turning it off or on does not touch the cluster.
- The proxy has the name of the cluster, or `proxy.name`. A new name also gives a new address.
- The log group `/aws/rds/proxy/<name>` uses the key of this module, so the key policy must allow it.

AWS takes these versions, and the plan stops for older ones: PostgreSQL 15.2, 16.1, 17.4, 18.3, MySQL 3.01.0 and all of 8.4. Some Regions have no
proxy, or not in every zone.

All fields are explained in [`database/rds/proxy`](../proxy/README.md). **Use that module by itself** for a second proxy, for a database made elsewhere, for
IPv6, or when another team owns the proxy.

#### Limitless

Aurora PostgreSQL Limitless Database is one database whose tables are spread over many instances (shards). Other instances (routers) take the SQL and
send it to the right shards. AWS makes, grows and replaces all of them. For the app it is one address.

```hcl
engine_version = "16.11-limitless"
limitless      = { min_capacity = 16, max_capacity = 400, standby_copies = 1 }
```

| Use it when | Do not use it when |
| --- | --- |
| One writer, also the largest, is not enough | A larger `instance_class`, more readers or `io_optimized` solve it |
| Nearly every query names one customer, order or other key | Queries join everything with everything |
| You can choose this key for each large table now | The app needs something from the list below |

- **It is limitless from the start, or never.** AWS cannot change a cluster in either direction, and the plan stops. Move the data with SQL (`COPY`).
- **The minimum always runs and costs money**: at least 16 ACU, about 32 GiB of memory, with no pause. Each standby copy adds the full compute again.
  I/O-Optimized storage, 31 days of insights, Enhanced Monitoring and the logs cost extra too.
- **You split the tables with SQL.** A new table is a standard table on a single shard. Say how a table is split before you create it:

```sql
SET rds_aurora.limitless_create_table_mode = 'sharded';
SET rds_aurora.limitless_create_table_shard_key = '{"customer_id"}';
CREATE TABLE orders (customer_id bigint, order_id bigint, PRIMARY KEY (customer_id, order_id));
```

- **Connect** to the output `endpoint` and the database `postgres_limitless`. `reader_endpoint` is null: a router serves reads and writes.
- **Capacity** is for all instances together. `max_capacity` at the start also decides how many routers and shards there are: up to 400 gives 2 and 2. Later
  changes of the capacity work in place, but this number stays; more shards and routers come with SQL. Restart the group after a change of
  `max_capacity` when you need more connections: `aws rds reboot-db-shard-group`.
- `standby_copies` can change in place. 2 needs subnets in three zones. With 0, nothing takes over at once when an instance fails.
- `public_access` cannot change later: the plan stops.
- **The module turns on what AWS needs**: `io_optimized`, `insights` with 31 days, `enhanced_monitoring` with 60 seconds, and the PostgreSQL log with your key and
  3 days. You can choose more, but not turn them off. There are two log groups, one for the cluster and one for the shards.
- **Only minor upgrades**, with `engine_version`.
- **Alarms:** `capacity`, `cpu`, `memory` and `transaction_ids`, and `reader_lag` with standby copies. `connections` exists too, but AWS does not name its
  dimensions, so the module refuses it. For the others there is no metric.
- **Alerts:** also take `maintenance`: AWS sends there that a split of a shard waits for you, or has failed.
- **Not confirmed:** AWS offers IAM login, but no page says if the policy needs the ID of the cluster, as in `connect_policy_json`, or of the shard group
  (`shardgroup-...`). For `database_name`, AWS documents only `postgres_limitless`.
- **Deleting:** the instances go first, then the cluster with its final snapshot. On a protected cluster the instances are deleted before AWS refuses: the
  data is safe, but the database is offline until the next apply.
- The role that runs Terraform needs `rds:CreateDBShardGroup`, `ModifyDBShardGroup`, `DeleteDBShardGroup` and `DescribeDBShardGroups`.
- Up to 5 in a Region. Not in `ap-east-2` (Taipei), and not in the zone `use1-az3`.

Refused at plan with `limitless`, because AWS does not support it: aurora-mysql, `proxy`, `instances`, `instance_class`, `serverless`, `reader_auto_scaling`, `endpoints`,
`global`, `data_api`, `activity_stream`, `integrations`, roles for Lambda and machine learning, and major upgrades. AWS also has no AWS Backup, blue/green
deployment, `pg_dump` or clone for it.

**Restore:** AWS can do it, the provider cannot: it does not send the insights that AWS asks for. So `restore` is refused too. Restore the cluster with
`aws rds restore-db-cluster-from-snapshot` or `restore-db-cluster-to-point-in-time`, with the name, subnet group and key that this module uses, then import it
as `aws_rds_cluster.this`. The next apply adds the shard group. Without a shard group nobody can reach the data.

The versions 16.4, 16.6 and 16.8 are at the end of their support: take 16.11 or later. See [examples/limitless](examples/limitless/main.tf).

#### Data API

`data_api = true` lets a role run SQL with `aws rds-data execute-statement`, without a connection. The role needs this, and a user and password in a
secret:

| Action | On |
| --- | --- |
| `rds-data:ExecuteStatement`, `BatchExecuteStatement`, `BeginTransaction`, `CommitTransaction`, `RollbackTransaction` | The output `arn` |
| `secretsmanager:GetSecretValue`, and `kms:Decrypt` for its key | The secret |

It always asks the writer, also for reads. An answer has at most 1 MiB.

#### Roles for other services

- **PostgreSQL:** the key in `associated_roles` is the feature: `s3Import`, `s3Export`, `Lambda`, `Comprehend`, `SageMaker` or `Bedrock`.
- **MySQL:** the key is a label of yours. Also set the parameter for the service, such as `aws_default_s3_role` or `aws_default_lambda_role`, to the
  same ARN. See [the MySQL example](#mysql).
- The role must trust `rds.amazonaws.com`. AWS allows 5 roles for each cluster, and here each one for one feature.
- The database also needs a network path to the service, such as an endpoint from `network/vpc-endpoint`.

#### Zero-ETL

- The target must be ready first: Redshift with `enable_case_sensitive_identifier`, and this cluster (output `arn`) as an authorized source.
- The module sets the replication parameters. **In a running cluster, restart the writer first:** apply the parameters (set them in `parameters`),
  restart, then move to `integrations`. In a new cluster nothing is needed.
- AWS makes only one integration at a time. Add them one by one, or run `terraform apply -parallelism=1`.
- PostgreSQL needs `data_filter`, and a primary key on every table. Without a filter, MySQL sends all tables.
- Versions: at least PostgreSQL 16.4, 17.4 or 18.3, or MySQL 3.05.2. MySQL 8.4 does not work.
- An integration cannot be repaired: change the target, and Terraform makes a new one. It copies everything again.

#### Activity stream

- Every login and statement goes to a Kinesis stream that AWS makes and encrypts with your key: output `activity_stream_name`. The reader needs
  `kms:Decrypt` on the key.
- **Starting and stopping restarts the cluster at once.** A change between `async` and `sync` does both.
- `sync` waits until each event is stored. `async` is faster, and can lose events when something fails.
- In a global database, turn it on in each call. Not available in China and GovCloud.

#### Restore

1. Add a second call with another `name`, and `restore` with a snapshot, or with the old cluster and a `time`. Another `cluster_name` alone is not
   enough: roles, alarms and alerts are called `<application>-<environment>-<name>`. A second role with the same name fails, and the second call
   would take the alarms and alerts of the first one.
2. **Apply twice.** The provider cannot send all settings while it restores. The second apply turns on `insights` and `data_api`.
3. Point the app to the new endpoint, then remove the old call.

- `restore` counts only when the cluster is made. Later changes do nothing, and you can remove it: then `master_user` must be set.
- A copy of a cluster starts with the version of the old one. A higher `engine_version` then upgrades it in the second apply.
- Without `master_user`, the old user and password stay. With it, `name` must be the old name, and the password is new.
- The copy gets the key of this call. With `encryption = "aws_key"` the snapshot must be encrypted already.
- A clone works in the same Region. It costs storage only for what changes. For a cluster of another account, that account shares it with
  `security/ram`.
- A cluster from a point in time or clone is in Extended Support. The plan warns you, with the command to turn it off.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the port. For IAM login, make a role in this account with `connect_policy_json` that the other account may assume |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `global`, with a second call. See [Several Regions](#several-regions) |

A global database works only inside one account. A snapshot can be shared with another account by hand, and restored there with `restore`.

#### Lifecycle and recreation

**The module never replaces a running cluster.** The provider would do it for these changes, and would delete the instances before AWS refuses to
delete the cluster. So the plan stops with a message, and nothing changes:

| Change | Instead |
| --- | --- |
| `application`, `environment`, `name`, `cluster_name` | Set `cluster_name` to the old name |
| `engine`, or `limitless` on or off | A second cluster, and move the data |
| `public_access` with `limitless` | Keep the old value |
| `encryption`, `kms_key_arn` | Restore a snapshot into a second cluster with the new key |
| `database_name`, `master_user.name` | Make databases and users with SQL |
| Another major version, without `updates.allow_major` | See [Upgrades](#upgrades) |

If the new key is made in the same run, the plan cannot see it, and the apply stops at the cluster. Log groups and insights may already use the new
key: set the old one again and apply. The activity stream keeps its key and does not restart.

These work in a running cluster:

| Change | What happens |
| --- | --- |
| `instance_class` | The instance restarts, in the maintenance window or at once with `updates.immediately`. Every plan shows the change until then |
| `port`, `activity_stream` | **All instances restart at once** |
| `engine_version` | Short outage, see [Upgrades](#upgrades) |
| `instances[*].availability_zone`, or a new label | A new instance; the data stays. **Never all in one apply** |
| `integrations[*].target_arn` | A new integration that copies everything again |
| `parameters` | See [Parameters](#parameters) |
| `subnet_ids` | In place, only in the same VPC. AWS probably refuses to remove the subnet of an instance. **With `proxy` and no `proxy.subnet_ids`: also a new proxy**, and apps cannot connect through it for some minutes |
| `io_optimized` | In place, on at most once in 30 days. With `r6gd`, `r6id` or `r8gd` it restarts the instances |
| `insights` | In place. Go from `advanced` to `standard` first and then to `off`: no page says if AWS takes both in one step |
| `limitless` (capacity and copies), `serverless`, backups, windows, alarms, `tags` | In place |
| `logs` off, or a type less | The cluster stops sending first, then the log group and its data are deleted. The code has `create_before_destroy` on the cluster for this order: else AWS could make the group again, without your key and without an end date |

**Deleting:** `deletion_protection` protects the cluster and its data, **but not the instances**. `terraform destroy` on a protected cluster first
deletes all instances, and then stops. The data is safe, but the database is offline until you apply again. **A member of a global database is also detached
before AWS refuses.** It cannot join again: you need a new second cluster. So set `deletion_protection = false` and apply before you remove a call.

The final snapshot is
`<cluster name>-final-<8 characters>`. The characters are new for each cluster, so a second delete works too. Automatic backups are deleted
with the cluster.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_rds_cluster` | `cluster_identifier` | `application`, `environment`, `name`, or `cluster_name` |
| | `engine`, `engine_version`, `database_name`, `port`, `tags`, `deletion_protection` | Same name |
| | `master_username`, `master_password_wo`, `master_password_wo_version` | `master_user` |
| | `db_subnet_group_name`, `db_cluster_parameter_group_name`, `vpc_security_group_ids` | The groups of the module, `security_group_ids` |
| | `storage_encrypted`, `kms_key_id`, `storage_type`, `network_type` | Always on, `kms_key_arn`, `io_optimized`, always IPv4 |
| | `cluster_scalability_type`, `engine_mode` | `limitless` |
| | `serverlessv2_scaling_configuration` | `serverless` |
| | `iam_database_authentication_enabled`, `enable_http_endpoint` | `iam_login`, `data_api` |
| | `global_cluster_identifier`, `source_region`, `enable_global_write_forwarding` | `global` |
| | `snapshot_identifier`, `restore_to_point_in_time` | `restore` |
| | `backup_retention_period`, `preferred_backup_window` | `backup_retention_days`, `backup_window` |
| | `skip_final_snapshot`, `final_snapshot_identifier`, `copy_tags_to_snapshot` | `final_snapshot`; tags are always copied |
| | `preferred_maintenance_window`, `auto_minor_version_upgrade`, `allow_major_version_upgrade`, `apply_immediately` | `maintenance_window`, `updates` |
| | `database_insights_mode`, `performance_insights_*` | `insights` |
| | `enabled_cloudwatch_logs_exports` | `logs` |
| | `engine_lifecycle_support` | Always without Extended Support |
| | All others | See [Not covered](#not-covered) |
| `aws_rds_cluster_instance` | `identifier`, `instance_class`, `promotion_tier`, `availability_zone` | `instances`, `instance_class` |
| | `publicly_accessible` | `public_access` |
| | `monitoring_interval`, `monitoring_role_arn` | `enhanced_monitoring`, `role` |
| | Windows, updates, tags | As the cluster |
| `aws_rds_cluster_endpoint` | `custom_endpoint_type`, `static_members`, `excluded_members` | `endpoints` |
| `aws_rds_cluster_parameter_group` | `parameter`, `family` | `parameters`, `engine_version` |
| `aws_db_subnet_group` | `subnet_ids` | Same name |
| `aws_rds_global_cluster` | `global_cluster_identifier`, `engine_version`, `deletion_protection` | Always `<cluster name>-global`, `engine_version`, `deletion_protection` |
| | `source_db_cluster_identifier`, `force_destroy` | Set by the module: a cluster that is there, and the opposite of `deletion_protection` |
| `aws_rds_shard_group` | `min_acu`, `max_acu`, `compute_redundancy`, `publicly_accessible` | `limitless`, `public_access` |
| | `db_shard_group_identifier` | The name of the cluster |
| `aws_rds_cluster_role_association` | `feature_name`, `role_arn` | `associated_roles` |
| `aws_rds_cluster_activity_stream` | `mode`, `kms_key_id` | `activity_stream`, `kms_key_arn` |
| `aws_rds_integration` | `target_arn`, `data_filter`, `kms_key_id` | `integrations`, `kms_key_arn` |
| | `additional_encryption_context` | Always `aurora-cluster = <cluster name>` with your key |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and its waiting times |

#### Not covered

| Left out | Reason |
| --- | --- |
| `manage_master_user_password`, `master_password` | AWS would make a secret of its own, or the password would be in the state |
| Multi-AZ DB cluster (`db_cluster_instance_class`, `allocated_storage`, `iops`) | That is RDS, not Aurora |
| Aurora Serverless v1 (`engine_mode = "serverless"`, `scaling_configuration`) | Retired |
| `domain`, `domain_iam_role_name` (login with Active Directory) | Niche. Use IAM login |
| `s3_import`, `replication_source_identifier` | Only to move an old MySQL database once. A global database replaces the replica |
| `availability_zones` of the storage | AWS picks three. A list of fewer makes the provider replace the cluster |
| `db_parameter_group_name`, `db_instance_parameter_group_name` | The parameter group of the cluster has all parameters for the instances too |
| `enable_local_write_forwarding` | Niche: it does not reach AWS with a restore, and the provider never reads it back. Let the app write to `endpoint` |
| `backtrack_window` | Only MySQL, only when the cluster is made, not with a global database. Restore to a second does the same in a new cluster |
| `network_type` = `DUAL` (IPv6) | Niche. Apps in the VPC reach IPv4 |
| `ca_cert_identifier` | The default certificate of AWS is right. Another one restarts each new instance |
| `monitoring_interval`, `monitoring_role_arn` of the cluster, except with `limitless` | AWS lets either the cluster or its instances manage this. The provider has 0 as the default for each instance, so with only the cluster every plan would show a change |
| Scaling by connections, own cooldowns | Only you could know a good number of connections. The defaults of AWS wait 300 seconds |
| A second cluster of a global database without instances ("headless") | It saves money, but it needs an instance before it can take over |
| `delete_automated_backups` | Always deleted with the cluster. The final snapshot stays |
| `iam_roles`, `cluster_members` | The module uses separate resources |
| Manual snapshots, copies of them, exports to S3 | Not part of a running database. `storage/backup` makes extra backups |
| Zero-ETL to S3 Tables | Still a preview |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Blue/green deployment for Aurora | `aws rds create-blue-green-deployment`. The new cluster takes the old name, but Terraform then has the old instances in its state: import the new ones | Only when a short outage is too long |
| Extended Support off, after a restore to a point in time | `aws rds modify-db-cluster --db-cluster-identifier <name> --engine-lifecycle-support open-source-rds-extended-support-disabled` | Do it. The plan warns until it is done. One AWS page says that Extended Support is for the life of a cluster, another that this command ends it: not confirmed |
| More than 256 ACU | The provider allows 256, AWS up to 384 with some versions: `aws rds modify-db-cluster --serverless-v2-scaling-configuration` | A fixed class |
| Restore of a Limitless Database | See [Limitless](#limitless) | |
| Another VPC | AWS can move a cluster: `aws rds modify-db-cluster --db-subnet-group-name`. The provider would make a new cluster instead | Restore into a second cluster there |
| Delete the readers of auto scaling together with the cluster (`DeleteDBInstances`) | `aws rds delete-db-instance` for each one | See [Reader auto scaling](#reader-auto-scaling) |
| Restart, failover, switchover | `aws rds reboot-db-instance`, `failover-db-cluster`, `switchover-global-cluster` | |

#### What Terraform does not show

- Readers of auto scaling, and which instance is the writer.
- `global.write_forwarding`: the provider does not read it back. If somebody changes it by hand, the plan stays empty.
- A higher `engine_version` that waits for the maintenance window: `aws rds describe-db-clusters --query "DBClusters[].PendingModifiedValues"`.
- Users, databases and grants inside the database.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The secret is empty or has no `password` | Every plan and apply stops at `ephemeral.aws_secretsmanager_secret_version.master` | Store the value, then apply again |
| A first apply with `restore` or `global` stops half-way | The next plan wants to replace the cluster | `terraform untaint 'module.<name>.aws_rds_cluster.this'`, then fix the input and apply |
| Making the shard group of `limitless` fails or takes longer than 45 minutes | The next apply wants to make it again. It may already run and cost money | `terraform import 'module.<name>.aws_rds_shard_group.this[0]' <cluster name>`, then apply |
| The app cannot connect | Timeout | Allow the port in both security groups. After a pause, wait longer |
| `no pg_hba.conf entry ... no encryption`, or MySQL error 3159 | The app connects without TLS | Turn on TLS in the app, with the [certificates of RDS](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/UsingWithRDS.SSL.html) |
| The writer fails | Alert `failover`. Often less than 30 seconds of errors | Let the app connect again. With one instance it takes minutes |
| The cluster cannot use its key | Alert `failure`; the cluster stops | Turn the key on again and look at its policy. Without the key the data is lost |
| Too many connections | Errors in the app, alarm `connections` | `proxy`, or a larger `max_capacity` |
| The version does not support a feature | The apply fails | Choose a newer `engine_version` |
| Not enough capacity in a zone | The apply fails | Another `instance_class`, or serverless |
| First use of auto scaling or RDS in the account | An error about a service-linked role | `iam:CreateServiceLinkedRole` for the role that runs Terraform |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Clusters in a Region | 40 | Yes |
| Instances in a Region, with RDS, Neptune and DocumentDB | 40, in Mumbai 20 | Yes |
| Readers in a cluster | 15. With `global`, one less for each other Region | No |
| Custom endpoints in a cluster | 5 | Yes |
| Roles in a cluster | 5 | Yes |
| Cluster parameter groups in a Region | 50. Each call needs one, and two during a major upgrade | Yes |
| Integrations in a Region | 100 | No |
| Proxies in an account | 20 | Yes |
| Limitless Databases in a Region | 5 | Yes |
| Clones of one cluster | 15, then AWS makes a full copy | No |
| Storage of a cluster | 256 TiB, less for older versions | No |

See [Aurora quotas](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/CHAP_Limits.html).

### Security & Compliance Guardrails

- **TLS is always forced** and encryption at rest cannot be off.
- **Private by default.** `public_access = true` gives public addresses, and then only the security groups stand between the internet and the login.
- **No password in Terraform.** The module reads your secret in each run and never stores it.
- **Roles:** the one for Enhanced Monitoring has no rights on your data. The one of the proxy may only log in as the named users and read the
  named secrets. The first uses the AWS policy
  `AmazonRDSEnhancedMonitoringRole`, and trusts `monitoring.rds.amazonaws.com` only for this account.
- `connect_policy_json` names each user and this cluster, without `*`.
- The code skips two rules of the scanner `trivy`: `AWS-0133` (insights of an instance), because `insights` belongs to the whole cluster, and
  `AWS-0343` (deletion protection), because it is on by default and `deletion_protection` is your choice.

#### Key policy

The key must let IAM policies of the account decide, as `security/kms` does. The role that runs Terraform then lets RDS use the key
(`kms:CreateGrant`, `kms:DescribeKey`). More is needed for:

| With | Principal | Actions | Condition |
| --- | --- | --- | --- |
| `logs`, `proxy` | `logs.<Region>.amazonaws.com` | `kms:Encrypt`, `Decrypt`, `ReEncrypt*`, `GenerateDataKey*`, `DescribeKey` | `kms:EncryptionContext:aws:logs:arn` like `...:log-group:/aws/rds/cluster/<cluster name>/*`, and `...:/aws/rds/proxy/<proxy name>` |
| `integrations` | `redshift.amazonaws.com` | `kms:CreateGrant` | `kms:EncryptionContext:aurora-cluster` is `<cluster name>` |
| `alarms`, `alerts` with an encrypted topic | `cloudwatch.amazonaws.com`, `events.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `kms:EncryptionContext:aws:sns:topicArn` is the topic |

`security/kms` adds `kms:GrantIsForAWSResource` to the statement for Redshift. The AWS example does not have it: not confirmed that it works.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On, for the cluster and the global database. AWS does not protect the instances |
| Backup and recovery | Every second of the last 7 days, and a final snapshot. `storage/backup` can add more with the output `arn` |
| KMS encryption | Your key by default, for data, backups, insights, logs, the activity stream and zero-ETL. `aws_key` is the other choice, `off` does not exist |
| Encryption in transit | TLS is always forced, 1.2 or later |
| Logs | `logs`, off by default, 3 days, with the key of the module. MySQL gets the parameters that write the audit, general and slowquery log. For `audit`, set `server_audit_events` in `parameters` for more than `CONNECT,QUERY_DCL` |
| Alarms and alerts | `alarms` and `alerts`, both off by default |
| IAM | IAM login on. Roles only with Enhanced Monitoring and with `proxy`: `managed_policy_arns`, `permissions_boundary_arn` or your own `role` |
| Public access | Off. `public_access` turns it on, `data_api` opens an AWS address that needs IAM |
| High availability | Two instances, data in three zones. `global` for another Region |
| Secrets | Only the ARN of your secret, read without a trace in the state |
| Cost | Serverless instances pause. Storage, backups above the size of the data, and all options cost money. A paused cluster still pays for storage |

`enhanced_monitoring` writes to the log group `RDSOSMetrics`, which AWS makes for the whole account and Region. It is not encrypted with your key,
and this module does not set how long it keeps data: set it once by hand with `aws logs put-retention-policy`. No AWS page says if readers of auto
scaling send this data too.

#### Alarms

Off by default. `create = true` turns on every alarm with a default that fits the cluster. Each one looks at the busiest or worst instance, and fires
after 15 minutes.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `cpu` | `CPUUtilization` | Above, in percent | 80 |
| `memory` | `FreeableMemory` | Below, in bytes | 268435456 (256 MiB) |
| `capacity` | `ACUUtilization`, or `DBShardGroupACUUtilization` | Above, in percent of `max_capacity`. Only with `db.serverless` or `limitless` | 90 |
| `reader_lag` | `AuroraReplicaLagMaximum` | Above, in milliseconds. With two or more instances | 1000 |
| `global_lag` | `AuroraGlobalDBRPOLag` | Above, in milliseconds. Only with `global`, and it has data only in a cluster that is not the primary | 5000 |
| `transaction_ids` | `MaximumUsedTransactionIDs` | Above. Only aurora-postgresql | 1000000000 |
| `volume_space` | `AuroraVolumeBytesLeftTotal` | Below, in bytes. Only aurora-mysql | 1099511627776 (1 TiB) |
| `connections` | `DatabaseConnections` | Above, on one instance | Only with a threshold |
| `deadlocks` | `Deadlocks` | Above, in one second | Only with a threshold |
| `local_storage` | `FreeLocalStorage` | Below, in bytes. For fixed instances | Only with a threshold |

The thresholds are our choice, AWS gives no numbers for them.

#### Alerts

Rules on the default event bus, for the cluster and the instances in `instances`. AWS sends these events "on a best effort basis".

| Event | Tells you about |
| --- | --- |
| `availability` | An instance stopped or restarted |
| `failover` | A new writer, or a switch to another Region |
| `failure` | Something that AWS could not do, such as use the key |
| `low_storage` | Local storage or the volume is nearly full |
| `deletion` | The cluster or an instance is gone |
| `maintenance` | Upgrades and patches, also those that are waiting |
| `recovery` | AWS repairs an instance |
| `configuration_change` | A new password, class or parameter group, or the activity stream |

#### Sandbox test

- Runs in `us-east-1` and `eu-west-1`. It makes four clusters, which cost money while the test runs. That can take two hours.
- It creates networks, keys, a secret with a test password, and removes everything. The keys stay for 7 days, as waiting for deletion.
- It checks the defaults and an empty second plan, all options in a running cluster, a global database from a running cluster and its second Region,
  MySQL with its logs, and a clone.
- It puts a proxy in front of the running cluster and removes it again.
- **Limitless is a test of its own**, because it runs 16 ACU or more all the time: `terraform init -test-directory=tests/sandbox/limitless`, then
  `terraform test -test-directory=tests/sandbox/limitless`. It runs in
  `us-east-2`, makes the smallest one, looks for an empty second plan, and grows it.
- It does not check a login, a failover between Regions, the activity stream, zero-ETL, auto scaling and major upgrades.
- The service-linked roles of RDS and the log group `RDSOSMetrics` stay in the account.

#### AWS references

- [Serverless limits](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-serverless-v2.setting-capacity.html), [the pause](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-serverless-v2-auto-pause.html), [reader auto scaling](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Integrating.AutoScaling.html), [custom endpoints](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Endpoints.Custom.html)
- [Global database](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database.html), [switchover and failover](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database-disaster-recovery.html), [upgrades](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database-upgrade.html)
- [Changes and their downtime](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Modifying.html), [deleting](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/USER_DeleteCluster.html), [Extended Support](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/extended-support.html)
- [Activity streams](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/DBActivityStreams.html), [zero-ETL](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/zero-etl.html), [Data API](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/data-api.html), [Limitless](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/limitless.html), [IAM login](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/UsingWithRDS.IAMDBAuth.html)
- Versions with their end dates: [PostgreSQL](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraPostgreSQLReleaseNotes/aurorapostgresql-release-calendar.html), [MySQL](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraMySQLReleaseNotes/AuroraMySQL.release-calendars.html), [metrics](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.AuroraMonitoring.Metrics.html), [events](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/USER_Events.Messages.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 the features in use had no end date.
`engine_version` has no default, because the parameter group depends on it. The module refuses versions that are in Extended Support, or will be
within a year: PostgreSQL 14 and older, MySQL 5.7. `17.7` and `8.0.mysql_aurora.3.10.0` have long-term support.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine             = "aurora-postgresql"
  engine_version     = "17.7"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-orders-AbCdEf" }
}
```

#### MySQL

A cluster with an audit log and files from S3:

```hcl
module "catalog_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "catalog"
  engine             = "aurora-mysql"
  engine_version     = "8.0.mysql_aurora.3.10.0"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  database_name      = "catalog"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-catalog-AbCdEf" }
  associated_roles   = { files = "arn:aws:iam::111122223333:role/shop-prod-catalog-files" }

  parameters = { aws_default_s3_role = "arn:aws:iam::111122223333:role/shop-prod-catalog-files" }

  logs = {
    create = true
    types  = ["audit", "error"]
  }
}
```

#### Limitless Database

```hcl
module "ledger_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "ledger"
  engine             = "aurora-postgresql"
  engine_version     = "16.11-limitless"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-ledger-AbCdEf" }
  iam_users          = ["ledger_app"]
  limitless          = { min_capacity = 16, max_capacity = 400, standby_copies = 1 }
}
```

### Complete Production Example

1. `orders_database` in Virginia uses every feature of PostgreSQL with fixed instances, and has a proxy with its own security group. `orders_database_ireland` joins it as the second Region.
2. `orders_database_test` is a serverless clone for tests, with one instance that pauses.
3. `orders_app_role` may log in as `orders_app`, to the cluster and to the proxy.

Store the value of `database_password` before the clusters are made: see [Before the first apply](#before-the-first-apply). The policies
`company-baseline` and `company-boundary`, the bucket `shop-prod-imports`, the secret of the user `reports` and the Redshift namespace must exist. All IDs are placeholders.

These cannot be combined: `global` with `restore`; `serverless` with `reader_auto_scaling` or `activity_stream`;
`encryption = "aws_key"` with `activity_stream`.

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
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"

  log_actions = [
    "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
    "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
  ]
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app      = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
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
    database = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.64.0/24", eu-west-1b = "10.30.65.0/24" } }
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
    database = { security_group_id = module.database_security_group.id, from_port = 5432 }
    proxy    = { security_group_id = module.proxy_security_group.id, from_port = 5432 }
  }
}

module "proxy_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"
  description = "RDS Proxy of the orders database"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }

  egress = {
    database = { security_group_id = module.database_security_group.id, from_port = 5432 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Database of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app   = { security_group_id = module.app_security_group.id, from_port = 5432 }
    proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 }
  }
}

module "database_security_group_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Database of the orders app"
  vpc_id      = module.vpc_ireland.id

  ingress = {
    vpc = { cidr_ipv4 = "10.30.0.0/16", from_port = 5432 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = local.log_actions
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/*/shop-*"] }]
    }
  }

  service_principals = {
    redshift = {
      service            = "redshift.amazonaws.com"
      actions            = ["kms:CreateGrant"]
      encryption_context = { aurora-cluster = "shop-prod-orders-virginia" }
    }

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
  name        = "orders"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = local.log_actions
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/rds/cluster/shop-*"] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "database_password" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Main user of the orders database. Store the value by hand before the database is made."
  kms_key_arn = module.kms.arn
}

module "import_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-database-import"
  description      = "Lets the orders database read import files."
  trusted_services = ["rds.amazonaws.com"]
  trust_conditions = { "rds.amazonaws.com" = { source_accounts = [local.account_id] } }

  inline_policies = {
    read-files = {
      statements = {
        ListBucket = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::shop-prod-imports"] }
        ReadFiles  = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::shop-prod-imports/*"] }
      }
    }
  }
}

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "orders"
  cluster_name       = "shop-prod-orders-virginia"
  tags               = { Team = "orders" }
  engine             = "aurora-postgresql"
  engine_version     = "17.7"
  database_name      = "orders"
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = [module.database_security_group.id]
  port               = 5432
  public_access      = false
  encryption         = "customer_key"
  kms_key_arn        = module.kms.arn
  master_user        = { name = "root1", secret_arn = module.database_password.arn, password_version = 1 }
  iam_login          = true
  iam_users          = ["orders_app"]
  data_api           = true
  instance_class     = "db.r8g.large"

  instances = {
    one     = { promotion_tier = 0, availability_zone = "us-east-1a" }
    two     = { promotion_tier = 0, availability_zone = "us-east-1b" }
    reports = { promotion_tier = 15, availability_zone = "us-east-1c", instance_class = "db.r8g.xlarge" }
  }

  reader_auto_scaling = {
    max_readers = 5
    cpu_percent = 60

    schedules = {
      morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 3, max = 5 }
      evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2 }
    }
  }

  endpoints = {
    app     = { type = "reader", excluded_instances = ["reports"] }
    reports = { type = "any", instances = ["reports"] }
  }

  global                = { create = true, write_forwarding = true }
  io_optimized          = true
  backup_retention_days = 14
  backup_window         = "02:00-03:00"
  maintenance_window    = "sun:03:30-sun:04:30"
  deletion_protection   = true
  final_snapshot        = true
  updates               = { auto_minor = true, allow_major = false, immediately = false }

  parameters = {
    log_min_duration_statement = "1000"
    shared_preload_libraries   = "pg_stat_statements,pg_cron"
  }

  associated_roles = { s3Import = module.import_role.arn }
  activity_stream  = "async"

  proxy = {
    name                        = "shop-prod-orders"
    iam_users                   = ["orders_app"]
    secrets                     = { reports = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-reports-AbCdEf", iam_login = false } }
    subnet_ids                  = module.vpc.subnet_ids["database"]
    security_group_ids          = [module.proxy_security_group.id]
    managed_policy_arns         = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
    permissions_boundary_arn    = "arn:aws:iam::${local.account_id}:policy/company-boundary"
    endpoints                   = { reader = { role = "read_only" } }
    pool                        = { max_connections_percent = 80, max_idle_connections_percent = 40, borrow_timeout_seconds = 30 }
    idle_client_timeout_seconds = 900
    logs                        = { retention_days = 14 }
    alarms                      = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { pinned = 20 } }
    alerts                      = { problems = { sns_topic_arn = module.alerts.arn } }
  }

  integrations = {
    sales = {
      target_arn  = "arn:aws:redshift-serverless:${local.region}:${local.account_id}:namespace/11111111-1111-4111-8111-111111111111"
      data_filter = "include: orders.public.*"
    }
  }

  insights = "advanced"

  enhanced_monitoring      = { interval_seconds = 30 }
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"

  logs = {
    create         = true
    types          = ["iam-db-auth-error", "postgresql"]
    retention_days = 14
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["memory"]
    thresholds    = { connections = 800, cpu = 70 }
  }

  alerts = {
    problems = { sns_topic_arn = module.alerts.arn }
    changes  = { sns_topic_arn = module.alerts.arn, events = ["configuration_change", "maintenance"], enabled = false }
  }
}

module "orders_database_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"
  providers = { aws = aws.ireland }

  application        = "shop"
  environment        = "prod"
  name               = "orders"
  cluster_name       = "shop-prod-orders-ireland"
  engine             = "aurora-postgresql"
  engine_version     = "17.7"
  instance_class     = "db.r8g.large"
  subnet_ids         = module.vpc_ireland.subnet_ids["database"]
  security_group_ids = [module.database_security_group_ireland.id]
  kms_key_arn        = module.kms_ireland.arn
  global             = { id = module.orders_database.global_id, primary_region = local.region, write_forwarding = true }
}

module "orders_database_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "orders"
  engine              = "aurora-postgresql"
  engine_version      = "17.7"
  instances           = { one = {} }
  serverless          = { min_capacity = 0, max_capacity = 2, pause_after_seconds = 600 }
  subnet_ids          = module.vpc.subnet_ids["database"]
  security_group_ids  = [module.database_security_group.id]
  kms_key_arn         = module.kms.arn
  restore             = { source_cluster_id = module.orders_database.id, clone = true }
  deletion_protection = false
  final_snapshot      = false
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    log-in-to-cluster = { json = module.orders_database.connect_policy_json }
    log-in-to-proxy   = { json = module.orders_database.proxy.user_connect_policy_json["orders_app"] }
  }
}

output "orders_database_endpoints" {
  description = "Give them to the orders app: writer in any Region, writer and readers in this Region, the reports, and the proxy for functions."
  value = {
    global  = module.orders_database.global_endpoint
    writer  = module.orders_database.endpoint
    readers = module.orders_database.custom_endpoints["app"]
    reports = module.orders_database.custom_endpoints["reports"]
    proxy   = module.orders_database.proxy.endpoint
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `cluster_name` | Own name of the cluster, for when `<application>-<environment>-<name>` is too long, or to keep the name of an older cluster. Each cluster of a global database needs another name, also in another Region. It is part of the endpoint. Cannot change for a running cluster. | `string` | `null` | No |
| `tags` | Additional tags for everything that takes tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `engine` | aurora-postgresql or aurora-mysql. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `engine_version` | Full version, such as 17.7 for aurora-postgresql, 8.4.mysql_aurora.8.4.7 or 8.0.mysql_aurora.3.10.0 for aurora-mysql, or 16.11-limitless together with limitless. A higher one upgrades in place, with a short outage. In a global database the call with global.create upgrades all clusters; give every call the same version. If AWS already runs a newer minor version, nothing happens. | `string` | **Required** | Yes |
| `instance_class` | Size of the instances: db.serverless grows and shrinks with the load, or a fixed class such as db.r8g.large. db.t3 and db.t4g are for tests. A change restarts the instance. | `string` | `"db.serverless"` | No |
| `instances` | The instances, by a label of yours: 1 to 16, two by default (a and b). AWS makes one the writer and the others readers, and changes that when the writer fails. instance_class: for this one only. promotion_tier: 0 to 15, the lowest becomes the writer first; serverless readers in 0 and 1 have the size of the writer. availability_zone: AWS picks one if not set; a change makes a new instance. | `map(object({...}))` | `null` | No |
| `serverless` | Limits for every db.serverless instance, in ACU (about 2 GiB of memory each), in steps of 0.5. min_capacity 0 pauses an instance without connections after pause_after_seconds (300 to 86400, 300 by default); the next connection waits about 15 seconds. 0.5 or more never pauses. Older versions cannot pause, and the plan says so. | `object({...})` | `null` | No |
| `limitless` | Aurora PostgreSQL Limitless Database: one database whose tables are spread over many instances that AWS manages. Off by default. min_capacity (16) to max_capacity (16 to 6144) in ACU for all of them together; the minimum always runs and costs money. standby_copies: 0, 1 or 2 more copies in other zones, each costs the full compute again. Only for a new cluster, forever. The module then turns on io_optimized, insights with 31 days, enhanced_monitoring and the PostgreSQL log, because AWS needs them. | `object({...})` | `null` | No |
| `reader_auto_scaling` | AWS adds and removes readers, off by default. max_readers counts all readers, also those in instances, which always stay. cpu_percent: the CPU to keep, as the average of all readers. New readers have the class of the writer. Not with db.serverless. schedules: another min and max number of readers at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours. | `object({...})` | `null` | No |
| `endpoints` | Extra addresses for a part of the instances, by a label of yours. type: reader (default) or any, which can also reach the writer. instances: only these labels of instances. excluded_instances: all but these, also readers that come later. Without both: all. | `map(object({...}))` | `{}` | No |
| `subnet_ids` | Your private subnets, in at least two zones of one VPC. The module cannot move a running cluster to another VPC. | `list(string)` | **Required** | Yes |
| `security_group_ids` | Your security groups for the database. They must allow the output port from the apps. The module opens nothing itself. | `list(string)` | **Required** | Yes |
| `port` | Port of the database, 1150 to 65535. By default 5432 for PostgreSQL and 3306 for MySQL. A change restarts all instances at once. | `number` | `null` | No |
| `public_access` | true gives the instances public addresses. The database is then on the internet: only your security groups and the logins protect it. Needs public subnets. Off by default. | `bool` | `false` | No |
| `proxy` | RDS Proxy in front of the cluster, off by default: it costs money also without traffic, and keeps serverless instances awake. proxy = {} takes iam_users, subnets, security groups, key and tags of the database. name: own name, else that of the cluster. iam_users and secrets: who may log in. endpoints: more addresses; role read_only (default) is for reads. role, managed_policy_arns and permissions_boundary_arn are for the role of the proxy only. The README of database/rds/proxy explains each field. | `object({...})` | `null` | No |
| `encryption` | Encryption at rest: customer_key uses kms_key_arn, aws_key uses the AWS key for RDS. It cannot be off. Cannot change for a running cluster. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN or ID of your KMS key, in the Region of the cluster. Required while encryption is customer_key. Used for the data, backups, insights, logs, the activity stream and zero-ETL. Cannot change for a running cluster. | `string` | `null` | No |
| `database_name` | First database, made with the cluster. None by default; PostgreSQL always has postgres. Cannot change for a running cluster. | `string` | `null` | No |
| `master_user` | Main user. name: cannot change later. secret_arn: your secret, as JSON with the key password, or only the password (8 to 41 characters). secret_version_id: one version, else the newest. password_version: raise it to send a new password. The password is never in the state. Required, except with restore or for a cluster that joins a global database. | `object({...})` | `null` | No |
| `iam_login` | Lets database users log in with IAM and a short token, not a password. On by default, without cost. Each user must also be allowed inside the database, see the README. | `bool` | `true` | No |
| `iam_users` | Names of database users for the output connect_policy_json. The module does not make them in the database. | `set(string)` | `[]` | No |
| `data_api` | RDS Data API: SQL over HTTPS with IAM, without a connection in the VPC. The address belongs to AWS and is reachable from the internet with the right IAM policy. Off by default. Not with db.t classes. | `bool` | `false` | No |
| `parameters` | Settings of the database engine for the whole cluster: name to value. Some change at once, most need a restart of the instances, see the README. The module sets the ones that force TLS, and those that integrations need. | `map(string)` | `{}` | No |
| `associated_roles` | Roles that the database uses for other services: feature to role ARN. aurora-postgresql: s3Import, s3Export, Lambda, Comprehend, SageMaker or Bedrock. aurora-mysql: a label of yours; also name the role in parameters, such as aws_default_s3_role. Each role once. | `map(string)` | `{}` | No |
| `integrations` | Zero-ETL: AWS copies the data all the time to Amazon Redshift or a SageMaker lakehouse, by a label of yours. target_arn: the Redshift namespace or Glue catalog, in the same Region. data_filter: such as include: orders.public.*; required for aurora-postgresql, all tables by default for aurora-mysql. Changes parameters that need a restart in a running cluster. | `map(object({...}))` | `{}` | No |
| `activity_stream` | Sends all database activity to a Kinesis stream that AWS makes, for audits: null (off, the default), async, or sync (aurora-postgresql only: safer and slower). Kinesis costs money. Needs customer_key and db.r or db.x2g instances, no serverless. Every change of it restarts the cluster at once. | `object({...})` | `null` | No |
| `global` | Global database over several Regions, off by default. First call: create = true; the global database is `<cluster-name>`-global. Second call, in another Region: id from the output global_id of the first call, and primary_region. write_forwarding: a cluster that is not the primary passes writes on. A failover changes the roles, and the next plan keeps them. | `object({...})` | `null` | No |
| `restore` | Fills a new cluster with old data. snapshot_id: name or ARN of a snapshot. Or source_cluster_id: name of a cluster, or ARN if it is shared by another account; with time in UTC (else the newest), or clone = true for a fast copy that shares the storage. Only for a new cluster: later changes do nothing. | `object({...})` | `null` | No |
| `backup_retention_days` | Days to go back to any second, 1 to 35. Backups cannot be off. | `number` | `7` | No |
| `backup_window` | Daily time for the backup in UTC, at least 30 minutes, such as 02:00-03:00. Not in the maintenance window. By default AWS picks one. | `string` | `null` | No |
| `maintenance_window` | Weekly time for updates in UTC, at least 30 minutes, such as sun:03:00-sun:04:00. By default AWS picks one. | `string` | `null` | No |
| `updates` | auto_minor: AWS installs new minor versions in the maintenance window; not in a global database. allow_major: must be true to raise the major version; needs immediately, and there is no way back. immediately: do not wait for the maintenance window. | `object({...})` | `{}` | No |
| `deletion_protection` | AWS refuses to delete the cluster and the global database. On by default. The instances are not protected, see the README. | `bool` | `true` | No |
| `final_snapshot` | Makes a last snapshot when the cluster is deleted. On by default. It stays in the account and costs money until you delete it. | `bool` | `true` | No |
| `io_optimized` | Aurora I/O-Optimized: no charge for reads and writes, but a higher price for instances and storage. Off by default. AWS lets you turn it on once in 30 days. Always on with limitless. | `bool` | `null` | No |
| `insights` | Database Insights: standard keeps 7 days of load data without a charge, advanced keeps 15 months and costs money, off turns it off. aurora-mysql on db.t3 needs off. With limitless, standard keeps 31 days, which costs money. | `string` | `"standard"` | No |
| `enhanced_monitoring` | Values of the operating system of each instance in CloudWatch Logs. interval_seconds: 0 (off, the default), 1, 5, 10, 15, 30 or 60, and 60 by default with limitless. It costs the price of the logs. They go to the group RDSOSMetrics, which all databases of the account share. | `object({...})` | `{}` | No |
| `role` | Your own role for enhanced_monitoring, as { arn }. It must trust monitoring.rds.amazonaws.com. By default the module makes one with the AWS policy for it. | `object({ arn })` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module, as ARNs. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | ARN of a policy that limits what the role of the module can do. | `string` | `null` | No |
| `logs` | Database logs in CloudWatch, off by default, and always on with limitless. types: postgresql, instance and iam-db-auth-error for aurora-postgresql (default postgresql); audit, error, general, slowquery, instance and iam-db-auth-error for aurora-mysql (default error). The module turns on the audit, general and slowquery log in the engine too. retention_days: 0 never ends. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. connections, deadlocks and local_storage exist only with an entry in thresholds, because only you know what is normal. The README lists all keys. | `object({...})` | `{}` | No |
| `alerts` | Messages about the cluster and its instances to an SNS topic, by your own label, off by default. events: availability, deletion, failover, failure, low_storage (these five by default), configuration_change, maintenance and recovery. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the cluster, which is its ID in AWS. Pass it to database/rds/proxy. | No |
| `arn` | ARN of the cluster. Pass it to a policy for the Data API, or to storage/backup. | No |
| `resource_id` | ID that never changes, cluster-..., for IAM policies with rds-db:connect. | No |
| `endpoint` | Address of the writer. It follows a failover in the Region. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `reader_endpoint` | Address for reads, spread over all readers. With only one instance it reaches the writer. Null with limitless: use endpoint for everything. Pass it to the app. | No |
| `custom_endpoints` | Label in endpoints to its address. Pass one to the app. | No |
| `port` | Port of the database. Pass it to the rule of the database in network/security-group. | No |
| `connect_policy_json` | IAM policy to log in as one of iam_users, for inline_policies of security/iam/role. Null without iam_users. | No |
| `proxy` | The proxy, null when it is off. endpoint and endpoints go to the app, port to network/security-group, user_connect_policy_json[user] to inline_policies of security/iam/role. These policies are for the proxy; connect_policy_json of this module is for the cluster itself. | No |
| `global_id` | Name of the global database, for global.id in the call of the next Region. Null without global. | No |
| `global_endpoint` | Address of the writer in whatever Region it is. Only in the call with global.create, and null or empty until the plan after the first apply. | No |
| `activity_stream_name` | Kinesis stream with the database activity, for integration/eventbridge/pipe or a function. Null when it is off. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
