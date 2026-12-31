# Web app blueprint

A web app or API in containers, with a PostgreSQL database and a bucket for files. HTTPS, a web firewall, encryption with your own keys,
private networks and least rights are always on. You choose only the size.

```mermaid
flowchart LR
  user((User)) -->|HTTPS| waf
  subgraph app[app layer]
    waf["network/waf"] --> lb["network/load-balancer"] --> ecs["compute/ecs"]
    cert["security/acm"] --> lb
    dns["network/route53/zone"] --> lb
    logs["storage/s3/standard: access logs"]
  end
  subgraph data[data layer]
    db["database/rds/aurora"]
    files["storage/s3/standard: uploads"]
  end
  subgraph secrets[secrets layer]
    password["secrets-manager: main user"]
    settings["secrets-manager: app settings"]
  end
  subgraph network[network layer]
    vpc["network/vpc"] --- groups["network/security-group x3"]
    topic["integration/sns: alarms"]
  end
  lb --> logs
  ecs -->|IAM login| db
  ecs --> files
  settings --> ecs
  password --> db
```

Each layer has its own KMS key and its own state.

## Start

You need: an AWS account with a hosted zone in Route 53, and an image in ECR. The blueprint
[`account`](../account/README.md) makes the last two.

1. Make the project with [`new.py`](../new.py), and set the values that it lists.
2. `cd envs/dev/network && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. With `alarm_email`, click the link in the mail.
3. `cd ../secrets && terragrunt apply`, then store both values. **The database needs its password first:**

   ```bash
   aws secretsmanager put-secret-value --secret-id <database_password_secret_arn> --secret-string file://password.json
   aws secretsmanager put-secret-value --secret-id <app_settings_secret_arn> --secret-string file://settings.json
   rm password.json settings.json
   ```

   `password.json` is `{"username": "dbadmin", "password": "..."}`. The password has 8 to 41 characters, without spaces, `/`, `"` and `@`.
4. `cd ../data && terragrunt apply`. Then make the user of the app. The database has no way in from outside, so this goes over HTTPS with
   your own AWS rights:

   ```bash
   for sql in "CREATE USER app" "GRANT rds_iam TO app" "GRANT ALL ON SCHEMA public TO app"; do
     aws rds-data execute-statement --database app --sql "$sql" \
       --resource-arn <database_arn> --secret-arn <database_password_secret_arn>
   done
   ```

5. `cd ../app && terragrunt apply`. The output `url` is your app.

Later: a new version is a new `image`, and `terragrunt apply` in `app` only.

## What the app gets

| Variable | Value |
| --- | --- |
| `DATABASE_HOST`, `DATABASE_PORT`, `DATABASE_NAME`, `DATABASE_USER` | Where the database is. The password is a token of 15 minutes from `rds generate-db-auth-token`, with TLS |
| `UPLOADS_BUCKET` | Name of the bucket. The role may read, write and delete there |
| `APP_SETTINGS` | Your settings as JSON, from the secret |

It must listen to `app_port` and answer 200 on `health_path`, both in `project.hcl`: 8080 and `/health` at first. Only `/tmp` can be written. `APP_SETTINGS` must have a value before the first
start: with an empty secret no copy starts.

Three things in `project.hcl` and `env.hcl` that belong to your code:

- **`architecture`** is the processor of the image, `arm64` at first: `docker build --platform linux/arm64`. With another one every copy stops with `exec format error`.
- **`upload_paths`** are the only paths that take files, or JSON above 8 KB, `/upload` at first. The firewall answers 403 everywhere else. For big
  files let the browser send them directly to S3 with a presigned URL: then they do not pass the app at all.
- **`zones` in `us-east-1`:** containers on `arm64` do not run in the zone `use1-az3`, and its letter differs in every account. The plan stops when you took it. Then take another letter.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl),
[prod](envs/prod/env.hcl). That is the number of zones, how far the database and the app may grow, Spot, how long logs
and backups stay, alarms, and `protect` (only dev can be destroyed).

**The same everywhere:** the web firewall and its rules, HTTPS and its TLS policy, encryption with your keys, security groups, private and
isolated subnets, IAM login, roles, flow logs, access logs and versions of files.

## What costs money while nobody uses it

The load balancer, the web firewall, one NAT gateway, one copy of the app, the keys and the secrets. The database pauses when
nobody is connected and its `min_capacity` is 0: **an app that keeps a connection open keeps it awake.** Let the pool of the app close idle connections.

To save more in dev, destroy the `app` layer when you do not need it: the data stays.

## High availability and speed

Every environment, also prod, starts small: nothing of this is on until somebody asks for it. All of it costs more.

| prod lacks by default | Turn it on |
| --- | --- |
| A second database instance that takes over | `database.copies = 2` |
| A database that answers at once after quiet times | `database.min_capacity = 0.5` or more |
| A second copy of the app: it is down while a failed copy starts again | `service.min_copies = 2` or more |
| A bigger copy | `service.vcpus` and `service.memory_mib`, such as 1 and 2048 |
| A NAT gateway in each zone | `network.nat_mode = "regional"` |

## What is not here

- Services of the whole account, such as GuardDuty and CloudTrail: the blueprint [`account`](../account/README.md).
- Backups in another account or Region: add `backup` of `storage/backup` in the data layer of prod.
- A pipeline for releases: see `deployer` and `release` in [`compute/ecs`](../../modules/aws/compute/ecs/README.md).

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers.
