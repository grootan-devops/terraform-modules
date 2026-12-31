# Amazon Redshift Module

A data warehouse for SQL on much data. `type` chooses how it runs: `serverless`, which you pay only while queries run, or `cluster`, with nodes that you choose.

With only the required inputs you get an encrypted, private serverless warehouse that takes only TLS, starts each query with 4 units of compute, the smallest (8 in Regions without 4), never uses more than 32, and stops a query after 4 hours.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for the reports of an environment. A second one only when teams must not slow each other down |
| Price while idle | `serverless`: storage only, and zero-ETL each time it loads changes. `cluster`: each node by the hour |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `subnet_ids` | `network/vpc` `subnet_ids_by_zone` | A private tier in three zones |
| `security_group_ids` | `network/security-group` `id` | Only report tools and jobs may connect |
| `master_user.secret_arn` | `security/secrets-manager` `arn` | Password of the main user. You write the value |
| `data_access.buckets[*].arn` | `storage/s3/standard` `arn` | Loads and saves files |
| `data_access.table_buckets[*].arn` | `storage/s3/table` `arn` | Reads S3 Tables |
| `data_access.kms_key_arns` | `security/kms` `arn` | Reads these encrypted files |
| `integrations[*].source_arn` | `database/dynamodb` `arn`, `storage/s3/standard` `arn` | A live copy of a table, or of new files, without a job |
| `cluster.backup_copy.kms_key_arn` | `security/kms` `arn` | A key in the other Region |
| `data_access.stream_arns` | `analytics/kinesis` `arn` | Reads a stream directly |
| `data_access.function_arns` | `compute/lambda` `arn` | Functions that SQL may call |
| `data_access.secret_arns` | `security/secrets-manager` `arn` | Logins to other databases, for queries there |
| `serverless.custom_domain.certificate_arn` | `security/acm` `arn` | Your own address |
| `backup.plan_id` | `storage/backup` `plan_ids` | Backups that nobody can delete |
| `backup.role_arn` | `storage/backup` `role_arn` | The role for these backups |
| `kms_key_arn` | `security/kms` `arn` | Encrypts data and backups |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a problem with the warehouse |

## Used by

| Output | Goes to |
| --- | --- |
| `id` | `network/vpc-endpoint` `redshift_endpoints[*].cluster_name` |
| `jdbc_url` | `analytics/firehose` `destination.redshift.jdbc_url` |
| `namespace_arn` | `database/rds/aurora` `integrations[*].target_arn`, `database/rds/instance` `integrations[*].target_arn` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `serverless.base_capacity` | `4` | `4` | `4` | `4` |
| `serverless.max_capacity` | `8` | `16` | `64` | `128` |
| `max_query_seconds` | `900` | `3600` | `14400` | `14400` |
| `logs.create` | `true` | `true` | `true` | `true` |
| `logs.retention_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

These values are for `type = "serverless"`, best also for prod when nobody asks at night. `usage_limits` with `action = "stop"` in dev stops a surprise on the bill. A `base_capacity` of 4 is only in some Regions: elsewhere leave it out, and the module takes 8. Take more only when somebody asks for faster queries.

## Architecture & Managed Resources

```mermaid
flowchart LR
  secret[security/secrets-manager] -->|master_user| wh
  key[security/kms] -->|kms_key_arn| wh
  vpc[network/vpc] -->|subnet_ids| wh
  group[network/security-group] -->|security_group_ids| wh
  role["module.data_role"] -->|data_access| wh
  sources[DynamoDB, S3, database/rds] -->|integrations, allowed_sources| wh
  subgraph wh[Warehouse]
    sl["type serverless: aws_redshiftserverless_namespace.this, aws_redshiftserverless_workgroup.this"]
    cl["type cluster: aws_redshift_cluster.this"]
  end
  wh -->|client_policy_json| app[security/iam/role]
  wh -->|id, arn| pipeline[analytics/pipeline]
  wh -->|jdbc_url| firehose[analytics/firehose]
  wh --> alarms[module.alarms]
