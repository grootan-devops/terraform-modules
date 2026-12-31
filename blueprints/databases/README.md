# Databases blueprint

Private databases and a search in one network. A platform team offers them, and a project picks the ones it needs. Encryption with your own
keys, TLS, logs, private networks and least rights are always on. You choose only which ones, and the size.

```mermaid
flowchart LR
  apps(["your apps, with the group apps"])
  subgraph network[network layer]
    vpc["network/vpc"] --- groups["network/security-group: apps, and one for each database"]
    endpoints["network/vpc-endpoint"]
    topic["integration/sns: alarms"]
  end
  subgraph secrets[secrets layer]
    users["secrets-manager: main users"]
  end
  subgraph servers[servers layer]
    proxy["database/rds/proxy"] --> postgres["database/rds/instance"]
    documents["database/documentdb"]
    graphs["database/neptune"]
    memory["database/memorydb"]
  end
  subgraph tables[tables layer]
    dax["database/dax"] --> items["database/dynamodb"]
    wide["database/keyspaces"]
  end
  subgraph searching[search layer]
    search["analytics/opensearch/domain"]
  end
  users --> postgres & documents
  apps -->|IAM login| proxy & documents & graphs & memory & dax & search
  apps --> endpoints --> wide
```

Each layer has its own KMS key and its own state.

## Which one?

Name in `uses` of `project.hcl` what your projects need. All are on at first. **Take out what nobody needs before the first apply: almost all of them cost money by the hour, also when nobody uses them.**

| Word | Your data | Not for | You pay while idle |
| --- | --- | --- | --- |
| `postgres` | Orders, customers, invoices: tables that belong together, with SQL | More writes than one server can take | Each server by the hour, and the disk |
| `postgres-proxy` | Many short connections to `postgres`, such as from Lambda | A few apps that keep their connections open | The proxy by the hour |
| `documents` | JSON with many shapes, and apps with MongoDB drivers | Sums over many kinds of documents | Each copy by the hour, and the storage |
| `graph` | Who knows whom, what belongs to what: questions over many steps | Simple lists | Each copy by the hour, and the storage |
| `memory` | Sessions, baskets, scores: answers in less than a millisecond, and nothing may get lost | Data that is bigger than the memory. Only a cache? Then [`database/elasticache`](../../modules/aws/database/elasticache/README.md) | Each node by the hour |
| `items` | Single items by their key, in any number. Its cache is for items that are read again and again | Questions that you do not know yet | Each node of the cache by the hour. The table itself: only storage |
| `wide-tables` | Very many rows in the order of time, such as from devices, and apps with Cassandra drivers | Joins | The private endpoint by the hour. The tables: only storage |
| `search` | Texts that people search, and logs | The only copy of your data | Each server by the hour, and its disk |

- `postgres-proxy` needs `postgres`.
- **Load that comes and goes?** [`database/rds/aurora`](../../modules/aws/database/rds/aurora/README.md) pauses when nobody is connected, and
  [`analytics/opensearch/serverless`](../../modules/aws/analytics/opensearch/serverless/README.md) has no servers to choose.
- **A word that you take out later deletes the database.** With `protect = true` AWS refuses that for `postgres`, `documents`, `graph` and `items`, but **not** for
  `memory`, `wide-tables` and `search`. The data stays then, and the servers of `documents` and `graph` may already be gone: write the word back and apply.

## Start

You need an AWS account with a CloudTrail trail, or the alerts about changes of `memory`, `wide-tables` and the secrets do not come. The blueprint [`account`](../account/README.md) makes one.

1. Make the project with [`new.py`](../new.py), and set the values that it lists. `search_admin_arns` are the roles of the people who give rights in the search.
2. Set `uses`, `items_keys` and `wide_tables` in `project.hcl`.
3. `cd envs/dev/network && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. With `alarm_email`, click the link in the mail.
4. `cd ../secrets && terragrunt apply`, then store the passwords. **`postgres` and `documents` need them first:**

   ```bash
   aws secretsmanager put-secret-value --secret-id <main_user_secret_arns.postgres> --secret-string file://postgres.json
   aws secretsmanager put-secret-value --secret-id <main_user_secret_arns.documents> --secret-string file://documents.json
   rm postgres.json documents.json
   ```

   Each file is `{"username": "dbadmin", "password": "..."}`. A password has 8 to 100 characters, without spaces, `/`, `"` and `@`.
5. `cd ../servers && terragrunt apply`, and the same in `tables`.
6. Only for `search`: a private domain needs a role of AWS, once for each account. Then `cd ../search && terragrunt apply`.

   ```bash
   aws iam create-service-linked-role --aws-service-name opensearchservice.amazonaws.com
   ```

A layer that has none of your words needs no apply: `servers`, `tables` and `search` do not need each other.

## Let an app in

The app runs in `app_subnet_ids`, with the security group `apps_security_group_id`. Both are outputs of the network layer. **This group reaches every
database here, so the login decides.** Give the role of the app only the policy of the database that it uses:

