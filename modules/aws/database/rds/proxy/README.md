# AWS RDS Proxy Module

Creates one RDS Proxy: a pool of database connections between your apps and one database: an RDS instance with MySQL, MariaDB,
PostgreSQL or SQL Server, or an Aurora cluster.
Many short connections, for example from Lambda, then share a few long ones, and a failover of the database is shorter for the app.

With only the required inputs you get a proxy with TLS that nobody outside of your network can reach, a role with only the rights that it
needs, and a log group with your key that keeps 3 days. Alarms, alerts and more endpoints are off.

> **You pay for the proxy every hour, also when nobody uses it.** The price follows the size of the database behind it: for each vCPU, at least
> two, or for each capacity unit (ACU) of a serverless instance, at least eight. So an Aurora cluster that pauses still costs money for the
> proxy. Each entry in `endpoints` costs extra. See [prices](https://aws.amazon.com/rds/proxy/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App] -->|"endpoint, TLS, IAM or password"| proxy[aws_db_proxy.this]
  reader[App that only reads] -->|"endpoints"| more["aws_db_proxy_endpoint.this[label]"] --> proxy
  proxy -->|pool| group[aws_db_proxy_default_target_group.this] --> target[aws_db_proxy_target.this]
  target -->|target| db[("RDS instance or Aurora cluster")]
  secrets[security/secrets-manager] -->|"secrets, only the ARN"| role["module.role[0]"] -->|role_arn| proxy
  proxy --> logs[module.log_group]
  proxy --> alarms[module.alarms]
  proxy -->|events| rule["aws_cloudwatch_event_rule.alert[label]"] --> topic[SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_db_proxy.this` | Always | `engine`, `iam_users`, `secrets`, `subnet_ids`, `security_group_ids`, `network_type`, `idle_client_timeout_seconds` |
| `aws_db_proxy_default_target_group.this` | Always. AWS makes the group with the proxy, the module sets its values | `pool` |
| `aws_db_proxy_target.this` | Always | `target` |
| `aws_db_proxy_endpoint.this["<label>"]` | One for each entry | `endpoints` |
| `module.role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | Unless you set `role` | `iam_users`, `secrets`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the name of the role, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.log_group` ([`observability/cloudwatch/log-group`](../../../observability/cloudwatch/log-group/README.md)) | Always | `logs`, `encryption`, `kms_key_arn` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | One for each entry | `alerts` |

- The proxy waits for the whole role and the log group (`depends_on`). The endpoints wait for the database, because AWS wants a reader first.
- The target group, the target and the endpoints are made again when the proxy is made again (`replace_triggered_by`). They have its name, so
  Terraform would not see it.
- The module looks nothing up in AWS about the database, the subnets or the secrets. So all of them can be made in the same run.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Apps that log in with their IAM role, and no password at all | `iam_users` and `target.resource_id` |
| Apps that log in with IAM, but the database only knows passwords | `secrets` |
| Apps that can only use a password | `secrets` with `iam_login = false` |
| Reads that go to the readers of an Aurora cluster | `endpoints = { reader = {} }` |
| Apps in another VPC of the same Region | An entry in `endpoints` with `subnet_ids` and `security_group_ids` of that VPC |
| Several proxies for one database | One call for each, and `pool.max_connections_percent` together at most 100 |

#### Engines

| | `mysql`, `aurora-mysql` | `mariadb` | `postgres`, `aurora-postgresql` | `sqlserver`, also `sqlserver-ee`, `-se`, `-ex`, `-web` |
| --- | --- | --- | --- | --- |
| Versions of RDS that AWS names | 5.7, 8.0, 8.4, 9.7 | 10.5 to 12.3 | 11 to 18 | 2016 to 2022. **Not 2025** |
| Port of the proxy | 3306 | 3306 | 5432 | 1433 |
| IAM all the way (`iam_users`) | Yes | Yes | Yes | **No**, the plan stops |
| App with IAM, proxy with a secret | Yes | Yes | Yes | Yes, if the driver can send a token |
| App with a password | `MYSQL_CACHING_SHA2_PASSWORD` | `MYSQL_NATIVE_PASSWORD`, AWS has no other | `POSTGRES_SCRAM_SHA_256` | `SQL_SERVER_AUTHENTICATION` |
| TLS to the proxy | Up to 1.3 | Up to 1.2 | Up to 1.3 | Always on, the highest version is not confirmed |
| `pool.max_connections_percent` by default | 100 | 100 | 100 | 10 |
| `pool.ignore_set_statements` | Yes | Yes | No | No |
| `pool.init_query` | Yes | Yes | Yes | Yes, but not for connections with MARS |
| `endpoints` | Only Aurora | No | Only Aurora | No |

- **Oracle, Db2 and RDS Custom:** AWS has no RDS Proxy for them. The plan stops.
- **SQL Server:** no Active Directory users. Names are case-sensitive: if apps use `Admin` and `admin`, make a secret for each. A token goes into its own field of the driver, such as `accessToken`
  (JDBC), and not into the password. `@@IDENTITY`, `@@ROWCOUNT` and `SCOPE_IDENTITY` are right only in the same statement.
- **MariaDB:** users with the `ed25519` plugin do not work.
- AWS does not limit the editions of SQL Server in its list.

#### How users log in

| | `iam_users` | `secrets` | `secrets` with `iam_login = false` |
| --- | --- | --- | --- |
| From the app to the proxy | IAM token | IAM token | Password |
| From the proxy to the database | IAM token | Password from the secret | Password from the secret |
| The secret | None | `{"username": "...", "password": "..."}` | The same |
| The database | IAM login turned on, and the user made for IAM | A normal user with a password | The same |
| The app needs | `user_connect_policy_json` | `user_connect_policy_json` | The password |

- You can use both inputs in one proxy, but each user is only in one of them.
- **You make the users in the database yourself.** For `iam_users`, PostgreSQL: `GRANT rds_iam TO orders_app;`, MySQL and MariaDB:
  `CREATE USER 'orders_app' IDENTIFIED WITH AWSAuthenticationPlugin AS 'RDS';`. A PostgreSQL user of `secrets` must **not** have `rds_iam`.
- The key in `secrets` must be the same as `username` in the secret. The module never reads the secret, so it cannot check this.
- **You store the value of the secret yourself**, for example in the console. When the password changes, change the secret and the database.
  The proxy reads the new value itself.
- The kind of password login follows the engine, see [Engines](#engines). The older `POSTGRES_MD5`, and `MYSQL_NATIVE_PASSWORD` for MySQL, are not offered.
- The name of the proxy does not work in a policy: AWS wants its ID, which starts with `prx-`. The outputs already have it.

#### Connect an app

1. **Security groups.** The group of the proxy lets the app in on the output `port` (see [Engines](#engines), always, also when the database has another
   port), and lets the proxy out to the port of the database. The group of the database lets the proxy in.
2. **Role of the app.** Give it `user_connect_policy_json["<user>"]`.
3. **App.** Use the output `endpoint` as the host, with TLS (`sslmode=require` or `verify-full`, `--ssl-mode=REQUIRED`, `Encrypt=True`). With IAM, make the
   token for the endpoint of the proxy, not for the database.

The certificate of the proxy is from AWS Certificate Manager. A client that checks it needs the
[Amazon root certificates](https://www.amazontrust.com/repository/), not the ones of RDS.

#### Database in the same run

Pass the outputs of the database module:

```hcl
target = { type = "cluster", id = module.orders_database.id, resource_id = module.orders_database.resource_id }
```

- `type` must be a plain word, not something that AWS returns, because the plan needs it.
- `id` is the name, such as `shop-prod-orders`. An ARN or an address is refused. The provider waits up to 5 minutes for an instance that AWS is
  still creating.
- **Aurora:** a cluster exists before its instances. AWS needs a running instance to connect, and a reader for a `read_only` endpoint. The output `id` of
  [`database/rds/aurora`](../aurora) waits for the instances. With another module or resource, add `depends_on` to the call of this module.

#### Pool and pinning

- `pool.max_connections_percent` is the part of `max_connections` of the database that the proxy may use. Leave some for people and jobs that
  connect directly. AWS wants it at least 30 percent above what you use. SQL Server allows very many connections, so AWS starts there with 10 percent.
- **Pinning:** when a client uses `SET` (with SQL Server only some, such as `SET NOCOUNT`), prepared statements in SQL, temporary tables or locks, its connection cannot be shared until it ends. Then the proxy
  helps little. Look at it with the alarm `pinned`, put common settings into `pool.init_query`, and see
  [the list of AWS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-pinning.html).
- `pool.ignore_set_statements` (only MySQL and MariaDB) shares a connection although a client used `SET`. **Another client can then see these settings.** Use it only
  when you know that they do not matter.
- `pool.init_query` can be read by everybody who may look at the proxy, and it is in the Terraform state. Never write a password in it.

#### Remove a pool setting

The provider sends no empty value, so AWS keeps the old one ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/49875)). The apply works, but it shows a warning, and
every plan shows the change again.

| Remove | How |
| --- | --- |
| `pool.init_query` | Set it to `"SELECT 1"`. This SQL does nothing and replaces the old one |
| `pool.init_query`, without any SQL | Remove the input, then run the command below with your own numbers |
| `pool.ignore_set_statements` | Set it to false, then run the command below with `SessionPinningFilters=[]` in place of `InitQuery=""`. Not confirmed that AWS takes the empty list: look at the answer. **Until then one client can still see the settings of another** |

```bash
aws rds modify-db-proxy-target-group --db-proxy-name shop-prod-orders --target-group-name default \
  --connection-pool-config 'MaxConnectionsPercent=100,MaxIdleConnectionsPercent=50,ConnectionBorrowTimeout=120,InitQuery=""'
```

If the command does not help, a new proxy does: `terraform apply -replace='module.orders_proxy.aws_db_proxy.this'`, with an outage.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. The database must be in that account |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the port. With IAM: make a role in this account with `user_connect_policy_json` that the other account may assume. The app takes on this role |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The database and the secrets must be in that Region |
| Copy it to other Regions | Not possible. With an Aurora global database, make one proxy in each Region, for the cluster there |

- **Aurora global database:** the proxy of a second Region can only read, so use a `read_only` endpoint there. After a failover the roles change:
  send the writes of the app to the proxy of the new main Region. The module needs no change for that.
- The proxy must be in the VPC of the database. An entry in `endpoints` can be in another VPC of the same Region, only with Aurora.
- `us-east-1` has no RDS Proxy in the zone `use1-az3`, and `us-west-1` none in `usw1-az2`. Do not use subnets there. The zone IDs are different from the
  names such as `us-east-1a`: see `aws ec2 describe-availability-zones`.

#### Lifecycle and recreation

The proxy stores no data. A new proxy means an outage of some minutes: Terraform deletes the old one first, because both have the same name.

| Change | What happens |
| --- | --- |
| `subnet_ids`, `network_type`, `engine` with another port | **New proxy**. The apps cannot connect until it is ready |
| `application`, `environment`, `name`, `proxy_name` | The proxy gets the new name in place, but **its address changes**. The target, the endpoints, the role and the log group are made again |
| `target` | The proxy leaves the old database and takes the other one. The address stays, connections break |
| `role`, subnets of an entry in `endpoints` or its `role` | The role changes in place. The endpoint is made again, with a new address |
| `iam_users`, `secrets`, `security_group_ids`, `pool`, `idle_client_timeout_seconds`, `tags` | In place |
| `encryption`, `kms_key_arn`, `logs.retention_days` | In place |
| `pool.init_query`, `pool.ignore_set_statements` removed | **AWS keeps the old value**, see [Remove a pool setting](#remove-a-pool-setting) |

To change the subnets without an outage, add a second call with another `name`, move the apps to its `endpoint`, and then remove the first call.

#### Move from 3.1.0

A proxy has no data, so nothing can be lost. The proxy itself keeps its address in the state, and stays when its name stays the same.

| 3.1.0 | Now |
| --- | --- |
| `engine_family = "POSTGRESQL"` | `engine = "postgres"`, or `aurora-postgresql` for a cluster |
| No `name`: the proxy is called `<application>-<environment>` | Any `name`, and `proxy_name = "<application>-<environment>"` |
| `vpc_subnet_ids` | `subnet_ids`, with the same subnets |
| `vpc_id`, `allowed_cidr_blocks` | Your own groups in `security_group_ids`, with `network/security-group`. The old module made groups; the new one makes none |
| `auth_blocks`, `kms_key_arn` | `secrets`: user to `{ arn, kms_key_arn, iam_login }`. `iam_login` is now true by default: set it to false for apps with a password |
| `default_auth_scheme = "IAM_AUTH"` | `iam_users` and `target.resource_id` |
| `db_instance_identifier` | `target = { type = "instance", id = "..." }` |
| `connection_pool_config` | `pool` |
| `endpoint_network_type`, `target_connection_network_type` | `network_type` |
| `endpoints[*].vpc_subnet_ids` | `endpoints[*].subnet_ids` with `security_group_ids` |
| `debug_logging` | See [What this module cannot set](#what-this-module-cannot-set) |
| `kms_key_arn` for the secret | Moved into `secrets`. The input `kms_key_arn` is now for the log group |

1. Add your security groups first, so that the apps and the database accept them.
2. AWS already made the log group. Import it before the first apply:

```hcl
import {
  to = module.orders_proxy.module.log_group.aws_cloudwatch_log_group.this
  id = "/aws/rds/proxy/shop-prod-orders"
}
```

3. Look at the plan: `aws_db_proxy.this` must be changed and not replaced. The old role and groups are deleted, and a role with a new name is made.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_db_proxy` | `name` | `application`, `environment`, `name`, or `proxy_name` |
| | `engine_family` | `engine` |
| | `role_arn` | The role of the module, or `role` |
| | `default_auth_scheme` | `IAM_AUTH` with `iam_users`, else `NONE` |
| | `auth`: `secret_arn`, `iam_auth` | `secrets` |
| | `auth`: `auth_scheme`, `description`, `client_password_auth_type` | Fixed by the module |
| | `auth`: `username` | Not used: AWS takes the user from the secret |
| | `require_tls` | Always true |
| | `debug_logging` | Always false, see [What this module cannot set](#what-this-module-cannot-set) |
| | `idle_client_timeout` | `idle_client_timeout_seconds` |
| | `vpc_subnet_ids`, `vpc_security_group_ids` | `subnet_ids`, `security_group_ids` |
| | `endpoint_network_type`, `target_connection_network_type` | `network_type` |
| | `tags` | `tags` plus the governance tags |
| `aws_db_proxy_default_target_group` | `connection_pool_config` | `pool` |
| `aws_db_proxy_target` | `db_instance_identifier`, `db_cluster_identifier` | `target` |
| | `target_group_name` | Always `default`, AWS has only this one |
| `aws_db_proxy_endpoint` | `db_proxy_endpoint_name` | `<proxy name>-<label>` |
| | `target_role`, `vpc_subnet_ids`, `vpc_security_group_ids` | `endpoints` |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and its waiting times |

#### Not covered

| Left out | Reason |
| --- | --- |
| Oracle, Db2, RDS Custom, SQL Server 2025 | AWS has no RDS Proxy for them |
| IAM and password for the same user (`IAMAuth = ENABLED`, only SQL Server) | Rare. Each user has one way to log in |
| RDS Multi-AZ DB cluster (three nodes) | Not in this repository |
| Older password logins: `POSTGRES_MD5`, and `MYSQL_NATIVE_PASSWORD` for MySQL | Weak, and MySQL has removed the second one |
| Connections without TLS | Tokens and passwords would be readable |
| `*` in `iam_users` | The role would get every user of the database, also the main one |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Activate enhanced logging (`DebugLogging`) | `aws rds modify-db-proxy --db-proxy-name <name> --debug-logging`. The provider has it, but **AWS turns it off after 24 hours**, and Terraform would turn it on again and again. The next apply turns it off | Only to find an error. The log then has the text of the SQL statements, with the values in them |
| IP version of an entry in `endpoints` (`EndpointNetworkType`) | The provider has no argument. `aws rds create-db-proxy-endpoint --endpoint-network-type` | IPv4 |

#### What Terraform does not show

- If the proxy can log in: `aws rds describe-db-proxy-targets --db-proxy-name <name>`, field `TargetHealth`.
- The users in the database and the values of the secrets.
- The user `rdsproxyadmin`, which AWS makes in your database. Never change or delete it.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The proxy cannot log in | `TargetHealth` says `AUTH_FAILURE`, alarm `connect_failures` | Compare the secret with the user, or look if the database has IAM login turned on |
| "This RDS proxy has no credentials for the role" | Error in the app | The user is missing in `secrets` and `iam_users` |
| The app cannot connect | Timeout | Port 3306 or 5432 in both security groups. The proxy is never reachable from the internet |
| "This RDS Proxy requires TLS connections" | Error in the app | Turn on TLS in the client |
| Not enough free addresses in the subnets | Alert `no_addresses`, slow queries | At least 10 free addresses, for a large instance up to 110, and 3 for each endpoint: [table of AWS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-network-prereqs.html) |
| The proxy stays in `insufficient-resource-limits` | The apply waits, then fails | The VPC has too many interface endpoints. Raise the quota, and make the proxy again |
| `ResourceAlreadyExistsException` for the log group | The apply fails | A proxy with this name existed before. Import the group, as in [Move from 3.1.0](#move-from-310) |
| Logins of `iam_users` fail after a blue/green update of the database | `TargetHealth`, alarm `connect_failures` | The new database has another `resource_id`. Apply once more, so that the role names it |
| "Timed-out waiting to acquire database connection" | Error in the app | Raise `pool.max_connections_percent`, or look for pinned sessions |
| A `read_only` endpoint without a reader | Errors at once | Add a reader to the cluster |
| `pool.init_query` or `pool.ignore_set_statements` was removed, but still works | A warning in the apply, and the plan shows the change again and again | See [Remove a pool setting](#remove-a-pool-setting) |
| The database was replaced by one with the same name | Alert `target_removed`, no connection | Apply once more. AWS removed the old one from the proxy, and the next plan adds the new one |
| The `postgres` database was deleted | No connection at all | AWS needs it: `CREATE DATABASE postgres;` and `GRANT CONNECT ON DATABASE postgres TO rdsproxyadmin;` |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Proxies in an account | 20 | Yes |
| Secrets in a proxy | 200 | No |
| More endpoints in a proxy | 20 | No |
| Databases behind a proxy | 1 | No |
| Longest connection of a client | 24 hours | No |
| Rights in the role of the module | 10,240 characters. The apply fails above it | No. Use an own `role` |

See [quotas and limits](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html#rds-proxy.limitations).

### Security & Compliance Guardrails

- **TLS cannot be off**, from the app to the proxy. AWS says that the proxy uses the same setting for its connection to the database.
- **Only these secrets, these keys and these users.** No `*` in any policy. The key can be used only through Secrets Manager.
- The trust of the role has no `aws:SourceAccount` condition, because AWS says that RDS Proxy supports no such condition.
- **IAM login is on by default** for every user. A password works only with `iam_login = false`.
- The scanner `trivy` has no skipped finding in the module. The helper of the sandbox test skips three, with the reasons in its README.
- **No secret is read, made or stored** by this module, and the log never has SQL text unless somebody turns that on by hand.

#### Encryption

- The proxy stores no data. `encryption` and `kms_key_arn` are only for its log group.
- The key policy must allow CloudWatch Logs, as in the complete example: principal `logs.<Region>.amazonaws.com`, limited with
  `kms:EncryptionContext:aws:logs:arn` to `/aws/rds/proxy/...`.
- **Write the name of the log group in the key policy, not an output of this module.** Otherwise the key waits for the proxy and the proxy for the
  key.
- A secret with a KMS key of yours needs `kms_key_arn` in `secrets`. Its key policy must let IAM policies of the account decide, as `security/kms`
  does. A secret with the key of AWS needs nothing.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for a proxy. It has no data |
| Backup and recovery | Not needed: no data. Protect the database |
| KMS encryption | The log group, with your key by default |
| Encryption in transit | Always TLS |
| Logs | The proxy always writes a log. The module always makes the group first, with your key and 3 days |
| Alarms and alerts | `alarms` and `alerts`, off by default |
| IAM | One role with only the named secrets, keys and users. `managed_policy_arns`, `permissions_boundary_arn` or an own `role` |
| Public access | Never. AWS has no public address for a proxy |
| High availability | AWS runs the default endpoint in two zones, and an entry in `endpoints` in all zones of its subnets. At least two subnets are needed |
| Secrets | Only ARNs. Never read, never in the state |
| Cost | A price for each hour, also without traffic, by the size of the database |

#### Alarms

Off by default. `create = true` turns on every alarm with a default.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `availability` | `AvailabilityPercentage`, without the readers | **Less** than this percent for 5 minutes | 99 |
| `connections` | `DatabaseConnections` of `MaxDatabaseConnectionsAllowed` | More than this percent for 5 minutes | 90 |
| `connect_failures` | `DatabaseConnectionsSetupFailed` | More failed logins of the proxy in 5 minutes, twice in a row | 0 |
| `login_failures` | `ClientConnectionsSetupFailedAuth` | More failed logins of clients in 5 minutes, twice in a row | 10 |
| `borrow_latency` | `DatabaseConnectionsBorrowLatency` | A query waits longer for a connection, in milliseconds, for 5 minutes | Only with a threshold |
| `client_connections` | `ClientConnections` | More clients for 5 minutes | Only with a threshold |
| `pinned` | `DatabaseConnectionsCurrentlySessionPinned` of `MaxDatabaseConnectionsAllowed` | More than this percent for 5 minutes | Only with a threshold |

- The thresholds are our choice, AWS gives no number.
- `availability` uses a query over all roles except `READ_ONLY`, because AWS writes the name of the other role in two ways. **Check once that it shows data.** AWS allows 200 alarms with
  a query in a Region.
- **Aurora with readers:** `connections` and `pinned` add the connections of all instances. A full writer alone does not reach 90 percent: with one writer and two readers of the same size it is
  33 percent. Set `borrow_latency` too, or a lower threshold.

#### Alerts

Events of RDS on the `default` bus of EventBridge. They need no CloudTrail.

| Event | RDS event | Means |
| --- | --- | --- |
| `no_addresses` | 0243 | The proxy cannot grow, because the subnets have no free addresses |
| `throttled` | 0275 | Too many new clients at the same time |
| `target_removed` | 0214, 0215 | Somebody deleted the instance or cluster behind the proxy |
| `deleted` | 0205, 0208 | The proxy or an endpoint was deleted |
| `changed` | 0204, 0207, 0213 | The proxy or an endpoint was changed, or an instance was added. Not in the default |

- The rule matches only events of this proxy: by its ARN, its name and the names of its endpoints. The AWS example has the name in the ARN, but the real
  ARN has the ID, so the rule takes both.
- The topic and its key must allow `events.amazonaws.com`, as in the complete example.

#### Sandbox test

- Needs `us-east-1` with the zones `a` and `b`. If `us-east-1a` is `use1-az3` in your account, change the zones.
- It creates a VPC, a secret and an Aurora PostgreSQL cluster with two small serverless instances, then a proxy with IAM login and a reader endpoint, changes
  it to the secret and goes back. Then it does the same with a small instance of MariaDB and of SQL Server Express, first with a password and then with IAM. It takes about 90 minutes and
  costs money while it runs.
- It checks that AWS accepts the role, the login settings, the pool, the endpoint and the alarms. **It does not log in**, because that needs a client in the
  VPC. The proxy cannot log in either: the test makes no user for IAM.
- Nothing stays behind, except perhaps the log group, when the proxy writes a last line while it is deleted.

#### AWS references

- [RDS Proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html), for [Aurora](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy.html), [IAM setup](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-iam-setup.html), [move to IAM all the way](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy-iam-migration.html)
- [Endpoints](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy-endpoints.html), [global databases](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy-gdb.html), [configuration](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy-best-practices.configuration.html)
- [Engines and versions](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.RDS_Fea_Regions_DB-eng.Feature.RDSProxy.html), [limits of each engine](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html#rds-proxy.limitations), [port for SQL Server](https://aws.amazon.com/blogs/database/scale-modern-serverless-applications-with-amazon-rds-proxy-for-sql-server/)
- [Metrics](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy.monitoring.html), [events](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy.events.html), [name of the log group](https://aws.amazon.com/blogs/database/improve-rds-proxy-multiplexing-for-postgresql-part-2-diagnose-and-monitor/), [troubleshooting](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/rds-proxy.troubleshooting.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 RDS Proxy was in none of the AWS
lists of retired services, and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine             = "postgres"
  target             = { type = "instance", id = "shop-dev-orders", resource_id = "db-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
  iam_users          = ["orders_app"]
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
```

### Complete Production Example

1. `orders_proxy` uses every input except `role`, for an Aurora PostgreSQL cluster. The app logs in with IAM all the way, `reports` with IAM and a secret,
   and `batch` with a password.
2. The reports are in another VPC and get their own endpoint, which only reads.
3. `orders_app_role` is the app. It may log in as `orders_app` and as nobody else.
4. `products_proxy` is the small one: a MySQL instance, a role that you made yourself, and no KMS key.
5. `billing_proxy` is for SQL Server. The app logs in with IAM, the proxy with the secret.

Before you apply it, the three databases, the policies `company-baseline` and `company-boundary`, the role `products-proxy`, the secrets of the batch job
and of the products and billing apps, and the security groups for MySQL and SQL Server must exist. After it, store the user name and password in the new secret `orders-reports-user`. All IDs are placeholders.

These cannot be combined: `role` with `managed_policy_arns` or `permissions_boundary_arn`, `endpoints` with an RDS instance, `engine` of Aurora with `type = "instance"`, `pool.ignore_set_statements`
with PostgreSQL and SQL Server, `iam_users` with SQL Server, `kms_key_arn` with `encryption = "aws_key"`, `target.resource_id` with `role`.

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
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-proxy-alerts"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app      = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
  }
}

module "reports_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"
  subnets     = { app = { type = "isolated", cidr_blocks = { us-east-1a = "10.30.16.0/20", us-east-1b = "10.30.32.0/20" } } }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id
  egress      = { proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 } }
}

module "proxy_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"
  description = "Proxy of the orders database"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_security_group.id, from_port = 5432 } }
  egress      = { database = { security_group_id = module.database_security_group.id, from_port = 5432 } }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Orders database"
  vpc_id      = module.vpc.id
  ingress     = { proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 } }
}

module "reports_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports-proxy"
  description = "Endpoint of the orders proxy in the VPC of the reports"
  vpc_id      = module.reports_vpc.id
  ingress     = { app = { cidr_ipv4 = "10.30.0.0/16", from_port = 5432 } }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]

      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/proxy/shop-prod-*"] },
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

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "proxy-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "reports_secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-reports-user"
  kms_key_arn = module.kms.arn
}

module "orders_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-and-customers"
  proxy_name  = "shop-prod-orders"
  tags        = { Team = "orders" }
  engine      = "aurora-postgresql"
  target      = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
  iam_users   = ["orders_app"]

  secrets = {
    reports = { arn = module.reports_secret.arn, kms_key_arn = module.kms.arn }
    batch   = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-orders-batch-user-AbCdEf", iam_login = false }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  subnet_ids               = module.vpc.subnet_ids["database"]
  security_group_ids       = [module.proxy_security_group.id]
  network_type             = { endpoint = "ipv4", database = "ipv4" }

  endpoints = {
    reader = {}
    reports = {
      role               = "read_only"
      subnet_ids         = module.reports_vpc.subnet_ids["app"]
      security_group_ids = [module.reports_security_group.id]
    }
  }

  pool = {
    max_connections_percent      = 90
    max_idle_connections_percent = 30
    borrow_timeout_seconds       = 30
    init_query                   = "SET statement_timeout = '30s'"
    ignore_set_statements        = false
  }

  idle_client_timeout_seconds = 900
  logs                        = { retention_days = 7 }
  encryption                  = "customer_key"
  kms_key_arn                 = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["login_failures"]
    thresholds    = { connections = 80, borrow_latency = 500, client_connections = 5000, pinned = 50 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "no_addresses", "target_removed", "throttled"]
      enabled       = true
    }
  }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]
  inline_policies     = { log-in = { json = module.orders_proxy.user_connect_policy_json["orders_app"] } }
}

module "products_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "products"
  engine             = "mysql"
  target             = { type = "instance", id = "shop-prod-products" }
  secrets            = { products_app = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-products-user-AbCdEf" } }
  role               = { arn = "arn:aws:iam::${local.account_id}:role/products-proxy" }
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = ["sg-0a1b2c3d4e5f60009"]
  pool               = { ignore_set_statements = true }
  encryption         = "aws_key"
}

module "billing_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "billing"
  engine             = "sqlserver"
  target             = { type = "instance", id = "shop-prod-billing" }
  secrets            = { billing_app = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-billing-user-AbCdEf" } }
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = ["sg-0a1b2c3d4e5f60010"]
  encryption         = "aws_key"
}

output "orders_endpoint" {
  description = "Host name of the proxy for the orders app."
  value       = module.orders_proxy.endpoint
}

output "orders_reader_endpoint" {
  description = "Host name that reads from the readers of the cluster."
  value       = module.orders_proxy.endpoints["reader"]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name. Lowercase letters, digits and `-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. | `string` | `**Required**` | Yes |
| `engine` | `mysql`, `mariadb`, `postgres`, `sqlserver` (also with its edition), `aurora-mysql` or `aurora-postgresql`, see [Engines](#engines). | `string` | `**Required**` | Yes |
| `target` | The database: `{ type, id, resource_id }`. `type` is `instance` or `cluster`. `resource_id` is needed with `iam_users`, not with an own `role`. | `object({...})` | `**Required**` | Yes |
| `subnet_ids` | At least two private subnets in the VPC of the database. A change makes a new proxy. | `list(string)` | `**Required**` | Yes |
| `security_group_ids` | Your security groups, 1 to 5. | `list(string)` | `**Required**` | Yes |
| `iam_users` | Database users that log in with IAM all the way. Not with SQL Server. At least one user here or in `secrets`. | `set(string)` | `[]` | No |
| `secrets` | Database user to `{ arn, kms_key_arn, iam_login }`. `iam_login` is `true` by default. | `map(object({...}))` | `{}` | No |
| `kms_key_arn` | Your KMS key for the log group. Needed by default, see `encryption`. | `string` | `null` | No |
| `encryption` | Log group: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `logs` | `{ retention_days }` of the log group. | `object({...})` | `{ retention_days = 3 }` | No |
| `proxy_name` | Own name, at most 63 characters. | `string` | `null` | No |
| `endpoints` | More addresses for Aurora: label to `{ role, subnet_ids, security_group_ids }`. `role` is `read_only` (default) or `read_write`. | `map(object({...}))` | `{}` | No |
| `pool` | `{ max_connections_percent = null, max_idle_connections_percent = null, borrow_timeout_seconds = 120, init_query = null, ignore_set_statements = false }`. `null` is 100, for SQL Server 10. Idle: `null` is half. | `object({...})` | `{}` | No |
| `idle_client_timeout_seconds` | Closes a silent client after 60 to 28800 seconds. | `number` | `1800` | No |
| `network_type` | `{ endpoint, database }`: `ipv4`, `ipv6`, and `dual` for the endpoint. A change makes a new proxy. | `object({...})` | `{ endpoint = "ipv4", database = "ipv4" }` | No |
| `role` | Your own role, as `{ arn }`. | `object({ arn = string })` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for the role of the module. | `string` | `null` | No |
| `alarms` | `{ create, sns_topic_arn, disabled, thresholds }`, see [Alarms](#alarms). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled }`, see [Alerts](#alerts). | `map(object({...}))` | `{}` | No |
| `tags` | Additional tags, at most 46. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the proxy. | No |
| `arn` | ARN of the proxy. | No |
| `resource_id` | ID that starts with `prx-`, for `rds-db:connect` in a policy of yours. | No |
| `endpoint` | Host name for reading and writing. For the environment variables of `compute/lambda` or `compute/ecs`. | No |
| `endpoints` | Label to host name of each entry in `endpoints`. | No |
| `port` | 3306, 5432 or 1433. For the rules in `network/security-group`. | No |
| `role_arn` | Role of the proxy. For `reader_arns` of `security/secrets-manager`. | No |
| `connect_policy_json` | IAM policy to log in as any IAM user of the proxy. For `inline_policies` of `security/iam/role`. `null` when no user logs in with IAM. | No |
| `user_connect_policy_json` | Database user to an IAM policy for this user only. For `inline_policies` of `security/iam/role`. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
