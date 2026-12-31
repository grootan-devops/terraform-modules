# Database modules

Databases and caches. They belong to the layer `data`, each environment has its own, and only the security group of the app may connect.

| Module | Service | What it does |
| --- | --- | --- |
| [`rds/instance`](rds/instance/README.md) | RDS | One PostgreSQL, MySQL, MariaDB, Oracle, SQL Server or Db2 database, with replicas, copies in another Region, IAM login or Active Directory, and Redshift feeds |
| [`rds/aurora`](rds/aurora/README.md) | Aurora | A PostgreSQL or MySQL cluster that grows and shrinks with the load, or with fixed instances. Also over several Regions, with a proxy, restore, clones, and Limitless for very many writes |
| [`rds/proxy`](rds/proxy/README.md) | RDS Proxy | Shares a few database connections between many apps, for Aurora and RDS (not Oracle and Db2), login with IAM or a secret. You pay for it also without traffic |
| [`dsql`](dsql/README.md) | Aurora DSQL | Serverless SQL database for PostgreSQL apps, in one Region or in two that both write, closed for the internet by default |
| [`dynamodb`](dynamodb/README.md) | DynamoDB | One key-value table with indexes, copies in other Regions, streams, access for other accounts, and filling from S3 or a backup |
| [`dax`](dax/README.md) | DynamoDB Accelerator | A cache in front of DynamoDB tables, for very fast reads. You pay for each node, also without traffic |
| [`elasticache`](elasticache/README.md) | ElastiCache | A cache with Valkey, Redis OSS or Memcached: it grows by itself (`serverless`), or has nodes that you choose (`cluster`), also over several Regions |
| [`memorydb`](memorydb/README.md) | MemoryDB | A durable database in memory with Valkey or Redis OSS, in one Region or several. You pay for each node, also without traffic |
| [`documentdb`](documentdb/README.md) | DocumentDB | Documents for MongoDB clients, serverless or with fixed instances, with restore, clones and copies in other Regions. You pay for each instance, also without traffic |
| [`neptune`](neptune/README.md) | Neptune | A graph database, serverless or with fixed instances, with IAM login, auto scaling and copies in other Regions. Also private access, policies and alarms for graphs of Neptune Analytics |
| [`keyspaces`](keyspaces/README.md) | Keyspaces | A keyspace with its tables for Apache Cassandra clients, with scaling and copies in other Regions |

## Which one for SQL

Take `rds/aurora` with PostgreSQL: it grows and shrinks, pauses when nobody uses it, and survives the loss of a zone with a second copy. Take
`rds/instance` for MariaDB, Oracle, SQL Server or Db2, or for a small load that never pauses. Take `dsql` for an app that can live without
some features of PostgreSQL and wants no servers, sizes or networks at all.

A project with an app and Aurora, wired from start to end: [`blueprints/web-app`](../../../blueprints/web-app/README.md).

## How they fit together

```mermaid
flowchart LR
  vpc[network/vpc] -->|subnet_ids: isolated| db[This group]
  sg[network/security-group] -->|id| db
  kms[security/kms] -->|arn| db
  secret[security/secrets-manager] -->|arn| db
  db -->|connect_policy_json, reader_policy_json, writer_policy_json| app[compute/*]
  db -->|endpoint, port| app
  db -->|alarms, alerts| sns[integration/sns]
  backup[storage/backup] -->|plan_ids, role_arn| db
```

**Order:** network, key, secret with its value, database, then the app. `dynamodb`, `dsql` and `keyspaces` need no network and no secret.

**The app logs in with IAM** wherever the database can do it. `connect_policy_json` is the right for it, and no password goes to the app.

## What differs between environments

Size, number of copies, days of backups, protection against deletion, and alarms. Version, settings, encryption and login are the same. Only
`rds/aurora` with `min_capacity = 0`, `dynamodb`, `dsql` and `keyspaces` cost almost nothing while nobody works.