| Word | Address | Policy for the role of the app | Once, by hand |
| --- | --- | --- | --- |
| `postgres` | `postgres.endpoint`, database and user `app` | `postgres.connect_policy_json` | The user, see below |
| `postgres-proxy` | `postgres_proxy.endpoint` | `postgres_proxy.connect_policy_json` | The same user |
| `documents` | `documents.url` | None: the user is the role itself | The user, see below |
| `graph` | `graph.endpoint` | `graph.writer_policy_json` or `graph.reader_policy_json` | Nothing |
| `memory` | `memory.endpoint`, user `memory.user` | `memory.connect_policy_json` | Nothing. The user `app` has only keys that start with `app:` |
| `items` | `items.cache_endpoint`, with the DAX client | `items.cache_reader_policy_json`, and `items.cache_writer_policy_json` to write | Nothing |
| `wide-tables` | `cassandra.<region>.amazonaws.com:9142`, with the SigV4 plugin | `wide_tables.writer_policy_json` or `wide_tables.reader_policy_json`, and `ec2:DescribeNetworkInterfaces` and `ec2:DescribeVpcEndpoints` | Nothing |
| `search` | `https://<search.endpoint>` | `search.writer_policy_json` or `search.reader_policy_json` | The rights inside, see below |

All connections use TLS, and nobody gets in without it.

**The users of `postgres` and `documents`.** Do this inside the network, with the group `apps`, such as in AWS CloudShell with a VPC environment, which has `psql`. Log in to the database `app` as `dbadmin`:

```sql
CREATE USER app;
GRANT rds_iam TO app;
GRANT ALL ON SCHEMA public TO app;
```

For `documents` you need `mongosh` and the file [`global-bundle.pem`](https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem) with the certificates of AWS, such as in a container of your own.
The app needs this file too:

```javascript
use $external
db.createUser({ user: "<ARN of the role of the app>", mechanisms: ["MONGODB-AWS"], roles: [{ role: "readWrite", db: "app" }] })
```

**The rights in `search`.** Somebody of `search_admin_arns` takes the role `search.admin_role_arn`, and maps the role of the app to a role of OpenSearch, with a signed request
from inside the network. Until then the app gets 403. How: [who gets in](../../modules/aws/analytics/opensearch/domain/README.md#who-gets-in).

**A second app** gets a role and users of its own: one more name in `iam_users` of `postgres` and of the proxy, and one more entry in `users` of `memory`, with its own keys. `items` and `graph` have no rights
for a part of the data: apps that must not see each other need a table and a cache, or a graph, of their own.

## No way to the internet

The network has no internet gateway and no NAT. Apps reach S3, and DynamoDB with `items`, without a charge. Every other AWS service needs a word in `private_endpoints` of
`project.hcl`, such as `ecr.api` and `ecr.dkr` for containers. Each one costs by the hour in each zone. Do your apps call partners? Then add a tier `public`, `nat` and a rule in
the group `apps`, as [`web-app`](../web-app/README.md) has them. The databases stay isolated.

**Apps in another network** need a connection, such as [`network/transit-gateway/hub`](../../modules/aws/network/transit-gateway/hub/README.md), and a rule with their range in the group of the database.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is the number of zones, how far each database may grow, its disk, how long logs and backups stay, alarms, and
`protect` (only dev can be destroyed).

**The same everywhere:** encryption with your keys, TLS, IAM login, security groups, isolated subnets, logs of the databases, audit logs and flow logs. **Point-in-time recovery is on everywhere**
for `postgres`, `documents`, `graph`, `items` and `wide-tables`; dev only keeps fewer days, except `wide-tables`, where it is always 35.

- **The cache of `items` is encrypted with a key of AWS.** DAX takes no other. The table behind it has your key.
- `documents` stays at version 5.0.0, because there the login with a role is sure to work. The pages of AWS do not agree about 8.0.
- The slow logs and the audit log of `search` stay empty until the admin also turns them on inside OpenSearch.
- `application` has at most 8 letters with the environment `preprod`, 11 with `prod`: AWS allows 20 characters for the name of the cache. Without `items` it can be longer.
- **In `us-east-1`** the proxy and `memory` do not run in the zone `use1-az3`, and its letter differs in every account. Take other letters in `zones`.

## High availability and speed

Every environment, also prod, runs one small server or node of each: when it or its zone fails, that database is down until AWS has a new one.
Backups and point-in-time recovery stay as they are. Turn on only what somebody asks for, all of it costs more. Set it in `env.hcl`, if not said else.

| prod lacks by default | Turn it on |
| --- | --- |
| A second PostgreSQL server that takes over | `postgres.standby = true` |
| A faster PostgreSQL | `postgres.instance_class`, such as `db.r8g.large` |
| A second instance of `documents` and `graph` | `copies = 2` |
| Answers without a slow start after quiet times | A higher `min_capacity` of `documents` and `graph` |
| Replicas of `memory` | `memory.replicas = 1` or 2, and a `node_type` such as `db.r7g.large` |
| A cache of `items` that survives a failed node | `items_cache.nodes = 3`, and a `node_type` such as `dax.r7i.large` |
| A search that lives without a zone | `search.zones = 3`, `own_leader = true`, `standby = true`, and a `node_type` such as `r7g.large.search` |
| Private endpoints in more than one zone | `network.endpoint_zones = 2` or 3 |

## To save money in dev

Take fewer words, or destroy the layers `servers`, `tables` and `search` when nobody works. In dev this **deletes the data**, without a last snapshot.

## What is not here

- Apps, and their roles: they are in the projects that use the databases.
- Services of the whole account, such as GuardDuty and CloudTrail: the blueprint [`account`](../account/README.md).
- Backups in another account: [`storage/backup`](../../modules/aws/storage/backup/README.md). In another Region: `backup_copy` of `postgres`, and `global` of `documents`, `graph` and `memory`.

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
