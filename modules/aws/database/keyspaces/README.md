# AWS Keyspaces Module

Creates one keyspace in Amazon Keyspaces with its tables, for apps that use Apache Cassandra drivers. There are no servers. It can
also add tables to a keyspace that another call owns, and copy a keyspace to other Regions.

With only the required inputs and one table you get a table that is encrypted with your KMS key, that you can restore to any second
of the last 35 days, and that you pay for each request.

> **Before you change something**
>
> - **A table that is removed or renamed in `tables` is deleted**, and so are all tables when this call is removed.
> - Changes that AWS cannot make in a table **stop the plan**, and the message says what to do. Without this stop, Terraform would delete the
>   table and its backup.
> - If the plan says that a table `will be created` although you had it before, do not apply. [Restore it](#restore-a-table) first.
>
> See [Changes that delete data](#changes-that-delete-data).

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for each app and environment |
| Price while idle | None with capacity by request. You pay for requests and storage |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `keyspace_name` | `database/keyspaces` `id` | Adds tables to the keyspace of another call |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the tables |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a problem with the tables |

## Used by

| Output | Goes to |
| --- | --- |
| `id` | `database/keyspaces` `keyspace_name` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `alarms.create` | `false` | `true` | `true` | `true` |

Tables, keys and `ttl` are the same in every environment. Leave `tables[*].point_in_time_recovery` on in every environment, also in dev: AWS always keeps 35 days, and there is no shorter time. `replica_regions` only in prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| table
  keyspace["aws_keyspaces_keyspace.this[0]"] --> table["aws_keyspaces_table.this[name]"]
  other[Another call of this module] -->|id to keyspace_name, create_keyspace = false| table
  table -->|capacity| scaling["aws_appautoscaling_target and policy.this[name/read, name/write]"]
  keyspace --> types["aws_cloudcontrolapi_resource.type and outer_type[name]"] -->|columns| table
  keyspace -->|replica_regions| copy[Copy in another Region]
  table -->|metrics| alarms["observability/cloudwatch/alarm"] --> sns[Your SNS topic]
  table -->|CloudTrail events| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns
  table -->|reader_policy_json, writer_policy_json| role[security/iam/role]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_keyspaces_keyspace.this[0]` | Not with `create_keyspace = false` | `application`, `environment`, `name`, `keyspace_name`, `replica_regions` |
| `aws_cloudcontrolapi_resource.type["<type>"]`, `aws_cloudcontrolapi_resource.outer_type["<type>"]` | One for each entry. `outer_type` are those that use another one | `types` |
| `aws_keyspaces_table.this["<table>"]` | One for each entry | `tables`, `encryption`, `kms_key_arn` |
| `aws_appautoscaling_target.this["<table>/read"]`, `/write`, and `aws_appautoscaling_policy.this` | For tables with `capacity` | `tables[*].capacity` |
| `aws_appautoscaling_scheduled_action.this["<table>/<read or write>/<label>"]` | One for each schedule | `tables[*].capacity.read.schedules`, `write.schedules` |
| `terraform_data.scaling_limits`, `terraform_data.schedule_limits` | With the scaling. They make it new when `min` or `max` changes. Nothing in AWS | - |
| `module.alarms` | With `alarms.create = true` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

### Names

- The keyspace is `<application>_<environment>_<name>`: Cassandra names have no `-`, so each `-` becomes a `_`.
- AWS allows 48 characters. A longer name fails at plan. Set a shorter `keyspace_name`.
- Keyspaces and tables have only lowercase letters, digits and `_`: with capitals every query would need quotes.
- A name must not start with `system`. Every client may read `system*`, because drivers need these tables.
- Tags, alarms and alerts keep `<application>-<environment>-<name>`.

### Choosing inputs

| You need | Use |
| --- | --- |
| An app that reads, or that reads and writes | `reader_policy_json` or `writer_policy_json` on its role |
| Rows that delete themselves after some time | `ttl = { default_seconds = 86400 }`. With `ttl = {}` only rows with their own time |
| The app decides which write is the last | `client_side_timestamps = true` |
| A value once for all rows of a partition | `static_columns` |
| Several values in one column, such as an address | `types`, see [Types of your own](#types-of-your-own) |
| Steady traffic that you know | `capacity`, see [Capacity](#capacity) |
| Tables of another team in the same keyspace | A second call with `create_keyspace = false` and `keyspace_name = module.<first>.id` |
| The same data near users in other Regions | `replica_regions`, see [Copies in other Regions](#copies-in-other-regions) |
| A message when something is wrong or deleted | `alarms` and `alerts` |

### Tables

| Field | Default | Meaning |
| --- | --- | --- |
| `columns` | Required | Name to type. All columns, also those of the keys |
| `partition_key` | Required | List of columns that decide where a row is stored. Choose columns with many different values |
| `clustering_key` | `[]` | List of `{ name, order }` that sorts the rows in a partition. `order` is `ASC` (default) or `DESC` |
| `static_columns` | `[]` | Columns with one value for the whole partition. Need a `clustering_key` |
| `ttl` | `null` | Turns on Time to Live. **AWS cannot turn it off again**, only the default time can go |
| `client_side_timestamps` | `false` | **AWS cannot turn it off again**, so back to `false` stops the plan |
| `point_in_time_recovery` | `true` | Restore to any second of the last 35 days. `false` deletes the backup at once |
| `capacity` | `null` | `{ read, write }`, each `{ min, max, target_percent = 70, schedules = { <label> = { expression, timezone = "UTC", min, max, start, end } }, wait_after_adding_seconds, wait_after_removing_seconds }`. `null`: you pay for each request |

- **Types:** `ascii`, `bigint`, `blob`, `boolean`, `counter`, `date`, `decimal`, `double`, `float`, `inet`, `int`, `smallint`, `text`,
  `time`, `timestamp`, `timeuuid`, `tinyint`, `uuid`, `varint`, and `list<type>`, `set<type>` and `map<type, type>`
  of them. Use `text` for `varchar`, it is the same.
- A name of `types`, also as `frozen<name>`, see [Types of your own](#types-of-your-own).
- The provider takes no deeper types, such as `list<frozen<address>>` or `frozen<list<text>>`. `tuple` is left out: nobody knows yet in which form AWS
  returns it, and another form would look like a change.
- Key columns cannot be `counter`, `list`, `set`, `map` or a type of your own. A table with a `counter` has only counters next to the key.
- **A new column needs two steps:** write it here and plan. The plan stops and shows an AWS CLI command. Run it, then apply. Why: the provider
  cannot tell a new column from a renamed one, and after a rename it deletes the table in the next run.
- A column that somebody adds with CQL stops the plan until it is here too.

### Types of your own

A [user-defined type](https://docs.aws.amazon.com/keyspaces/latest/devguide/udts.html) groups fields, so that one column can hold for example a whole address:

```hcl
types = {
  address   = { street = "text", city = "text" }
  addresses = { list = "list<frozen<address>>" }
}

tables = {
  customers = {
    columns       = { id = "uuid", home = "address", others = "frozen<addresses>" }
    partition_key = ["id"]
  }
}
```

| Where | What works | What does not |
| --- | --- | --- |
| A column of `tables` | `address` and `frozen<address>`, if the name has no `_` | `list<frozen<address>>`, and names with `_`. The provider refuses them. **Put the list into a type**, as `addresses` above |
| A field of `types` | All types of a column but `counter`, `frozen<address>`, and collections of them. A collection in a collection must be `frozen` | A type in a type in a type. AWS allows 8 levels, the module one: add deeper ones with `CREATE TYPE` in CQL |

- `address` lets an app change one field. `frozen<address>` is always written as a whole.
- **AWS cannot change a type.** Other fields delete the type and make it again. AWS refuses to delete a type that a table or another type uses, so the apply fails and no data is lost. Add a type with a new name for new columns.
- **Recovery:** a table can be restored [only with the same type](https://docs.aws.amazon.com/keyspaces/latest/devguide/PointInTimeRecovery_HowItWorks.html#howitworks_backup_udt). A type that was deleted and made again counts as another one, also with the same fields: restore the table into another keyspace then.
- A new type for a table that exists: apply `types` first, then add the column. The plan stops for each new column, and would not make the type.
- If a type that used no other one now uses one, the first apply can say that it exists already. Apply again.
- Types and the tables that use them belong into the same call. Types are free, and they are copied with `replica_regions`.
- There are [quotas](https://docs.aws.amazon.com/keyspaces/latest/devguide/quotas.html#quotas-udts): 256 types in a Region, 50 for a table, and 100 tables for a type.

The provider has no resource for types, so the module makes them through Cloud Control (`AWS::Cassandra::Type`). Who applies needs `cassandra:Create`, `cassandra:Drop` and `cassandra:Select` on the keyspace and on `system*`, with
`replica_regions` also `cassandra:CreateMultiRegionResource`, `cassandra:DropMultiRegionResource` and `cassandra:SelectMultiRegionResource`, and for Cloud Control `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and
`DescribeType`. Types have no ARN and no tags, so a right always counts for the whole keyspace.

Not confirmed without AWS: that AWS returns the type of a column as it was given, such as `frozen<address>`. If it does not, the plan stops and shows the other form. The sandbox test looks at it.

### Changes that delete data

| Change | Effect |
| --- | --- |
| A table removed or renamed in `tables` | **Deletes the table** |
| `create_keyspace` from `true` to `false`, or this call removed | **Deletes the keyspace and all tables**, also those of other calls |
| A table was deleted outside Terraform, and the plan says `will be created` | **An apply makes it empty, and its backup is lost.** Do not apply. [Restore it](#restore-a-table) first |
| `partition_key`, `clustering_key`, `static_columns`, a column removed, renamed or with another type, `client_side_timestamps` back to `false` | The plan stops. AWS cannot do it in the same table |
| A new column, `client_side_timestamps = true` | The plan stops and shows an AWS CLI command. Run it, then apply |
| Another name of the keyspace, also through `application`, `environment` or `name` | The plan stops. Keep the old name with `keyspace_name` |
| `capacity` added or removed, `replica_regions` | The plan stops and says what to do |
| `encryption`, `kms_key_arn`, `point_in_time_recovery`, `ttl`, `min` and `max` of `capacity`, `tags` | In place, no data is lost |

- **Why a replaced table is lost for good:** the new table has the same name, and AWS then no longer restores the old one. A table that is only
  deleted can be restored for 35 days, see [Restore a table](#restore-a-table).
- You really want a new, empty table? `terraform plan -replace='module.<call>.aws_keyspaces_table.this["<table>"]'` opens the stop.
- To change a key without loss, add a second table with a new name, copy the rows, change the app, then remove the first table.
- Look for `must be replaced` in each plan. AWS has no deletion protection for Keyspaces.
- To protect a table, take `cassandra:Drop` and `cassandra:DropMultiRegionResource` away from the people and pipelines that never
  delete tables, with a Deny in their policy or permissions boundary.

### Capacity

| | Without `capacity` (default) | With `capacity` |
| --- | --- | --- |
| You pay for | Each request | The units each second, also when nobody uses them |
| Limit | Double the last peak at once, more within about 30 minutes | `max` |
| Scaling | AWS | Application Auto Scaling keeps the use near `target_percent` (20 to 90) |
| Works with `replica_regions` | Yes | No, the plan stops |

- AWS changes the units between `min` and `max`. Terraform ignores that (`ignore_changes`), so a plan never sets them back.
- For a fixed capacity, use the same `min` and `max`.
- **By time:** `schedules` set another `min` and `max` at a time, such as more in the morning and less at night. They stay until the next schedule. A higher `min` works at once, without waiting for load,
  and a lower `max` takes units away. `expression` is `cron(...)` with six fields, `rate(...)` or `at(...)` for one time.
  `start` and `end`, in UTC such as `2027-11-20T00:00:00Z`, limit a schedule to these dates.
- **Waiting time:** AWS changes the units again as soon as it wants. `wait_after_removing_seconds = 300` keeps them for the next peak, and `wait_after_adding_seconds` slows the way up.
- Terraform does not set back what a schedule changed. A new `min` or `max` makes the scaling again with the normal limits, until the next schedule runs. The units of the table stay as they are.
- **To add or remove `capacity` later**, the plan stops and shows an AWS CLI command. Run it, then apply again. The table and its data
  stay. Why: the provider cannot change the mode and leave the units to the scaling at the same time.
- AWS allows the change back to paying for each request only once in 24 hours, and not in the first 24 hours of a table.
- There is no auto scaling in `me-central-1` (UAE), so the plan stops there.

### Copies in other Regions

`replica_regions = ["eu-west-1"]` makes a keyspace that every listed Region can read **and write**. AWS copies each write in about a
second. If two Regions change the same row, the last write wins.

- **Only with `encryption = "aws_key"`.** AWS does not support customer managed keys for copied tables.
- **Only without `capacity`.** AWS supports it, but the provider cannot send it.
- Client-side timestamps are on for every table. AWS needs them.
- `ttl` must be right from the start. AWS cannot change it on a copied table.
- Terraform shows and changes only the own Region. New tags and a new `point_in_time_recovery` reach only the tables there.
- At most 5 Regions, a limit of the provider. Not in the GovCloud and China Regions. A Region that is off by default must be on.

The provider would delete the keyspace to change the Regions, so this module stops the plan. **Add a Region like this:**

1. Set `encryption = "aws_key"` and remove `capacity`, if the tables have them, and apply.
2. Run this with **all** Regions, also the old ones. AWS copies the data and takes a price for each GB:

   ```bash
   aws keyspaces update-keyspace --keyspace-name <name> --client-side-timestamps '{"status": "ENABLED"}' \
     --replication-specification '{"replicationStrategy": "MULTI_REGION", "regionList": ["us-east-1", "eu-west-1"]}'
   ```

3. Wait until `aws keyspaces get-keyspace` says `ACTIVE` for each Region.
4. Set `replica_regions` here **and in every call that adds tables** to this keyspace. Without it the plan of that call
   stops. Apply.

AWS cannot remove a Region from a keyspace.

### Who can use the tables

| Reader or writer | How |
| --- | --- |
| Role of this account | `reader_policy_json` or `writer_policy_json` in `inline_policies` of `security/iam/role` |
| Another account | It takes a role of **this** account that has one of these policies (`trusted_principals`). Keyspaces has no resource policy |
| App in a VPC without internet | An interface endpoint for `com.amazonaws.<region>.cassandra` with `network/vpc-endpoint`, port 9142 |

- Both policies also read `system*`. Every driver reads these tables when it connects. They have names and
  settings of keyspaces and tables, but no rows.
- The writer reads too. It cannot create, change or delete a table.
- With a VPC endpoint, the role also needs `ec2:DescribeNetworkInterfaces` and `ec2:DescribeVpcEndpoints` on `*`, so that the driver
  finds all addresses. The complete example has it.
- Apps connect to `cassandra.<region>.amazonaws.com:9142` with TLS and the SigV4 plugin of their driver, and write with
  `LOCAL_QUORUM`.

### Key policy

Keyspaces uses the key with the rights of the caller. The key of `security/kms` lets IAM policies of the account decide, so these
rights can be in the IAM policy of the role. Limit them with the condition `kms:ViaService` = `cassandra.*.amazonaws.com`. The `*` for
the Region is needed.

| Who | Needs on the key |
| --- | --- |
| The role that runs Terraform | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey`, `kms:CreateGrant` |
| A reader or writer | `kms:Decrypt`. Both policy outputs have it |

- Keyspaces makes a grant on the key for each table. If you revoke it, AWS cannot use the table.
- **If the key is disabled or will be deleted, nobody can read the tables, and after 7 days AWS deletes them.** AWS then keeps a
  backup for 35 days, which needs the same key.
- AWS describes the right of the caller, but its own example of the CloudTrail event shows the service. If readers need `kms:Decrypt`
  is therefore not confirmed.

### Restore a table

```bash
aws keyspaces restore-table --source-keyspace-name <keyspace> --source-table-name orders \
  --target-keyspace-name <keyspace> --target-table-name orders_restored --restore-timestamp 2026-12-24T10:00:00Z
```

1. A restore always makes a new table. A deleted table can only go back to the time when it was deleted: leave out the time.
2. **Do not create a new table with the old name first.** Remove the table from `tables` before the next apply.
3. Add `orders_restored` to `tables`, and import it: `import { to = module.<call>.aws_keyspaces_table.this["orders_restored"], id = "<keyspace>/orders_restored" }`.
4. Tags, alarms and IAM rights are not restored. The apply makes them. Change the name in the app.

It takes 20 minutes or more, also for a small table. A copied table needs recovery in all its Regions, and a target with the same Regions.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | A role of this account that the other account may take, see [Who can use the tables](#who-can-use-the-tables) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | `replica_regions`, see [Copies in other Regions](#copies-in-other-regions) |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_keyspaces_keyspace` | `name` | `application`, `environment`, `name`, or `keyspace_name` |
| | `replication_specification` | `replica_regions` |
| | `timeouts` | Always 10 minutes. The default of 1 minute is short for copies |
| `aws_keyspaces_table` | `keyspace_name` | The keyspace of this call, or `keyspace_name` |
| | `table_name`, `schema_definition` | The key of `tables`, `columns`, `partition_key`, `clustering_key`, `static_columns` |
| | `capacity_specification` | `capacity`, with `min` as the first units |
| | `default_time_to_live`, `ttl` | `ttl` |
| | `client_side_timestamps`, `point_in_time_recovery` | Same name |
| | `encryption_specification` | `encryption`, `kms_key_arn` |
| | `comment`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_appautoscaling_target` | `min_capacity`, `max_capacity`, and the names of the table | `capacity` |
| | `role_arn`, `suspended_state` | Not used, see [Not covered](#not-covered) |
| `aws_appautoscaling_scheduled_action` | `schedule`, `timezone`, `scalable_target_action` | `capacity.*.schedules` |
| | `start_time`, `end_time` | `start`, `end` of a schedule |
| `aws_appautoscaling_policy` | `target_tracking_scaling_policy_configuration` | `capacity.*.target_percent` |
| | `scale_out_cooldown`, `scale_in_cooldown` | `capacity.*.wait_after_adding_seconds`, `wait_after_removing_seconds` |
| | `disable_scale_in`, `customized_metric_specification`, `resource_label`, `step_scaling_policy_configuration`, `predictive_scaling_policy_configuration` | Not used, see [Not covered](#not-covered) |
| All | `tags` | `tags` plus the governance tags |
| | `region` | Not an input: the Region of the provider |

### Not covered

| Left out | Reason |
| --- | --- |
| `role_arn`, `schema` and `type_version_id` of a type | It is made with the rights of the person who applies, and the provider reads the current version of the type |
| `comment` of a table | **Every change of the text would delete the table.** Use `tags` |
| `timeouts` of a table | 10 and 30 minutes are the default |
| `disable_scale_in` | Units that AWS added would stay and cost money. A schedule with a higher `min` keeps them for a time |
| `customized_metric_specification`, `step_scaling_policy_configuration`, `predictive_scaling_policy_configuration` | `target_percent` follows the use of the units, which is the number that counts here. `schedules` are for a load that you know before |
| `resource_label` | Only for metrics of a load balancer |
| `role_arn` of the scaling | It is always the role of AWS |
| `suspended_state` | A pause for an incident. A schedule with the same `min` and `max` holds the number |
| `varchar` | The same as `text`. It is not confirmed which name AWS returns, and another name would look like a change |

### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Change data capture (CDC) streams | `aws keyspaces update-table --cdc-specification` | A plan does not show it. A replaced table loses it |
| Warm throughput (pre-warming) | `aws keyspaces update-table --warm-throughput-specification` | Before a big import or event. It costs once |
| Columns with `frozen<...>` around a collection, `list`, `set` or `map` of your own type, and tuples | `CREATE TABLE` in CQL | Such a table cannot be in `tables`. For the first two put the collection into a type of `types` |
| Provisioned capacity of copied tables, also for each Region | `aws keyspaces create-table` with `--replica-specifications` and `--auto-scaling-specification` | Stay without `capacity` |
| Add a Region | `aws keyspaces update-keyspace` | See [Copies in other Regions](#copies-in-other-regions) |
| Change the capacity mode while AWS scales | `aws keyspaces update-table` | See [Capacity](#capacity) |
| Partitioner of the account | CQL, see [this page](https://docs.aws.amazon.com/keyspaces/latest/devguide/working-with-partitioners-change.html) | Leave the default |

### What Terraform does not show

- The units that the auto scaling has set, and who uses the tables.
- Settings of the tables in other Regions, streams and warm throughput.
- `ttl` that was removed here: AWS keeps it on, and **each plan shows the change again**. Leave `ttl = {}`.

## Security & Compliance Guardrails

- **Changes stop at plan when Terraform would replace a table for them.** Only a table or call that you remove is deleted.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **Least privilege:** the policies name only the tables of this call. The one wildcard is `system*`, which AWS requires.
- Names of keyspaces, tables and columns, and tags, are not secret. Never write personal data there.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none. A deleted table with point-in-time recovery can be restored for 35 days, a replaced one cannot. `alerts` tells you |
| Backup and recovery | Point-in-time recovery is on by default, always 35 days. AWS Backup does not support Keyspaces |
| KMS encryption | Your key by default, `aws_key` as a choice and with `replica_regions`. No `off`: AWS always encrypts |
| Encryption in transit | Keyspaces takes only TLS 1.2 or newer |
| Logs | Keyspaces writes no log to CloudWatch Logs. CloudTrail records changes, and reads and writes of rows if your trail has data events for `AWS::Cassandra::Table` |
| Alarms and alerts | Both, off by default |
| IAM | No role. `reader_policy_json` and `writer_policy_json` name only these tables. AWS makes its own roles for scaling and copies |
| Public access | The endpoint of AWS is public, like that of every AWS service, but each request needs a signature of IAM. There is no switch |
| High availability | Three copies in more than one zone, managed by AWS. Copies in other Regions with `replica_regions`, off by default |
| Secrets | None. Use roles, not the service-specific passwords of IAM users |
| Cost | Without `capacity` you pay for requests, storage and backup. `ttl` deletes old rows, and each delete has a price |

### Alarms

Off by default. `create = true` makes them for every table, with the key `<table>_<alarm>`.

| Alarm | Goes off when | Default |
| --- | --- | --- |
| `read_throttles`, `write_throttles` | AWS refuses requests because the capacity is used up | 10 in 5 minutes |
| `hot_partitions` | One partition gets too much traffic | 10 in 5 minutes |
| `connection_limit` | A connection has more than 3000 requests a second | 10 in 5 minutes |
| `system_errors` | Keyspaces has errors of its own | 5 in 5 minutes |
| `user_errors` | Clients send wrong requests | 10 in 5 minutes |
| `read_units`, `write_units` | The table uses more units a second (average of 5 minutes) | 90 percent of `max` with `capacity`. Without it, only with an entry in `thresholds` |
| `replication_latency` | A write needs too long to another Region | 60000 milliseconds. Only with `replica_regions` |

- `disabled` and `thresholds` take `system_errors` for all tables, or `orders_system_errors` for one. One table wins over all, and
  `disabled` wins over `thresholds`.
- The alarms see only the requests of their own Region.
- AWS does not say which values the dimension `Operation` has, so the alarms use Metrics Insights queries that add them up.
- **AWS allows 200 alarms with Metrics Insights in a Region**, for all modules together. Each table uses 7 of them, 8 with `replica_regions`. With
  many tables turn some off with `disabled`.
- AWS writes that `UserErrors` counts for the whole account, but lists it for each table. Which one is right is not confirmed.
- `ReplicationLatency` has no keyspace, so a table with the same name in another keyspace counts too.

### Alerts

Off by default. Each entry sends its events to one SNS topic. `enabled = false` pauses it.

| Event | When |
| --- | --- |
| `table_deleted` | A table of this call is deleted, also by Terraform |
| `table_changed` | Somebody changes a column, a setting or a tag. Changes by the auto scaling are left out |
| `keyspace_deleted` | The keyspace is deleted. AWS deletes its tables with it |
| `keyspace_changed` | A Region changes |

- **You need a CloudTrail trail in this Region.** Without it nothing arrives.
- The topic must allow `events.amazonaws.com`, and so must its key. The complete example shows both.
- A change that somebody makes in another Region of a copied keyspace is an event there, not here.
- Calls of the AWS CLI and Terraform arrive [under the CQL name](https://docs.aws.amazon.com/keyspaces/latest/devguide/logging-using-cloudtrail.html): `UpdateTable` is `AlterTable`. The API also calls its fields
  [`keyspaceName` and `tableName`](https://docs.aws.amazon.com/keyspaces/latest/APIReference/API_UpdateTable.html), as the events do.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 Keyspaces was in none of
the AWS lists of retired services, and no argument in use was deprecated in the provider.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `orders` uses your key and has three tables: `orders` with every field of the schema and two types of its own, `stock` with fixed limits for its capacity, and
   `carts`, which forgets each cart after 7 days. It has alarms and two alerts.
2. `reports` adds a table to the same keyspace, from its own call.
3. `sessions` has a copy in Ireland, so it uses the key of AWS.
4. `app_role` writes orders and sessions and reads reports. `partner_role` lets a role of another account read the reports.

`replica_regions` cannot be combined with `customer_key` or `capacity`, so `sessions` is its own call. The role `reporting` in the other
account must exist before the first apply. All IDs are placeholders.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Starts with a letter, then lowercase letters, digits and `-`. A change stops the plan, unless `keyspace_name` is set | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. A change stops the plan, unless `keyspace_name` is set | `string` | `**Required**` | Yes |
| `name` | Last part of the name. A change stops the plan, unless `keyspace_name` is set | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46, without empty values. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `keyspace_name` | Own name of the keyspace, at most 48 lowercase letters, digits and `_`. A change stops the plan | `string` | `null` | No |
| `create_keyspace` | `false` adds the tables to the keyspace `keyspace_name` that exists already. **From `true` to `false` deletes all tables** | `bool` | `true` | No |
| `replica_regions` | Other Regions with a copy, at most 5. Needs `aws_key` and no `capacity`. See [Copies in other Regions](#copies-in-other-regions) | `set(string)` | `[]` | No |
| `encryption` | `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `types` | Type name to its fields, `{ <field> = "<type>" }`, see [Types of your own](#types-of-your-own) | `map(map(string))` | `{}` | No |
| `tables` | Table name to its fields, see [Tables](#tables). **A removed table is deleted**, see [the list](#changes-that-delete-data) | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`, see [Alerts](#alerts). `events` is all four by default | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the keyspace, for the app, and for `keyspace_name` of another call of this module | No |
| `arn` | ARN of the keyspace | No |
| `table_arns` | Table name to ARN, for `resources` in policies of `security/iam/role` | No |
| `replica_arns` | Region to the ARN of the keyspace there | No |
| `replica_table_arns` | Region to table name to the ARN there, for `resources` in policies of `security/iam/role` | No |
| `reader_policy_json` | Reads the tables of this call. For `inline_policies` of `security/iam/role` | No |
| `writer_policy_json` | Reads and writes the tables of this call. For `inline_policies` of `security/iam/role` | No |
| `alarm_arns` | Alarm key `<table>_<alarm>` to ARN, for a composite alarm | No |

## Lifecycle and Recreation

[Changes that delete data](#changes-that-delete-data) has every change that deletes something. More rules:

- The encryption of a table can change 4 times in 24 hours, and then once every 6 hours. Back to `aws_key` always works.
- `point_in_time_recovery` off and on again starts with an empty backup.
- A destroy deletes all tables without a question. Tables with recovery can be restored for 35 days.
- A table that was made with CQL can be imported with `<keyspace>/<table>`. Write its schema first. The plan stops when it is
  not the same.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `Table ... is PAY_PER_REQUEST in AWS`, or `PROVISIONED` | `capacity` was added or removed, or somebody changed it by hand | Run the command in the message, or change `capacity` back |
| `replica_regions is ..., but the copies in AWS are ...` | Another list than AWS has | [Copies in other Regions](#copies-in-other-regions) |
| `Table ... has other keys`, `has new columns` or `has client-side timestamps` | The table in AWS and `tables` are not the same, or a call without `replica_regions` adds tables to a copied keyspace | Do what the message says. Nothing was changed |
| The plan creates a table that you had before | Somebody deleted it outside Terraform | Do not apply. [Restore it](#restore-a-table) first |
| `ValidationException` about the key at create | The role that runs Terraform has no right on the key | [Key policy](#key-policy) |
| `ConflictException`, `ResourceInUseException`, or the table waits long | Another change of the same table or keyspace runs | Apply again |
| `Read_Timeout`, `Write_Timeout` or `NoHostAvailable` in the app | No capacity left, a hot partition, or too few connections | The alarms say which one |
| The app cannot connect | No right on `system*`, port 9142 closed, or TLS off | [Who can use the tables](#who-can-use-the-tables) |
| `iam:CreateServiceLinkedRole` denied | First copy or first scaling in the account | Allow it for `replication.cassandra.amazonaws.com` or `cassandra.application-autoscaling.amazonaws.com` |

### Quotas

256 keyspaces and 256 tables for each Region, 40,000 read and 40,000 write units a second for each table, 80,000 of each for all
provisioned tables, and 50 changes of tables at the same time. A row has at most 1 MB, and a partition 3000 read and 1000 write units a
second. The quotas for keyspaces, tables and units can be raised. 200 Metrics Insights alarms for each Region. See
[the quotas](https://docs.aws.amazon.com/keyspaces/latest/devguide/quotas.html).

### Sandbox test

`tests/sandbox` creates a keyspace with the key of AWS, one with types of its own, one with a KMS key, scaling with waiting times and a schedule, alarms, alerts and a role, changes it in place, adds
a table from a second call, and makes a copy in another Region. After each part a second plan must show that no table is replaced. How to
run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1` and `us-west-2`.
- The KMS key stays in "Pending deletion" for 7 days, the backup of the deleted tables for 35 days, and the roles
  `AWSServiceRoleForAmazonKeyspacesReplication` and `AWSServiceRoleForApplicationAutoScaling_CassandraTable` stay.
- The schedule starts in 2035, so it never runs.
- It does not test a client, another account, if messages arrive, or the change of the capacity mode with the AWS CLI.

## AWS References

- Keyspaces: <https://docs.aws.amazon.com/keyspaces/latest/devguide/what-is-keyspaces.html>
- Customer managed keys: <https://docs.aws.amazon.com/keyspaces/latest/devguide/encryption.customermanaged.html>
- Copies in other Regions: <https://docs.aws.amazon.com/keyspaces/latest/devguide/multiRegion-replication_usage-notes.html>
- Recovery: <https://docs.aws.amazon.com/keyspaces/latest/devguide/PointInTimeRecovery_HowItWorks.html>
- Time to Live: <https://docs.aws.amazon.com/keyspaces/latest/devguide/TTL.html>
- Client-side timestamps: <https://docs.aws.amazon.com/keyspaces/latest/devguide/client-side-timestamps.html>
- Capacity modes: <https://docs.aws.amazon.com/keyspaces/latest/devguide/ReadWriteCapacityMode.SwitchReadWriteCapacityMode.html>
- Auto scaling: <https://docs.aws.amazon.com/keyspaces/latest/devguide/autoscaling.html>
- Types: <https://docs.aws.amazon.com/keyspaces/latest/devguide/cql.elements.html>
- IAM: <https://docs.aws.amazon.com/keyspaces/latest/devguide/security_iam_service-with-iam.html>
- Other accounts: <https://docs.aws.amazon.com/keyspaces/latest/devguide/access.cross-account.html>
- VPC endpoints: <https://docs.aws.amazon.com/keyspaces/latest/devguide/vpc-endpoints.html>
- Metrics: <https://docs.aws.amazon.com/keyspaces/latest/devguide/metrics-dimensions.html>
- CloudTrail events: <https://docs.aws.amazon.com/keyspaces/latest/devguide/logging-using-cloudtrail.html>
