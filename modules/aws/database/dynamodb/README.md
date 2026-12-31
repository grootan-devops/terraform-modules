# AWS DynamoDB Module

Creates one DynamoDB table with its indexes, and if you want: copies in other Regions, a stream of changes, access for other accounts,
auto scaling, alarms and alerts.

With only the required inputs you get an on-demand table, encrypted with your KMS key, that nobody can delete by accident and that
you can restore to any second of the last 35 days. Only your own account can use it.

> **Before you change something**
>
> - A new name, `partition_key`, `sort_key` or local index needs a new table. The plan **stops**, so Terraform never deletes a table for it.
> - `import_from_s3`, `restore` and `strong_consistency` need **two applies**. Until the second one, the new table has no
>   deletion protection; with `strong_consistency` this counts for the copies.
> - Removing the last copy, the last global index or `ttl` needs a first step.
> - If the plan says that the table `is tainted`, do not apply. See [What can fail](#what-can-fail).
>
> All steps are in [Lifecycle and Recreation](#lifecycle-and-recreation).

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for each table |
| Price while idle | Storage. With `on_demand` nothing else |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `kinesis_stream.arn` | `analytics/kinesis` `arn` | A stream of all changes, for many readers |
| `replicas[*].kms_key_arn` | `security/kms` `arn` | The key of the other Region |
| `reader_arns[*]` | `security/iam/role` `arn` | Roles of other accounts that may read. Roles of this account use `reader_policy_json` |
| `writer_arns[*]` | `security/iam/role` `arn` | The same for writing |
| `import_from_s3.bucket` | `storage/s3/standard` `name` | Fills a new table once |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the table, its indexes and backups |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a problem with copies or backups |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | 9 inputs of other modules, such as `account-settings/data-catalog` `zero_etl[*].source_arns`, `analytics/glue` `zero_etl[*].sources[*].dynamodb_table.arn`, `analytics/opensearch/ingestion` `source_data.dynamodb.table_arn`, `analytics/redshift` `integrations[*].source_arn`, `database/dax` `tables[*].arn`, `integration/appsync/events` `data_sources[*].dynamodb.table_arn`, `integration/appsync/graphql` `data_sources[*].dynamodb.table_arn`, `integration/step-functions` `access.tables`. All are in `catalog.json` |
| `reader_policy_json` | `security/iam/group` `inline_policies[*].json` |
| `stream_arn` | `compute/lambda` `event_sources[*].arn`, `integration/eventbridge/pipe` `event_source.arn` |
| `writer_policy_json` | `ai/agentcore/agent` `inline_policies`, `compute/batch` `job_definitions[*].inline_policies`, `compute/ec2` `inline_policies`, `compute/ecs` `services[*].inline_policies`, `compute/eks` `apps[*].inline_policies`, `compute/lambda` `inline_policies`, `compute/lambda-web` `execution_role.inline_policies`, `security/iam/role` `inline_policies[*].json` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `deletion_protection` | `false` | `true` | `true` | `true` |
| `point_in_time_recovery.days` | `1` | `7` | `35` | `35` |
| `capacity.max_read_units` | `100` | `500` | default | default |
| `capacity.max_write_units` | `100` | `500` | default | default |
| `alarms.create` | `false` | `true` | `true` | `true` |

The limits in dev and uat stop a loop in the code from becoming expensive. Keys, indexes and `ttl` are the same everywhere. `replicas` only in prod, and in preprod while you test them.

## Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| table[aws_dynamodb_table.this]
  app[App with security/iam/role] -->|reader_policy_json, writer_policy_json| table
  other[Another account] --> policy["aws_dynamodb_resource_policy.this"] --> table
  scaling["aws_appautoscaling_policy.this"] -->|provisioned only| table
  table <-->|replicas| copy[Copy in another Region]
  table -->|stream| lambda[Lambda or a pipe]
  table --> kinesis["aws_dynamodb_kinesis_streaming_destination.this[0]"] --> stream[Your Kinesis stream]
  table --> alarms[Alarms and alerts] --> sns[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_dynamodb_table.this` | Always | All inputs that are not named below |
| `aws_appautoscaling_target.this["read"]`, `["write"]` and `aws_appautoscaling_policy.this[...]` | With `capacity.mode = "provisioned"` | `capacity.read`, `capacity.write` |
| `aws_appautoscaling_scheduled_action.this["<read or write>/<label>"]` | One for each schedule | `capacity.read.schedules`, `capacity.write.schedules` |
| `terraform_data.scaling_limits`, `terraform_data.schedule_limits` | With the scaling. They make it new when `min` or `max` changes. Nothing in AWS | - |
| `aws_dynamodb_resource_policy.this["table"]`, and one for each copy | With one of the three inputs | `reader_arns`, `writer_arns`, `policy_statements` |
| `aws_dynamodb_resource_policy.stream[0]` | With `stream.reader_arns` | `stream` |
| `aws_dynamodb_kinesis_streaming_destination.this[0]` | With `kinesis_stream` | `kinesis_stream` |
| `aws_dynamodb_contributor_insights.this["table"]`, `["index/<name>"]` | When enabled | `contributor_insights` |
| `aws_dynamodb_table_item.this["<label>"]` | One for each entry | `items` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |
| Alarms, through `observability/cloudwatch/alarm` | With `alarms.create` | `alarms` |

### Choosing inputs

| You need | Use |
| --- | --- |
| Find items in another way | `global_indexes`, also later. `local_indexes` only for a new table |
| Load that you cannot plan | `capacity` as it is: on-demand |
| Steady load at a lower price | `capacity.mode = "provisioned"` |
| An upper limit for the cost | `capacity.max_read_units` and `max_write_units` |
| A big sale at a known time | Warm the table up once, see [Prepare for a peak](#prepare-for-a-peak) |
| Old items deleted by themselves | `ttl` |
| A small mapping that belongs to the infrastructure | [`items`](#items-from-terraform) |
| Code that runs after each change | `stream` |
| Changes for longer than 24 hours, or many readers | `kinesis_stream` |
| The same table near users of another Region | `replicas` |
| No lost write when a Region fails | `replicas` with `strong_consistency` |
| Very fast reads from memory | `database/dax` |

### Capacity

| | `on_demand` (default) | `provisioned` |
| --- | --- | --- |
| Price | For each request, nothing without load | For each hour, also without load |
| Table | Scales by itself | Auto scaling between `min` and `max` |
| Global indexes | Scale by themselves | **Fixed** `read_units` and `write_units` |
| `replicas` | Yes | Fails at plan |

- **Why indexes stay fixed:** the provider would set the numbers of auto scaling back at each apply. Give an index enough
  `write_units`: when it is too slow, AWS refuses writes to the table too. If that is hard to plan, use `on_demand`.
- Terraform ignores the present capacity of the table, so auto scaling and Terraform do not work against each other. For a fixed
  number set `min` and `max` to the same.
- **By time:** `schedules` set another `min` and `max` at a time, such as more in the morning and less at night. They stay until the next schedule. A higher `min` works at once, without waiting for load,
  and a lower `max` takes units away. `expression` is `cron(...)` with six fields, `rate(...)` or `at(...)` for one time.
  `start_time` and `end_time`, in UTC, limit a schedule to some weeks, such as a sale.
- `wait_after_adding_seconds` and `wait_after_removing_seconds` are pauses after a change. AWS does not wait without them. A pause after removing keeps a load that goes up and down from changing the table again and again.
- Terraform does not set back what a schedule changed. A new `min` or `max` makes the scaling again with the normal limits, until the next schedule runs. The units of the table stay as they are.
- **From on-demand to provisioned:** Terraform starts the table with 1 unit, and auto scaling lifts it to `min` some minutes later. Until
  then AWS refuses most requests. For a table in use, change it with the AWS CLI first, then set `capacity.mode` and apply:

  ```bash
  aws dynamodb update-table --table-name <name> --billing-mode PROVISIONED \
    --provisioned-throughput ReadCapacityUnits=<n>,WriteCapacityUnits=<n>
  ```

  With global indexes add `--global-secondary-index-updates` with the units of each index.
- To take limits away: set `max_read_units` and `max_write_units` to `-1`, apply, then remove both inputs. If you leave `-1`, the plan can
  show a change every time.
- AWS lets you go from provisioned to on-demand at most four times in 24 hours.

### Copies in other Regions

| | Without `strong_consistency` | With `strong_consistency` |
| --- | --- | --- |
| Regions | As many as you want | Exactly three: two copies, or one copy and `witness_region` |
| A read in another Region | Can be some seconds old | The newest data, when the app asks for it with `ConsistentRead` |
| Two Regions change an item at once | The last one wins | The second one gets an error and tries again |
| A Region fails | The last seconds can be missing | No write is lost |
| Speed of writes | As one table | Slower: another Region must answer first |
| Not possible | | `ttl`, `local_indexes`, transactions |

- AWS copies data, indexes, limits and `ttl`. This module gives each copy its own key, tags, protection, backup and policy.
- With `strong_consistency` **apply twice**: the provider turns on the deletion protection of the copies only in the second apply.
- Strong consistency works only in [15 Regions](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/global-tables-mrsc.html).
- `point_in_time_recovery.days` counts for the first Region. Copies always keep 35 days.
- **Only in the first Region:** `kinesis_stream`, `contributor_insights`, `alarms`, `alerts` and `stream.reader_arns`.
- Use a key of each Region. AWS says all copies must have the same kind of key, so `encryption` counts for all.
- Without `strong_consistency` AWS copies through the stream, so a stream is always on.

### Who can use the table

A caller needs two rights: one on the table, one on the key.

| Caller | On the table | On your KMS key |
| --- | --- | --- |
| Role of this account | `reader_policy_json` and `writer_policy_json` | In both outputs |
| Role of another account | `reader_arns` or `writer_arns`, **and** an IAM policy in its account | `kms:Decrypt` in the key policy, **and** in its IAM policy |
| Everybody in the organization | `policy_statements` with `aws:PrincipalOrgID`, and an IAM policy | The same condition in the key policy |
| A Lambda function that reads the stream | `stream_reader_policy_json`; from another account `stream.reader_arns` | In the output |

- An app in another account uses the ARN of the table in place of its name, and cannot use PartiQL. The owner of the table pays.
- With `encryption = "aws_key"` nobody needs a right on a key.
- A writer cannot read. An app that does both gets both.
- **Allow does not take rights away.** An admin of the account can still read the table. To stop that, write a Deny in
  `policy_statements`.

### Key policy

DynamoDB uses the key with the rights of the caller. The normal policy of `security/kms` is enough inside the account.

| Who | Needs on the key |
| --- | --- |
| Who reads or writes items | `kms:Decrypt` |
| The role that runs Terraform | `kms:DescribeKey`, `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:CreateGrant`; also on the keys of the copies |

**Never delete or turn off the key of a table.** The table cannot be used at once, and after 7 days AWS turns it into a backup that needs the
same key.

The condition `kms:EncryptionContext:aws:dynamodb:tableName` limits a right to one table, as the policy outputs do.

### Fill a new table

`import_from_s3` and `restore` count **only when the table is created**. Terraform ignores them later, so you can remove them.

1. **First apply:** AWS makes the table with its data, but without deletion protection, tags, stream and table class.
2. **Apply again.** Now the table is protected.
3. Only after that add `replicas`, `stream.reader_arns` and roles that use `stream_reader_policy_json`.

- **S3:** the role that runs Terraform needs the rights to read the bucket. A CSV file must have the names of the attributes in its
  first line. **One bad line makes the apply fail**, see [What can fail](#what-can-fail). It cannot be used with `local_indexes`.
- **Restore:** write the same `partition_key`, `sort_key`, `local_indexes` and `capacity.mode` as in the source. If a key or local index
  is different, the apply stops with an error, and the restored table stays. A backup never goes into a table that exists: restore into a
  new one, look at the data, then let the app use it.
- For a table that exists use *bulk put items* of AWS, see [What this module cannot set](#what-this-module-cannot-set).

### Items from Terraform

`items` writes a few important items together with the table, such as which team owns a cluster.

```hcl
items = {
  shop-prod = jsonencode({ cluster = "shop-prod", team = "platform", max_replicas = 10, regions = ["ap-south-1"] })
}
```

- The module writes the types of DynamoDB for you: text, numbers, `true` and `false`, `null`, and lists or maps of these, one level deep. Sets and binary values are for the app.
- **An item that exists already stops the apply**, so nothing is overwritten by accident. Remove it, or import it.
- Terraform owns the whole item. What an app changes in it goes back at the next apply, and what an app adds is deleted. Do not use `items` for data that the app writes.
- Taking an entry away deletes the item. Another key deletes it and makes a new one.
- With `ttl`, do not give such an item an end time: it would come back at each apply.
- **Items are in the Terraform state.** No secrets and no personal data.
- The role that runs Terraform needs `dynamodb:PutItem`, `GetItem`, `UpdateItem` and `DeleteItem`, and `kms:Decrypt` on your key.

### Zero-ETL

AWS can copy the table into a data lake or a warehouse and keep the copy up to date. The copy is made there, and the table only needs `point_in_time_recovery`, a key that is not `aws/dynamodb`, and a statement in `policy_statements`:

| Copy to | Made by | Service in the statement |
| --- | --- | --- |
| S3 Tables or files in S3 | [`zero_etl` of `analytics/glue`](../../analytics/glue/README.md#zero-etl) | `glue.amazonaws.com` |
| Redshift | [`integrations` of `analytics/redshift`](../../analytics/redshift/README.md#zero-etl) | `redshift.amazonaws.com` |

The actions are `dynamodb:DescribeTable`, `dynamodb:ExportTableToPointInTime` and `dynamodb:DescribeExport`. With the last one the statement has the resource `*`, as AWS writes it, because an export has an ARN of its own. In the policy of a table this means only this table.

### Save the table to S3

An export is a single action, so it is not in this module. One time:

```bash
aws dynamodb export-table-to-point-in-time --table-arn <arn> --s3-bucket <bucket> --export-format DYNAMODB_JSON
```

For each night use `integration/eventbridge/scheduler`, which can call this action. The backup must be on.

### Prepare for a peak

A new table takes 12,000 reads and 4,000 writes a second at once. AWS raises this by itself with the load. Before a big sale you can raise it
one time; it costs money once. It is not an input, because the provider would later delete an index when AWS has raised its value.

```bash
aws dynamodb update-table --table-name <name> --warm-throughput ReadUnitsPerSecond=30000,WriteUnitsPerSecond=10000
```

A global index needs the same, with `--global-secondary-index-updates`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `reader_arns`, `writer_arns` or `policy_statements`, see [Who can use the table](#who-can-use-the-table) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | `replicas`, in the same account |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_dynamodb_table` | `name` | `application`, `environment`, `name`, or `table_name` |
| | `hash_key`, `range_key`, `attribute` | `partition_key`, `sort_key`, and the keys of all indexes |
| | `global_secondary_index`, `local_secondary_index` | `global_indexes`, `local_indexes` |
| | `billing_mode`, `read_capacity`, `write_capacity`, `on_demand_throughput` | `capacity` |
| | `table_class`, `ttl` | Same name |
| | `warm_throughput`, also of an index | Not used, see [Prepare for a peak](#prepare-for-a-peak) |
| | `deletion_protection_enabled`, `point_in_time_recovery` | `deletion_protection`, `point_in_time_recovery` |
| | `server_side_encryption` | `encryption`, `kms_key_arn` |
| | `replica`, `global_table_witness` | `replicas`, `strong_consistency` |
| | `stream_enabled`, `stream_view_type` | `stream` |
| | `import_table` | `import_from_s3`, without `header_list`: the provider loses the order of the columns |
| | `restore_*` | `restore`, without `restore_source_name`: the ARN says the same |
| | `tags` | `tags` plus the governance tags |
| | `global_secondary_index.hash_key`, `range_key` | Deprecated. The module uses `key_schema` |
| `aws_dynamodb_resource_policy` | `policy` | `reader_arns`, `writer_arns`, `policy_statements`, `stream.reader_arns` |
| | `confirm_remove_self_resource_access` | Not used: it lets you lock yourself out |
| `aws_dynamodb_kinesis_streaming_destination` | All | `kinesis_stream` |
| `aws_dynamodb_contributor_insights` | All | `contributor_insights` |
| `aws_dynamodb_table_item` | `item`, `hash_key`, `range_key`, `table_name` | `items`, and the keys and name of the table |
| All | `region` | Not an input: the Region of the provider. The module sets it for the policies of copies |

### Not covered

| Left out | Reason |
| --- | --- |
| `aws_dynamodb_global_table` | **Old.** It is for global tables of 2017, which AWS calls legacy. `replicas` makes the present ones |
| `aws_dynamodb_table_replica` | The same as `replicas`, and the provider does not allow both |
| `aws_dynamodb_global_secondary_index` | The same as `global_indexes`, and the provider does not allow both. Several new indexes at once would get in each other's way |
| `aws_dynamodb_table_export` | A single action, see [Save the table to S3](#save-the-table-to-s3) |
| `aws_dynamodb_tag` | For tables that somebody else made. This module sets all tags of its own table |
| `customized_metric_specification`, `step_scaling_policy_configuration` | Auto scaling aims at `target_percent` of the units in use, which is the metric that AWS made for this |
| `predictive_scaling_policy_configuration` | AWS supports it only for ECS |
| `resource_label` | Only for metrics of a load balancer |
| `disable_scale_in` | The units would never go down again, and you pay for them all the time |
| `suspended_state` | A pause for an incident. Set it with the AWS CLI |
| `role_arn` of auto scaling | AWS uses its own role for DynamoDB, and ignores another one |
| AWS Backup | The table has its own backup. For copies in another account use `storage/backup` with the ARN of the table |

### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Vector indexes, for search by meaning | Console or `aws dynamodb update-table` | Not together with this module before you tried it: a later apply could change them |
| Copies in another **account** | Console or AWS CLI, see [the tutorial](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/V2globaltables_MA.tutorial.html) | Use `reader_arns` when the other account only needs access |
| Bulk put items: S3 files into a table that exists | `aws dynamodb start-bulk-put-items` | For big loads after the table was made |
| Table class or read limits of one copy | `aws dynamodb update-table` in that Region | Leave them the same everywhere |

### What Terraform does not show

- The present capacity of a provisioned table: auto scaling owns it. Look in the console.

## Security & Compliance Guardrails

- **A changed key or name never replaces the table.** The plan stops and says what to do.
- **Nobody can delete the table by accident.** `deletion_protection` is on, also for each copy. Three inputs need a second apply for it,
  see the top of this page.
- **Never public.** `*` needs a condition on your organization or accounts.
- **The keys are checked before anything is created:** enabled, yours, symmetric, and in the right Region, also for copies.
- **No data in the state, except `items`.** The module reads and writes no other items.
- The scanner `trivy` wants your own key on every table (`AWS-0025`). It is the default here, and `aws_key` is a choice, so the code skips the rule.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On, for the table and each copy. After `import_from_s3`, `restore` or `strong_consistency` only from the second apply on |
| Backup and recovery | Point-in-time recovery, on, 35 days, for the table and each copy. A restore makes a new table. When a table is deleted, AWS keeps a last backup for 35 days |
| KMS encryption | Your key by default, `aws_key` as a choice: a free key that AWS owns. No `off`: AWS always encrypts |
| Encryption in transit | The DynamoDB API uses HTTPS by default |
| Logs | DynamoDB has no log group. CloudTrail records changes, and reads and writes of items only as paid data events |
| Alarms and alerts | `alarms` for metrics and `alerts` for changes, off by default |
| IAM | No role: AWS has its own for scaling and copies. Three policy outputs for your roles |
| Public access | Never |
| High availability | Three zones, managed by AWS. Other Regions with `replicas` |
| Secrets | None |
| Cost | On-demand: requests, storage and backup. Each copy costs as much again. Indexes, streams to Kinesis and insights cost extra. See [prices](https://aws.amazon.com/dynamodb/pricing/) |

### Alarms

Off by default. Each one looks at 5 minutes and fires when two of three are bad.

| Key | Fires at | Default | Exists |
| --- | --- | --- | --- |
| `read_throttles`, `write_throttles` | Refused reads or writes of the table | 1 | Always |
| `system_errors` | Errors of DynamoDB | 5 | Always |
| `index_read_throttles`, `index_write_throttles` | Refused requests of all global indexes together | 1 | With `global_indexes` |
| `read_capacity`, `write_capacity` | Percent of `max` that is used | 90 | With `provisioned` |
| `replication_delay` | Milliseconds until a change is in another Region | 60000 | With `replicas`, without `strong_consistency` |
| `kinesis_delay` | Milliseconds that a change waits for Kinesis | 3600000 | With `kinesis_stream` |

The defaults are our choice, AWS gives none.

### Alerts

Off by default. Each entry sends its events to one SNS topic. `enabled = false` pauses it.

| Event | When |
| --- | --- |
| `deleted` | The table was deleted |
| `backup_changed` | Point-in-time recovery was turned on, off or changed |
| `policy_changed` | The policy of the table was changed or removed |
| `changed` | Any other setting, also by auto scaling. Not in the default |

- They need a CloudTrail trail in this Region. The topic and its key must allow `events.amazonaws.com`, as in the complete example.
- They also come when Terraform makes the change. They do not see calls for a copy in another Region.
- The AWS table of CloudTrail events lacks `UpdateContinuousBackups` and the policy calls. An [example of AWS](https://github.com/aws-samples/sample-adlytics-ai/blob/main/infra/lib/constructs/agent-quality/record-integrity.ts) catches
  `UpdateContinuousBackups` in the same way, by `tableName`.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `orders` uses nearly every input: indexes, limits, a copy in Ireland, streams, a partner account, alarms and alerts.
2. `sessions` has provisioned capacity with auto scaling, and the free key of AWS.
3. `payments` loses no write when a Region fails.
4. `products` is filled from S3, `orders_of_monday` comes from a backup.
5. `orders_app` is the role of an app that reads, writes and follows the changes.

**Apply twice**, because of `payments`, `products` and `orders_of_monday`.

The roles of the partner, the Kinesis stream, the bucket and the table `shop-prod-old-orders` must exist before. All IDs are
placeholders.

These cannot be combined: `replicas` with `provisioned`, `strong_consistency` with `ttl` or `local_indexes`, `import_from_s3` with
`restore` or `local_indexes`, `max_read_units` with `provisioned`, and `kms_key_arn` with `aws_key`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`. A change stops the plan | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. A change stops the plan | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 90 characters. A change stops the plan | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `table_name` | Own name of the table, 3 to 255 characters. A change stops the plan | `string` | `null` | No |
| `partition_key` | `{ name, type = "S" }`. `type` is `S` (text), `N` (number) or `B` (binary). A change stops the plan | `object({...})` | `**Required**` | Yes |
| `sort_key` | `{ name, type = "S" }`. A change stops the plan | `object({...})` | `null` | No |
| `global_indexes` | Index name to `{ partition_keys, sort_keys = [], attributes = null, read_units, write_units, max_read_units, max_write_units }`. `attributes`: `null` copies all, `[]` only the keys | `map(object({...}))` | `{}` | No |
| `local_indexes` | Index name to `{ sort_key, attributes = null }`. Every later change stops the plan | `map(object({...}))` | `{}` | No |
| `capacity` | `{ mode = "on_demand", max_read_units, max_write_units, read = { min, max, target_percent = 70, wait_after_adding_seconds, wait_after_removing_seconds, schedules = { <label> = { expression, timezone = "UTC", min, max, start_time, end_time } } }, write = {...} }`, see [Capacity](#capacity) | `object({...})` | `{}` | No |
| `table_class` | `STANDARD` or `STANDARD_INFREQUENT_ACCESS` | `string` | `"STANDARD"` | No |
| `ttl` | `{ attribute_name, enabled = true }`. To turn it off set `enabled = false` and apply before you remove it | `object({...})` | `null` | No |
| `deletion_protection` | Stops every delete of the table | `bool` | `true` | No |
| `point_in_time_recovery` | `{ enabled = true, days = 35 }` | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the table and its copies | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `replicas` | Region to `{ kms_key_arn, deletion_protection = true, point_in_time_recovery = true }`, see [Copies in other Regions](#copies-in-other-regions) | `map(object({...}))` | `{}` | No |
| `strong_consistency` | `{ witness_region = null }`. `{}` turns it on | `object({...})` | `null` | No |
| `stream` | `{ view_type = "NEW_AND_OLD_IMAGES", reader_arns = {} }`. `{}` turns it on | `object({...})` | `null` | No |
| `kinesis_stream` | `{ arn, time_precision = "MILLISECOND" }` | `object({...})` | `null` | No |
| `import_from_s3` | `{ bucket, key_prefix, bucket_owner, format = "DYNAMODB_JSON", compression = "NONE", csv_delimiter = "," }`. Only for a new table | `object({...})` | `null` | No |
| `restore` | `{ table_arn, date_time }` or `{ backup_arn }`. Only for a new table | `object({...})` | `null` | No |
| `reader_arns` | Label to the ARN of a role, user or account (`:root`) that may read items | `map(string)` | `{}` | No |
| `writer_arns` | Label to the ARN of a role, user or account that may write and delete items | `map(string)` | `{}` | No |
| `policy_statements` | Label to `{ effect = "Allow", actions, principals = [{ type, identifiers }], conditions = [{ test, variable, values }] }` | `map(object({...}))` | `{}` | No |
| `contributor_insights` | `{ enabled = false, mode = "THROTTLED_KEYS", indexes = [] }`. Costs money | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`, see [Alerts](#alerts) | `map(object({...}))` | `{}` | No |
| `items` | Label to one item as JSON, from `jsonencode({...})`, see [Items from Terraform](#items-from-terraform) | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The name again: AWS uses it as the ID | No |
| `arn` | ARN of the table | No |
| `name` | Name of the table, for the settings of your app | No |
| `index_arns` | Index name to its ARN | No |
| `stream_arn` | ARN of the stream, for `event_sources` of `compute/lambda` or a pipe. `null` without a stream | No |
| `replica_arns` | Region to the ARN of the copy | No |
| `replica_stream_arns` | Region to the ARN of the stream of the copy | No |
| `reader_policy_json` | Reads the table, its indexes and copies. For `inline_policies` of `security/iam/role` | No |
| `writer_policy_json` | Writes, changes and deletes items | No |
| `stream_reader_policy_json` | Reads the stream. `null` without a stream | No |
| `alarm_arns` | Alarm key to ARN | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `table_name`, `partition_key`, `sort_key`, `local_indexes` | **The plan stops**, because AWS would need a new, empty table. Keep the old name with `table_name`. For other keys make a second table with a new name, copy the items, change the app, then remove the first one. To replace a table that you do not need: `deletion_protection = false`, apply, then plan with `-replace` |
| `deletion_protection = false` | Apply this alone first, then destroy. The same for a copy. A table that got a copy in `replicas` less than 24 hours ago cannot be deleted yet |
| Keys or `attributes` of a global index | AWS deletes the index and builds it again. **Queries on it fail until it is ready**: add a new index under another name, change the app, then remove the old one |
| The last global index removed | The provider does not remove it, and the plan stops. Delete it with the AWS CLI, as the message says, then apply. An index that uses only the keys of the table or of `local_indexes` stays **without a message**: delete it with the AWS CLI too |
| Type of a key | Cannot change. Use a new table, or a new index name with a new attribute |
| `ttl.attribute_name` | Two applies: first `enabled = false` with the old name, one hour later the new name |
| `ttl = null` while it is on | AWS refuses it. First `enabled = false`, apply, then remove the input |
| `kinesis_stream` | Turned off and on again, up to some minutes. **Changes in between reach no Kinesis stream.** Read them from `stream` |
| Two or more new global indexes | One after another, which can take hours for a big table |
| A Region removed from `replicas`, or a new `kms_key_arn` for it | **The copy is deleted**, and for a new key made again from the first Region |
| All Regions removed from `replicas` | 1. `deletion_protection = false` for each copy, apply. 2. Set `stream = {}`, remove the copies, apply. 3. Now you can remove `stream`. **Without `stream = {}` AWS refuses the apply** |
| `strong_consistency` on a table with copies | First remove all copies as in the line above, then set it together with the new copies |
| `deletion_protection` and `point_in_time_recovery` of a copy at once | The provider changes only the backup. Apply again for the protection |
| `kms_key_arn` | In place, without downtime. Keep the old key while backups need it |
| `aws_key` to `customer_key` with copies | Counts as a new key for each copy, see above |
| `aws_key` to `customer_key`, and the first copy | **In two applies:** first the key, then `replicas`. In one apply AWS refuses it, because of [an error of the provider](https://github.com/hashicorp/terraform-provider-aws/issues/49651) |
| `stream.view_type` | A new stream with a new ARN. Changes that nobody read yet stay in the old one for 24 hours |
| `import_from_s3`, `restore` | No effect after the table is created |
| Entry of `items` removed | Deletes the item. A new key deletes it and makes a new one |

### Move from 3.1.0

The table stays when its name stays the same. `<application>-<environment>-<name>` is the same as before. When `name` was empty, set
`table_name = "<application>-<environment>"`.

| 3.1.0 | Now |
| --- | --- |
| `hash_key`, `range_key`, `attributes` | `partition_key`, `sort_key`. The module finds all attributes by itself |
| `global_secondary_indexes`, `local_secondary_indexes` (lists) | `global_indexes`, `local_indexes` (maps by name) |
| `projection_type`, `non_key_attributes` | `attributes` |
| `billing_mode`, `read_capacity`, `write_capacity`, `on_demand_throughput` | `capacity`. **Set `mode = "provisioned"` when you had it** |
| `pitr_recovery_period_in_days`, `deletion_protection_enabled` | `point_in_time_recovery.days`, `deletion_protection` |
| `stream = { enabled, view_type }` | `stream = { view_type }` |
| `global_table_witness` | `strong_consistency.witness_region` |
| `enable_contributor_insights`, `contributor_insights_index_name` | `contributor_insights` |
| `table_name`, `table_arn` (outputs) | `name`, `arn` |

**Read the plan: it must not destroy or replace `aws_dynamodb_table`.** With insights on, run a second plan afterwards: Terraform turns the old
and the new one off and on without an order.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The plan says that the table `is tainted` | The first apply failed half way, for example at a copy. **The next apply would delete the table with its data** | Repair the cause, run `terraform untaint 'module.<name>.aws_dynamodb_table.this'`, then apply |
| `The table has the partition key ...`, `all attributes must be indexed` | `partition_key`, `sort_key` or a local index is not as in AWS | Write it as it is in AWS. Nothing was changed |
| `deletion protection is enabled` | The apply wants to delete or replace the table | Look why. Only if you really want it: `deletion_protection = false` first |
| `Table already exists` | Another table has this name | `table_name`, or import the table |
| `AccessDeniedException` with KMS in the text | The caller has no right on the key | [Who can use the table](#who-can-use-the-table) |
| `ProvisionedThroughputExceededException`, `ThrottlingException` | Too much load for the table, for an index or for one key | `alarms`, then `contributor_insights` to find the key |
| `Policy contains invalid principal` or `ValidationException` for the policy | A role or user in the policy does not exist | Create it first |
| The import ends with an error | Wrong format, no right on the bucket, or one single bad line | Read the log group `/aws-dynamodb/imports`. The good lines are in the table. To keep them use `terraform untaint` as in the first line, or the next apply deletes the table and imports again |
| `INACCESSIBLE_ENCRYPTION_CREDENTIALS` | The key of the table is off, or will be deleted | Turn it on again within 7 days |
| A copy goes to `REPLICATION_NOT_AUTHORIZED` | Its key is off, or a Deny blocks AWS | Repair it within 20 hours, or AWS cuts the copy off for good. With `strong_consistency` it is lost after 7 days |

### Quotas

400 KB for each item, 20 global and 5 local indexes for each table, 100 listed `attributes` for all indexes, 20 KB for the policy, and
2,500 tables in each Region. See [the limits](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/ServiceQuotas.html).

### Sandbox test

`tests/sandbox` creates a table, adds keys, an index, a policy, alarms and a copy in another Region, removes the copy, changes to provisioned
capacity with pauses and schedules, and restores it into a second table in two applies. It also writes two items with every type of value, changes them and takes them away. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1` and `us-west-2`. The KMS keys stay in "Pending deletion" for 7 days.
- `own_key_no_change` and `provisioned_no_change` must say "No changes". The item `small` has a very small number: if AWS writes it in another way, the plan shows a change there.
- The schedules start in 2035, so none runs, and the pauses only show that AWS keeps them. The items and the schedules cost next to nothing.
- The role `AWSServiceRoleForApplicationAutoScaling_DynamoDBTable` stays and costs nothing.
- The restore can fail when the backup of the new table is not ready yet. Run the test again.
- It does not test another account, S3 import, Kinesis, strong consistency, or if messages arrive.

## AWS References

- DynamoDB: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/Introduction.html>
- Copies: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/GlobalTables.html>
- Strong consistency: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/global-tables-mrsc.html>
- Other accounts: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/rbac-cross-account-access.html>
- KMS: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/encryption.usagenotes.html>
- Metrics: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/metrics-dimensions.html>
- Import from S3: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/S3DataImport.HowItWorks.html>
- Restore: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/PointInTimeRecovery.Tutorial.html>