```

| Resource | Type | Created | Controlled by |
| --- | --- | --- | --- |
| `aws_redshiftserverless_namespace.this[0]`, `aws_redshiftserverless_workgroup.this[0]` | `serverless` | Always | `serverless`, `database_name`, `master_user`, `parameters` |
| `aws_redshiftserverless_custom_domain_association.this[0]` | `serverless` | Off | `serverless.custom_domain` |
| `aws_redshiftserverless_usage_limit`, `_endpoint_access`, `_snapshot` | `serverless` | Off | `usage_limits`, `endpoints`, `snapshots` |
| `aws_redshift_cluster.this[0]`, `aws_redshift_subnet_group.this[0]`, `aws_redshift_parameter_group.this[0]` | `cluster` | Always | `cluster`, `database_name`, `master_user`, `parameters` |
| `aws_redshift_usage_limit`, `aws_redshift_endpoint_access` with `aws_redshift_subnet_group.endpoint`, `aws_redshift_cluster_snapshot` | `cluster` | Off | `usage_limits`, `endpoints`, `snapshots` |
| `aws_redshift_endpoint_authorization.this["<label>"]` | `cluster` | Off | `cluster.endpoint_accounts` |
| `aws_redshift_snapshot_schedule.this[0]`, `aws_redshift_snapshot_schedule_association.this[0]` | `cluster` | Off | `cluster.backup_schedule` |
| `aws_redshift_snapshot_copy.this[0]`, `aws_redshift_snapshot_copy_grant.this[0]` | `cluster` | Off | `cluster.backup_copy` |
| `aws_redshift_scheduled_action.this["<label>"]`, `module.schedule_role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | `cluster` | Off | `cluster.schedules` |
| `aws_redshift_logging.this[0]`, `aws_redshift_event_subscription.alert["<label>"]` | `cluster` | Off | `logs`, `alerts` |
| `module.data_role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | Both | Off | `data_access` |
| `aws_redshift_integration.this["<label>"]`, `aws_redshift_resource_policy.this[0]` | Both | Off | `integrations`, `allowed_sources` |
| `aws_redshift_data_share_authorization.this["<label>"]`, `aws_redshift_data_share_consumer_association.this["<label>"]` | Both | Off | `shares`, `received_shares` |
| `aws_backup_selection.this[0]` | Both | Off | `backup` |
| `module.log_group["<type>"]` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Both | Off | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Both | Off | `alarms` |
| `terraform_data.fixed`, `terraform_data.region` | Both | Always | Stop a changed `type` or `encryption`, and keep the names of roles |

### Serverless or cluster

| | `type = "serverless"` (default) | `type = "cluster"` |
| --- | --- | --- |
| Good for | Reports now and then, tests, load that changes much | Steady load for many hours each day |
| You pay | For each second in which queries run, and for storage | For each node and hour, also without queries, and for storage |
| Size | AWS adds compute up to `serverless.max_capacity` | You choose `cluster.node_type` and `nodes` |
| Own inputs | `serverless` | `cluster`, `alerts` |
| Backups | Recovery points of the last 24 hours, **lost with the warehouse**. Add `backup` | Snapshots for 1 to 35 days, and a last one on delete |
| A zone fails | AWS goes on in another zone | `change_zone` with a short outage, or `multi_az` |
| Updates | By AWS, when nothing runs | In `maintenance_window` |

Start with `serverless`. All other inputs and all outputs are the same. An input of the other type fails at plan.

**`type` can never change for a running warehouse**: it would make a new, empty one and delete the old one, so the plan stops. To move, make a snapshot, make a second module call with the other type, restore, and then remove the first call. For a new cluster use `cluster.restore`, which also takes a serverless snapshot; into serverless restore with the AWS CLI.

### Choosing inputs

| You need | Use |
| --- | --- |
| An app or person that runs SQL | `client_policy_json` in its role, then `GRANT` in the database |
| Load files from S3, or write results there | `data_access.buckets`, then `COPY ... IAM_ROLE default` |
| Read bronze, silver and gold in S3 Tables | `data_access.table_buckets` |
| Read Glue tables | `data_access.read_databases`, and the buckets of the files |
| Live data from Kinesis | `data_access.stream_arns`, then a materialized view. Or `analytics/firehose` |
| A copy of RDS or Aurora | `allowed_sources` here, and `integrations` of `database/rds` with `namespace_arn` |
| A copy of a DynamoDB table | `integrations` |
| SQL as a step of a pipeline | `analytics/pipeline`: `redshift = { workgroup = { name = module.warehouse.id, arn = module.warehouse.arn }, ... }`, or `cluster = { ... }` |

### Cost of serverless

- **`serverless.max_capacity` is your brake**: AWS never uses more units at the same time. It does not limit the hours.
- **`usage_limits` limits the hours.** `{ type = "compute", amount = 40, period = "daily", action = "stop" }` refuses queries after 40 RPU-hours until the next day.
- **Zero-ETL uses compute each time it loads changes**, at least 60 seconds: from RDS and Aurora one load after the other, from DynamoDB every 15 minutes. A longer time in seconds costs less: `ALTER DATABASE orders INTEGRATION SET REFRESH_INTERVAL 3600;`.
- **`serverless.base_capacity` left out is 4, the smallest size, where AWS offers it, and 8 elsewhere.** AWS offers 4 only in [these Regions](https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-capacity.html), for up to 32 TB and about 100 columns in a table, and without vacuum boost. For more data or faster queries set 8 or more. A warehouse that went beyond 4 does not come back to 4 by itself.
- `price_performance` lets AWS choose the size. The console turns it on for new workgroups; the module keeps it off until you set it.

### Nodes of a cluster

| `node_type` | `nodes` | Storage for each node |
| --- | --- | --- |
| `rg.large` | 1 to 16 | 1 TB with one node, else 8 TB |
| `rg.xlarge` | 2 to 32, at most 16 for a new cluster | 32 TB |
| `rg.4xlarge` | 2 to 64, at most 32 for a new cluster | 128 TB |
| `rg.12xlarge` | 2 to 128 | 128 TB |
| `ra3.large`, `ra3.xlplus`, `ra3.4xlarge`, `ra3.16xlarge` | 1 to 16, 1 to 32, 2 to 64, 2 to 128. A new cluster: at most 16 `ra3.xlplus` or 32 `ra3.4xlarge` | 1 to 128 TB |

A cluster has one `rg.large` node by default, the cheapest type. When it fails, the warehouse is closed until AWS has replaced it: `cluster = { multi_az = true, nodes = 2 }` turns high availability on.

`rg` is the newer family. Take `ra3` only in [Regions without rg](https://docs.aws.amazon.com/redshift/latest/mgmt/managing-cluster-considerations.html#rg-regions), such as China. The older `dc2` and `ds2` are not accepted.

`cluster.schedules` pauses and resumes the cluster by the clock, but not with `multi_az`. A paused cluster costs only its storage. Nobody can use it, alarms get no data, and **an apply that changes the cluster fails until it runs again**.

### One for many, or one each?

A cluster has a fixed price for each hour, so share it where you can. A serverless warehouse has none, so one for each team costs little more.

| Share one cluster | One each |
| --- | --- |
| Reports of several teams, each with its own database and `GRANT`s | Teams that must not slow each other down |
| Apps that are upgraded and restored together | `prod` and `dev`: a restore brings back all databases |
| Data with the same rules | Another account, Region or key |

To give data to another warehouse without a copy, use a datashare (`shares`).

### Who may do what

- **The main user** has a password, only for setting up users and rights. Raise `password_version` after you change the secret.
- **Everybody else logs in with IAM**: `client_policy_json` gives a password for a short time. The user in the database is `IAMR:<role name>`. It sees nothing until you `GRANT`.
- `client_policy_json` allows results only of the own statements.
- `role_arns` and the role of `data_access` count for SQL, not for people. Everybody who may use a role in SQL gets its rights: limit it with `GRANT ASSUMEROLE`.

### Network

- `vpc_routing` sends loads through your VPC. Turn on `gateway_endpoints = { s3 = { enabled = true } }` in `network/vpc`, or `COPY` waits and fails.
- Glue, Kinesis, Secrets Manager and Bedrock then need an endpoint of `network/vpc-endpoint` or a NAT gateway.
- The Data API works without a network connection to the warehouse.

### Zero-ETL

Into this warehouse. For a copy of DynamoDB or of systems such as Salesforce in the data lake, which Redshift can read too, use [`zero_etl` of `analytics/glue`](../glue/README.md#zero-etl).

1. Set `case_sensitive = true` before the first integration. A running cluster needs a restart after it.
2. **RDS, Aurora:** put `namespace_arn` into `integrations[*].target_arn` of the database. It waits for the policy. Into `allowed_sources.arns` **write the ARN of the database by its name**:
   `"arn:aws:rds:<region>:<account>:cluster:shop-prod-orders"` for Aurora, `:db:shop-prod-orders` for an instance. The output `arn` of the database ends in `Error: Cycle`, because both sides would wait for each other.
3. **DynamoDB:** turn on point-in-time recovery, and allow `redshift.amazonaws.com` with `policy_statements` of `database/dynamodb`: `dynamodb:DescribeTable` and `dynamodb:ExportTableToPointInTime` on the table, `dynamodb:DescribeExport` on `<table>/export/*`, with `aws:SourceAccount` and `aws:SourceArn` `arn:aws:redshift:*:<account>:integration:*`.
4. In SQL: `CREATE DATABASE orders FROM INTEGRATION '<integration ID>'`. For PostgreSQL and Oracle also name the database there: `... DATABASE "<database>"`.

**New files of a bucket** (`source_arn` of `storage/s3/standard`) also need a policy, or the apply fails. Give the bucket:

```hcl
policy_statements = {
  RedshiftNewFiles = {
    actions           = ["s3:GetBucketLocation", "s3:GetBucketNotification", "s3:PutBucketNotification"]
    resource_suffixes = [""]
    principals        = [{ type = "Service", identifiers = ["redshift.amazonaws.com"] }]
    conditions = [
      { test = "StringEquals", variable = "aws:SourceAccount", values = ["<account>"] },
      { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:redshift:<region>:<account>:integration:*"] },
    ]
  }
}
```

- **The bucket may have no `notifications`**, now or later: AWS refuses a second one for new files, and an apply of the bucket would take the one of Redshift away.
- The files are loaded by a job that you write in SQL: `COPY ... JOB CREATE <name> AUTO ON`, see [COPY jobs](https://docs.aws.amazon.com/redshift/latest/dg/loading-data-copy-job.html).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`. The secret, key and subnets must be there too |
| Use it from another account | `shares` for data. A role there cannot log in: let it assume a role here that has `client_policy_json`. For the network `cluster.endpoint_accounts` and `redshift_endpoints` of `network/vpc-endpoint` there, `network/vpc-peering` or `network/transit-gateway/hub` |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `cluster.backup_copy`. For serverless `backup`, with a plan of `storage/backup` that copies |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-26.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| A last snapshot when a serverless warehouse is deleted | AWS CLI: `aws redshift-serverless create-snapshot` before the destroy | **Do it for every warehouse whose data you need** |
| Restore a snapshot into serverless | AWS CLI: `aws redshift-serverless restore-from-snapshot`, into the namespace of this module. It replaces all data there | - |
| Go back to a time of the last 24 hours in serverless | Find the point with `aws redshift-serverless list-recovery-points --namespace-name <name>`, then `aws redshift-serverless restore-from-recovery-point --namespace-name <name> --workgroup-name <name> --recovery-point-id <id>`. It replaces all data there. AWS makes a point about every 30 minutes and always keeps 24 hours | Add `backup` for more days |
| Copy serverless snapshots to another Region | AWS CLI, or `backup` | `backup` |
| Private entrances of other accounts to serverless | AWS CLI | - |
| Own host name of a cluster | Console or AWS CLI | A CNAME alone fails the check of the certificate |
| Restart of a cluster, needed for some parameters | AWS CLI: `aws redshift reboot-cluster` | In a quiet hour |
| Login with IAM Identity Center | The provider can make the application (`aws_redshift_idc_application`, one for many warehouses) but cannot connect it. Use SQL: `CREATE IDENTITY PROVIDER ... TYPE AWSIDC` | - |
| IPv6 addresses | AWS CLI | - |

### Not covered

| Left out | Reason |
| --- | --- |
| Password made by AWS (`manage_admin_password`, `manage_master_password`) and the key of its secret (`admin_password_secret_kms_key_id`, `master_password_secret_kms_key_id`) | AWS would create a secret in the account. Use your own with `security/secrets-manager` |
| Password as text (`admin_user_password`, `master_password`) | It would be in the state. The module sends the one of your secret, which never gets there |
| Writing to S3 Tables from SQL | Use `analytics/glue`. `data_access.table_buckets` only reads |
| Kafka (MSK) as a stream | Add its rights with `data_access.statements` |
| Queries by the clock | `analytics/pipeline` with a `redshift` step |
| Resize of a cluster by the clock (`resize_cluster`) | Terraform sets `nodes`, and would change it back. Use `max_concurrency_scaling_clusters` in `parameters` |
| HSM, partner integrations, `elastic_ip`, `availability_zone` | Niche. AWS picks the zone and the address |
| `cluster_type`, `cluster_version` | The type follows from `nodes`, and AWS has only version 1.0. `track` chooses between newer and older releases |
| `allow_version_upgrade = false` | The cluster would stay behind. `track = "trailing"` gives you time to test |
| A received share for all warehouses (`associate_entire_account`, `consumer_region`) | Each warehouse names its own in `received_shares`, so that no other gets the data by accident |
| `resource_owner` of an entrance | For a cluster of another account: use `redshift_endpoints` of `network/vpc-endpoint` there |
| `force_delete` in `cluster.endpoint_accounts` | It would delete the entrances of the other account. They remove them first |
| `additional_encryption_context` of `integrations` | Rare. The key policy already limits the use by `aws:SourceArn` |
| `force_destroy` and `identifier_prefix` of the snapshot schedule | The module takes the schedule from the cluster before it deletes it, and names are fixed |
| `apply_immediately` | The provider does not send it: changes happen at once |
| Audit logs in a bucket (`bucket_name`, `s3_key_prefix`) | CloudWatch has the key and the retention |
| Resource policy of the serverless API | AWS uses it only to share snapshots. `storage/backup` does this |

### What Terraform does not show

- Databases, users, `GRANT`s, tables and datashares: they live in the database.
- Changes of the password that somebody makes with SQL.

### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `type`, `application`, `environment`, `name`, `warehouse_name`, `database_name`, `master_user.name`, `encryption` | **The plan fails**, because AWS would delete the data or cannot do it |
| `kms_key_arn` | AWS encrypts the data with the new key. A cluster is read-only for that time |
| `integrations[*].source_arn`, or `kms_key_arn` with integrations | The integration is made again and copies everything |
| `endpoints[*].subnet_ids` | A new entrance with a new address |
| `port`, `public_access`, `vpc_routing`, `subnet_ids` | In place, open connections end |
| `serverless.base_capacity` | In place. It can stop running queries |
| `cluster.node_type`, `nodes`, `multi_az` | In place, read-only or closed for minutes to hours |
| `case_sensitive`, `fips`, some `parameters` | In a cluster they count only after a restart, by hand |
| `cluster.restore` | Ignored after the first apply |
| `snapshots` | A label that you take out deletes its snapshot |
| `cluster.manual_snapshot_days` | Counts only for new snapshots |
| `cluster.backup_copy.manual_snapshot_days` | The setting for the copy is made again. What AWS does with the copies that exist then is not confirmed. To go back to "for ever" set `-1` |
| `cluster.schedules[*].start_time` or `end_time` taken away | **The provider does not send it, and the plan shows it again and again.** Give the schedule a new label |
| Destroy of serverless | **All data and all recovery points are gone.** Make a snapshot first |
| Destroy of a cluster | The snapshot `<warehouse>-final` stays. A second destroy with the same name fails until you delete it |

## Security & Compliance Guardrails

- TLS is required by `require_ssl`. `fips = true` allows only FIPS.
- The role of `data_access` trusts Redshift only for this account. Its two `*` resources are `kinesis:ListStreams` and `lakeformation:GetDataAccess`, for which AWS has nothing narrower, and both exist only when you ask for them.
- `client_policy_json` has `*` for reading results, limited to the own statements.
- Zero-ETL is allowed only from the named sources, and may be started only by this account and `creator_arns`.
- `useractivitylog` holds the text of each query, also with personal data in it.

### Key policy

A key of `security/kms` needs nothing more for the warehouse itself: AWS makes a grant for whoever creates it, who needs `kms:CreateGrant`, `kms:DescribeKey`, `kms:Decrypt` and `kms:GenerateDataKey`.

| Input | Principal | Actions |
| --- | --- | --- |
| `integrations` | `redshift.amazonaws.com` | `kms:CreateGrant`, `kms:Decrypt`, for `aws:SourceArn` `arn:aws:redshift:<region>:<account>:integration:*` |
| `logs` | `logs.<region>.amazonaws.com` | As in the complete example |

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | **Not offered by AWS.** A new name or type fails at plan. A cluster makes a final snapshot by default. For serverless the provider cannot make one: use `backup` |
| Backup and recovery | Serverless: recovery points for 24 hours. Cluster: snapshots for 7 days, and `backup_copy`. Both: `backup`, `snapshots` |
| KMS encryption | Your key by default. `encryption = "aws_key"` uses a key of AWS |
| Encryption in transit | TLS is required, and cannot be off |
| Logs | Off. `logs` makes the log groups first, with your key and 3 days |
| Alarms and alerts | Off. See [Alarms](#alarms) |
| IAM | `data_access` makes one role with only the data that you name. `cluster.schedules` makes a second one |
| Public access | Off. `public_access` turns it on |
| High availability | Serverless: by AWS, over three zones. Cluster: `change_zone` is on, `multi_az` is off |
| Secrets | Only the ARN of yours. The password is never in the state |
| Cost | See [Serverless or cluster](#serverless-or-cluster) and the [prices](https://aws.amazon.com/redshift/pricing/). Each entry of `endpoints` is paid by hour |

### Alarms

| Alarm | Type | Fires at | What to do |
| --- | --- | --- | --- |
| `connections` | Both | 1600 of 2000 | Close connections, or use the Data API |
| `usage_<label>` | Both | 80 percent of `usage_limits.<label>` | Look at what runs |
| `capacity` | `serverless` | `max_capacity` in use, on average of 30 minutes | Look for heavy queries, or raise it |
| `compute_seconds`, `queries_failed`, `queries_queued`, `stored_megabytes` | `serverless` | Only with a number in `thresholds` | Only you know what is normal |
| `unhealthy` | `cluster` | No answer for 15 minutes | Look at its events, restart it |
| `cpu`, `disk` | `cluster` | 80 percent | Look for heavy queries, delete data, or take more nodes |
| `commit_queue` | `cluster` | Only with a number in `thresholds` | Load data in fewer, bigger steps |

`alerts` sends events of a cluster, by default only errors, such as a failed resize. Allow [`redshift.amazonaws.com`](https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html) in the topic policy and its key, as in the complete example, and test it. For serverless AWS sends [events](https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-event-notifications-eventbridge.html) to EventBridge: make a rule with `integration/eventbridge/rules`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-26: Redshift is on none of the AWS lists of ending services. Only Python functions in SQL ended on 2026-06-30: use Lambda (`data_access.function_arns`). The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A serverless warehouse with every shared input, and a cluster that is paused at night, with their network, key and files.

These cannot be combined: `serverless` with type `cluster`, and `cluster` or `alerts` with type `serverless`; `integrations` with DynamoDB or `allowed_sources` without `case_sensitive`; `price_performance` and `base_capacity`, which then does not count; `master_user` and `cluster.restore`; `multi_az` with one node or with `schedules`, and then `change_zone` does not count; the usage limit `spectrum` with `rg` nodes; `backup_copy.kms_key_arn` with `aws_key`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `type` | serverless (default): you pay only while queries run. cluster: nodes that you choose, paid by hour. Cannot change for a running warehouse. | `string` | `"serverless"` | No |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running warehouse. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. Cannot change for a running warehouse. | `string` | `**Required**` | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running warehouse. | `string` | `**Required**` | Yes |
| `warehouse_name` | Own name of the warehouse, for when `<application>-<environment>-<name>` is longer than 63 characters. Cannot change for a running warehouse. | `string` | `null` | No |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `serverless` | Only for type serverless. Compute in RPU, one is 16 GB of memory: base_capacity is where each query starts: left out it is 4, the smallest, in the Regions where AWS offers 4, and 8 in all others. You can set 4 (few Regions, up to 32 TB of data), 8 to 512 in steps of 8, or up to 1024 in steps of 32. max_capacity is the most that AWS adds under load (32). price_performance lets AWS choose the size in place of base_capacity: 1 is the cheapest, 25, 50, 75, and 100 the fastest. custom_domain is an own host name: name, and certificate_arn of its certificate in this Region; make a CNAME record from it to endpoint. | `object({...})` | `null` | No |
| `cluster` | Only for type cluster. node_type (rg.large) and nodes (1) are the size; you pay for each node and hour. multi_az (false): nodes in two zones at the same time, twice the price. change_zone (true): AWS may move the cluster to another zone. schedules, by label, pause and resume it by the clock in UTC, not with multi_az: action, schedule such as `cron(0 20 ? * MON-FRI *)`, enabled, and start_time and end_time such as 2027-01-31T00:00:00Z, between which it counts. schedule_role: managed_policy_arns and permissions_boundary_arn of the role for that. endpoint_accounts, by label: account_id and vpc_ids (all) that may make a private entrance. maintenance_window such as sun:03:00-sun:04:00. backup_retention_days (7) of automatic snapshots, manual_snapshot_days (-1, for ever) of new snapshots that somebody makes by hand outside of this module, backup_schedule such as ["rate(12 hours)"], backup_copy to another Region: region, kms_key_arn there, retention_days (7), and manual_snapshot_days there for the copies of snapshots made by hand (for ever when left out). final_snapshot (true) makes `<warehouse>-final` on delete. restore makes a new cluster from a snapshot: snapshot_id or snapshot_arn, cluster, owner_account. | `object({...})` | `null` | No |
| `database_name` | Name of the first database: lowercase letters, digits and _, at most 64. Make more databases with SQL. Cannot change for a running warehouse. | `string` | `"analytics"` | No |
| `master_user` | Main user: name (cannot change later), secret_arn (your secret in Secrets Manager, as JSON with the key password, or only the password), secret_version_id (default: the newest) and password_version (raise it to send a new password). The password needs 8 to 64 characters with an uppercase letter, a lowercase letter and a digit, and is never in the state. Required, except with cluster.restore. | `object({...})` | `null` | Without `cluster.restore` |
| `subnet_ids` | Private subnets of one VPC in at least three zones. Two zones are enough for serverless with vpc_routing = false, and for a cluster without multi_az. Serverless with vpc_routing needs free addresses in each: 9 for up to 8 units, 37 for 128. Subnets of another VPC need a new cluster. | `list(string)` | `**Required**` | Yes |
| `security_group_ids` | Your security groups for the warehouse, 1 to 5. They must allow port from the apps. The module opens nothing itself. Make them with network/security-group. | `list(string)` | `**Required**` | Yes |
| `port` | TCP port: 5431 to 5455 or 8191 to 8215. A change ends open connections. | `number` | `5439` | No |
| `vpc_routing` | Send COPY, UNLOAD and other traffic to AWS services through your VPC, not over the internet (enhanced VPC routing). On by default. The subnets then need a way to S3: gateway_endpoints of network/vpc, and an endpoint or NAT for the other services. | `bool` | `true` | No |
| `public_access` | Give the warehouse a public address, off by default. Then it can be reached from the internet, as far as your security groups allow it. | `bool` | `false` | No |
| `endpoints` | Private entrances in other VPCs of this account, by your own label: subnet_ids and security_group_ids there. Paid by hour, like each VPC endpoint. A cluster needs multi_az or change_zone for it. | `map(object({...}))` | `{}` | No |
| `encryption` | Encryption of the data, snapshots and log groups: customer_key uses kms_key_arn, aws_key uses a key of AWS. Never off. Cannot change for a running warehouse. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key. Create it with security/kms. AWS encrypts the data again when you change it, and a cluster is read-only for that time. | `string` | `null` | With `customer_key` |
| `case_sensitive` | Names of databases, tables and columns keep capital letters. false (default) makes all lowercase. Zero-ETL from databases and DynamoDB needs true. A change counts in a cluster after a restart. | `bool` | `false` | No |
| `fips` | Allow only TLS with the rules of the US government (FIPS). TLS itself is always required. A change counts in a cluster after a restart. | `bool` | `false` | No |
| `max_query_seconds` | AWS stops a query after this time: 1 to 86399 seconds, 4 hours by default. In a cluster the time in the queue counts too. | `number` | `14400` | No |
| `parameters` | More settings by name. Both types: auto_mv, datestyle, query_group and search_path. serverless: enable_large_strings_opt_in, and limits of a query that start with max_, such as max_scan_row_count; do not take a key out again, set it back to its default. cluster: auto_analyze, enable_large_strings_opt_in, extra_float_digits, max_concurrency_scaling_clusters, max_cursor_result_set_size and wlm_json_configuration; some count after a restart. TLS, logs, the time of a query and capital letters have their own inputs. | `map(string)` | `{}` | No |
| `track` | Version of Redshift: current (default) is the newest, trailing the one before, tested for some weeks. AWS updates serverless when nothing runs, and a cluster in its maintenance_window. | `string` | `"current"` | No |
| `usage_limits` | Limits of what you pay for, by your own label: type is compute (RPU-hours, only serverless), concurrency_scaling (minutes, only cluster), spectrum (TB, only cluster with ra3 nodes) or cross_region_sharing (TB); amount; period is daily, weekly or monthly (default); action is log (default), metric, or stop, which refuses more queries of this type until the period ends. | `map(object({...}))` | `{}` | No |
| `data_access` | What SQL such as COPY, UNLOAD and CREATE EXTERNAL SCHEMA may use. With it the module makes a role and sets it as the default role. buckets by label: arn, prefix (all files) and write (false). read_databases and write_databases: Glue databases. table_buckets by label: arn and read, a list of namespaces of S3 Tables. stream_arns (Kinesis), function_arns (Lambda), secret_arns (other databases), model_arns (Bedrock), kms_key_arns of all of these, lake_formation = true for tables that Lake Formation guards, and statements for the rest. Null (default) makes no role. | `object({...})` | `null` | No |
| `role_arns` | Roles of yours that SQL may name with IAM_ROLE, besides the one of data_access. They must trust redshift.amazonaws.com and redshift-serverless.amazonaws.com. The first one is the default role when data_access is null. | `list(string)` | `[]` | No |
| `integrations` | Zero-ETL into this warehouse, by your own label: source_arn of a DynamoDB table, or of an S3 bucket whose new files are loaded by themselves. The table needs a policy for redshift.amazonaws.com, see the README. RDS and Aurora start theirs with integrations of their own module: name them in allowed_sources. Another source_arn or KMS key copies everything again. | `map(object({...}))` | `{}` | No |
| `allowed_sources` | Who may send data here with zero-ETL: arns of RDS databases, Aurora clusters and DynamoDB tables, and creator_arns, roles or account roots of other accounts that may start it. This account may always. Taking an ARN out stops its copy. | `object({...})` | `{}` | No |
| `shares` | Datashares that another account may read, by your own label: share (the name in CREATE DATASHARE), account_id, and writes = true when it may also write. The share must exist in the database first. | `map(object({...}))` | `{}` | No |
| `received_shares` | Datashares of other accounts that this warehouse uses, by your own label: arn, which the other account gives you, and writes = true when it may also write. | `map(object({...}))` | `{}` | No |
| `snapshots` | Snapshots by hand, by your own label, such as before-upgrade, to the days to keep it: 1 to 3653, or -1 for ever. The module makes `<warehouse>-<label>` once, and deletes it when you take the label out. They cost money. | `map(number)` | `{}` | No |
| `backup` | Adds the warehouse to an existing AWS Backup plan: plan_id, and role_arn of a role that may back up Redshift. Null (default) adds nothing. Create the plan with storage/backup. Use it with serverless: its recovery points last only 24 hours, and are gone with the warehouse. | `object({...})` | `null` | No |
| `logs` | Audit logs in CloudWatch, off by default and paid by size. types: connectionlog (logins), userlog (changes of users) and useractivitylog (each query, with its text), all three by default. retention_days: 3 by default, 0 never ends. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys of both: connections (1600) and `usage_<label>` for each entry of usage_limits (80 percent of its amount). serverless: capacity (the average of 30 minutes is at serverless.max_capacity), and only with a number in thresholds compute_seconds, queries_failed, queries_queued and stored_megabytes. cluster: unhealthy, cpu (80 percent), disk (80 percent), and only with a number commit_queue. | `object({...})` | `{}` | No |
| `alerts` | Messages about a cluster to an SNS topic, by your own label, off by default. Only for type cluster: AWS sends those of serverless to EventBridge. events: configuration, management, monitoring, pending and security, all by default. severity: ERROR (default) or INFO, which sends every event. enabled = false pauses it. The topic and its key must allow Redshift to send, see the README. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the workgroup (also of the namespace) or of the cluster, for redshift.workgroup.name or redshift.cluster.name of analytics/pipeline. | No |
| `arn` | ARN of the workgroup or of the cluster, for redshift.workgroup.arn or redshift.cluster.arn of analytics/pipeline and for policies. | No |
| `namespace_arn` | ARN of the namespace, for integrations[*].target_arn of database/rds. Ready when allowed_sources are. | No |
| `endpoint` | Host name without port, for the settings of an app. | No |
| `port` | Port, for the rule in network/security-group. | No |
| `database_name` | Name of the first database. | No |
| `jdbc_url` | Address for JDBC, without user and password, for destination.redshift.jdbc_url of analytics/firehose. | No |
| `client_policy_json` | IAM policy for a role that logs in without a password and runs SQL with the Data API. What it sees is decided by GRANT in the database. Attach it with inline_policies of security/iam/role. | No |
| `data_role_arn` | ARN of the role of data_access, for key policies, bucket policies and grants of analytics/lake-formation. Null without data_access. | No |
| `endpoint_addresses` | Label of each entry of endpoints to its host name. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| The plan says that a type, name, database, user or encryption cannot change | AWS would delete the data | Take the old value back |
| The secret is refused | It is empty, or misses an uppercase letter, a lowercase letter or a digit | A new password in the secret |
| `COPY` hangs or cannot reach S3 | `vpc_routing` without a way to S3 | [Network](#network) |
| `permission denied` in SQL | The role logged in, but has no `GRANT` | `GRANT` to `"IAMR:<role name>"` |
| A new share fails | The datashare does not exist yet | `CREATE DATASHARE` first, then `shares` |
| Serverless: every plan shows a change of `config_parameter` | A key was taken out of `parameters` ([bug](https://github.com/hashicorp/terraform-provider-aws/issues/33899)) | Set the key to its default |
| Serverless: too few addresses | `vpc_routing` needs more of them for more compute | Larger subnets |
| Cluster: the apply fails because it is paused | AWS refuses changes then | Resume it, and apply again |
| Cluster: the final snapshot exists already | An older cluster had the same name | Delete the old snapshot |

[Quotas](https://docs.aws.amazon.com/redshift/latest/mgmt/amazon-redshift-limits.html) of an account and Region: 25 namespaces, 200 nodes, 700 snapshots by hand. Each warehouse: 2,000 connections.

### Sandbox test

`tests/sandbox` makes a key and a serverless warehouse with a role and alarms, then allows a source and sets a limit, and at the end a cluster with one node, an alert, two schedules, and copies of its snapshots in a second Region. A second plan must keep the cluster. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var` for `sandbox_subnet_ids` (three zones), `sandbox_security_group_id`, `sandbox_secret_arn` (a secret with a password), `sandbox_table_arn` (a DynamoDB table), `sandbox_topic_arn` and `sandbox_second_region`, another Region than the one of the test.
- The cluster costs one small node for about an hour. No query runs. The schedules are off, and nobody makes a snapshot by hand, so the test shows only that AWS keeps these settings. The copy of an automatic snapshot can cost a little.
- The two keys, one in each Region, stay in "Pending deletion" for 7 days.

## AWS References

- Serverless capacity: <https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-capacity.html>
- Serverless subnets: <https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-usage-considerations.html>
- Serverless backups: <https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-snapshots-recovery-points.html>
- Serverless metrics and logs: <https://docs.aws.amazon.com/redshift/latest/mgmt/serverless-audit-logging.html>
- Nodes: <https://docs.aws.amazon.com/redshift/latest/mgmt/working-with-clusters.html>
- Cluster snapshots: <https://docs.aws.amazon.com/redshift/latest/mgmt/working-with-snapshots.html>
- Changing zones: <https://docs.aws.amazon.com/redshift/latest/mgmt/managing-cluster-recovery.html>
- Pause and resume: <https://docs.aws.amazon.com/redshift/latest/mgmt/rs-mgmt-pause-resume-cluster.html>
- Cluster metrics: <https://docs.aws.amazon.com/redshift/latest/mgmt/metrics-listing.html>
- Zero-ETL rights: <https://docs.aws.amazon.com/redshift/latest/mgmt/zero-etl-using.redshift-iam.html>
- Data API rights: <https://docs.aws.amazon.com/redshift/latest/mgmt/data-api-iam.html>
- Private entrances: <https://docs.aws.amazon.com/redshift/latest/mgmt/managing-cluster-cross-vpc.html>
