# AWS Glue Module

Gets data out of files, databases, streams and other systems, cleans and joins it, checks its quality, and keeps the list of tables. It is the transform part of a data lake with the layers landing, bronze, silver and gold.

Nothing is made by default. A job needs only a label and a script: it then has its own role that may read only that script, runs on at most 2 Arm workers, the smallest number, ends after 60 minutes, and writes encrypted logs that stay for 3 days.

Of the 2 workers one runs the driver and one does the work. Raise `jobs[*].workers` when a job is too slow or runs out of memory. A failed run is not started again until `retries` is above 0.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for the jobs and tables of a data domain, such as orders |
| Price while idle | None. Jobs, crawlers and quality rules cost only while they run |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `jobs[*].access.read_s3` | `storage/s3/standard` `arn` | Where a job reads |
| `jobs[*].access.write_s3` | `storage/s3/standard` `arn` | Where it writes |
| `jobs[*].access.table_buckets[*].arn` | `storage/s3/table` `arn` | Tables in S3 Tables |
| `connections[*].secret.arn` | `security/secrets-manager` `arn` | Login to a database. You write the value |
| `connections[*].network.subnet_id` | `network/vpc` `subnet_ids` | The way to a private database |
| `connections[*].network.security_group_ids` | `network/security-group` `id` | Where the job may connect to |
| `crawlers[*].s3[*].queue.arn` | `integration/sqs` `arn` | New files, in place of a look at all of them |
| `tables[*].kms_key.arn` | `security/kms` `arn` | An own key for one table |
| `linked_databases[*].database` | `analytics/glue` `database_names` | Tables of another account or Region |
| `zero_etl[*].sources[*].dynamodb_table.arn` | `database/dynamodb` `arn` | A table that AWS copies into the lake |
| `zero_etl[*].table_bucket.arn` | `storage/s3/table` `arn` | Where the copy goes |
| `kms_key_arn` | `security/kms` `arn` | Encrypts files, logs and bookmarks |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a failed job |

## Used by

| Output | Goes to |
| --- | --- |
| `crawler_names` | `analytics/pipeline` `stages[*].steps[*].glue_crawler.name` |
| `database_names` | `analytics/firehose` `destination.s3.format.database`, `analytics/glue` `linked_databases[*].database` |
| `job_names` | `analytics/pipeline` `stages[*].steps[*].glue_job.name` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `log_retention_in_days` | `3` | `14` | `30` | `90` |
| `jobs[*].workers` | `2` | `2` | `2` | `2` |
| `jobs[*].flex` | `true` | `true` | `false` | `false` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Scripts, tables and quality rules are the same in every environment. All start with 2 workers, the smallest: raise them only for a job that is too slow or out of memory. In dev set `triggers[*].enabled = false` and start jobs by hand, on a small part of the data. Never copy personal data of prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  code["Your pipeline"] -->|script in S3| job["aws_glue_job.this[label]"]
  files[storage/s3/standard] -->|access.read_s3| job
  db["connections"] --> con["aws_glue_connection.this[label]"] --> job
  job -->|access.table_buckets| lake["storage/s3/table: bronze, silver, gold"]
  job -->|access.write_s3| bad["quarantine folder"]
  roles["module.job_roles[label]"] --> job
  crawler["aws_glue_crawler.this[label]"] --> catalog["aws_glue_catalog_database, _table"]
  rules["aws_glue_data_quality_ruleset.this[label]"] --> job
  trigger["aws_glue_trigger.this[label]"] --> job
  job -->|job_names, job_arns| sfn["integration/step-functions, analytics/pipeline"]
  job --> logs["module.job_logs"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_glue_job.this["<label>"]` | One per entry | `jobs` |
| `module.job_roles["<label>"]` ([`security/iam/role`](../../security/iam/role/README.md)) | One per job without `role` | `jobs[*].access`, `managed_policy_arns`, `permissions_boundary_arn` |
| `module.job_logs["<label>/error"]`, `["<label>/output"]` ([`log-group`](../../observability/cloudwatch/log-group/README.md)) | Two per job | `log_retention_in_days`, `encryption` |
| `aws_glue_security_configuration.this[0]` | With jobs or crawlers | `encryption`, `kms_key_arn` |
| `aws_glue_crawler.this["<label>"]`, `module.crawler_roles["<label>"]` | One per entry | `crawlers` |
| `aws_glue_connection.this["<label>"]` | One per entry | `connections` |
| `aws_glue_catalog_database.this["<label>"]` | One per entry | `databases` |
| `aws_glue_catalog_database.link["<label>"]` | Off | `linked_databases` |
| `aws_glue_catalog_table.iceberg["<label>"]`, `.files["<label>"]` | One per entry | `tables` |
| `aws_glue_catalog_table_optimizer.compaction`, `.retention`, `.orphan_files`, `module.optimizer_role[0]` | With Iceberg tables | `tables[*].optimize`, `optimizer_role` |
| `aws_glue_data_quality_ruleset.this["<label>"]` | One per entry | `quality_rules` |
| `aws_glue_workflow.this["<label>"]`, `aws_glue_trigger.this["<label>"]` | One per entry | `workflows`, `triggers` |
| `aws_glue_registry.this[0]`, `aws_glue_schema.this["<label>"]` | When asked | `schemas` |
| `terraform_data.region`, `terraform_data.iceberg_table["<label>"]` | Always, per Iceberg table | Keep the names of roles, and refuse changes that only Iceberg can make |
| `aws_cloudcontrolapi_resource.zero_etl["<target>/<source>"]` | One per source | `zero_etl[*].sources` |
| `aws_cloudcontrolapi_resource.zero_etl_target["<target>"]`, `module.zero_etl_roles["<target>"]` | One per target. The role not with `role` | `zero_etl` |
| `aws_cloudcontrolapi_resource.zero_etl_source["<connection>"]`, `module.zero_etl_source_role[0]` | With sources that use a connection | `zero_etl_source_role` |
| `module.alarms`, `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | Off | `alarms`, `alerts` |

### Choosing inputs

| You need | Use |
| --- | --- |
| Read files, a database or an API, change it and write tables | `jobs` |
| Data that never stops, from Kinesis or Kafka | `jobs` with `type = "streaming"` |
| Files into tables without own code | `analytics/firehose` |
| Tables of DynamoDB, or objects of Salesforce, SAP, ServiceNow or Zendesk in the lake, without a job | `zero_etl`, see [Zero-ETL](#zero-etl) |
| The list of tables for files that others write | `crawlers`, or `tables` when you know the columns. `tables` is cheaper and never surprises |
| Bronze, silver and gold | [`storage/s3/table`](../../storage/s3/table/README.md) and `access.table_buckets`. AWS cleans these tables up by itself |
| Iceberg tables in a normal bucket | `tables` with `format = "iceberg"`. `optimize` cleans them up, only in [some Regions](https://docs.aws.amazon.com/glue/latest/dg/regions-optimizers.html): elsewhere set `optimize = { enabled = false }`. **Nothing else may write into `location`**: AWS deletes files there that the table does not know |
| Run jobs in order, only Glue | `workflows` and `triggers`. `after` does not see a job that you started alone, only runs of a trigger |
| Run jobs in order with Lambda, Batch, Athena and others | Step Functions with `job_names` and `job_arns`. Do not also make a trigger for the same job |
| A small script without Spark | `compute/lambda` or `compute/batch`: a Glue job pays for at least 2 workers |
| Arguments that nobody may change when a run starts | `jobs[*].fixed_arguments` |
| SQL only | `analytics/athena` |

These settings are shared by the whole account and Region, so they are **not** here: encryption of the catalog, its resource policy and the admins of Lake Formation (`account-settings/data-catalog`).

### Bronze, silver and gold in S3 Tables

1. Turn on `s3_tables_catalog = { create = true }` once per account and Region, in [`account-settings/s3`](../../account-settings/s3/README.md#s3-tables-catalog). Without it the job does not find the tables.
2. Name the table bucket in the job, and what each job may read and write:

   ```hcl
   access = {
     table_buckets = { lake = { arn = module.lake.arn, read = ["bronze"], write = ["silver"] } }
   }
   ```

3. The key, `lake`, is the name of the catalog in Spark. The module sets all Spark options for it, so the script is only:

   ```python
   import sys
   from awsglue.utils import getResolvedOptions
   from pyspark.sql import SparkSession

   args = getResolvedOptions(sys.argv, ["quarantine"])
   spark = SparkSession.builder.getOrCreate()
   orders = spark.table("lake.bronze.orders").dropDuplicates(["id"])
   orders.filter("id is null").write.mode("append").json(args["quarantine"])
   orders.filter("id is not null").writeTo("lake.silver.orders").append()
   ```

- The namespaces must exist: `namespaces` of `storage/s3/table`. The role may make tables in `write`, and may not delete tables.
- `glue_catalog` is always there too, for Iceberg tables in normal buckets. To make a new table there, set its folder with `LOCATION`, or `spark_conf = { "spark.sql.catalog.glue_catalog.warehouse" = "s3://..." }`.
- **With Lake Formation** on the catalog, also set `access.lake_formation = true`, grant the tables to `job_role_arns`, and set `lake_formation.full_table_access_engines = true` in [`account-settings/data-catalog`](../../account-settings/data-catalog/README.md#lake-formation). The module then asks Spark to use full access to whole tables. For rights on rows and columns add `"--enable-lakeformation-fine-grained-access" = "true"` to `arguments`, with at least 4 workers.

### What a job may use

`access` builds the policy of the role. Nothing is allowed that is not named.

| Field | Gives |
| --- | --- |
| `read_s3`, `write_s3` | Reading, or reading, writing and deleting, in buckets or folders. A folder ends with `/` |
| `table_buckets` | Namespaces of S3 Tables, with the catalog |
| `read_databases`, `write_databases` | Tables of the Glue catalog. A label of `databases` or `linked_databases`, or the name of another database. **The files of the tables need `read_s3` or `write_s3` too** |
| `stream_arns` | Reading Kinesis streams |
| `secret_arns` | Reading secrets. Those of `connections` come by themselves |
| `kms_key_arns` | Keys of buckets, tables, streams and secrets that are not `kms_key_arn` |
| `lake_formation` | Asking Lake Formation for data |
| `statements` | Anything else, such as Amazon MSK with IAM (`kafka-cluster:Connect` ...) or DynamoDB |

The script, `python_files`, `jars`, `temp_folder`, `spark_ui_folder`, the logs, metrics, and the network of `connections` come by themselves.

### Connections

| `type` | `url` | Login |
| --- | --- | --- |
| `JDBC`: PostgreSQL, MySQL, Oracle, SQL Server, Redshift | `jdbc:postgresql://host:5432/db` | `secret` with `username` and `password`. TLS is on |
| `KAFKA` | `host:9096,host:9096` | `secret` with the same keys, for SCRAM. TLS is on |
| `MONGODB` | `mongodb://host:27017/db` | `secret` with the same keys |
| `NETWORK` | None | None. Only puts the job into the VPC |
| `SNOWFLAKE`, `BIGQUERY`, `OPENSEARCH`, `AZURESQL`, `AZURECOSMOS`, `TERADATA`, `VERTICA`, `SAPHANA` | None. The options are in `properties` | `secret`, with other keys for each type, see below |
| Others | `properties` | `secret`, with `oauth2` for client credentials. **Not confirmed**: AWS may want another kind of login, which the module cannot set |

- **`network`:** one security group must allow all TCP from itself. The subnet needs a way to S3, Glue and Secrets Manager: a NAT gateway, or `gateway_endpoints` of `network/vpc` and `network/vpc-endpoint`. Give all connections of one job the same network.
- **Keys in the secret:** `user` and `password` for `AZURESQL`, `TERADATA` and `VERTICA`, `username` and `password` for `SAPHANA`, `sfUser` and `sfPassword` for `SNOWFLAKE`, `spark.cosmos.accountKey` for `AZURECOSMOS`. For `BIGQUERY` and `OPENSEARCH` the pages of [AWS](https://docs.aws.amazon.com/glue/latest/dg/aws-glue-programming-etl-connect.html) and of the [provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/glue_connection) name different keys: try it first.
- A password in `url` or `properties` fails at plan. A crawler of Snowflake needs type `JDBC` and `user=` in `url`: `jdbc:snowflake://<account>.snowflakecomputing.com/?user=<user>&db=<db>&role=<role>&warehouse=<warehouse>`, in this order.

### Zero-ETL

AWS copies the source into Iceberg tables and keeps them up to date. There is no script and no worker.

```mermaid
flowchart LR
  table[database/dynamodb] --> copy["zero_etl"]
  saas["Salesforce, SAP, ServiceNow, Zendesk ..."] -->|connection| copy
  copy -->|table_bucket| lake[storage/s3/table]
  copy -->|database| files[Iceberg files in a bucket]
  policy["zero_etl of account-settings/data-catalog"] -->|allows| copy
```

| From | To | Use |
| --- | --- | --- |
| DynamoDB, or a system with a connection | S3 Tables, or a database with files in S3 | `zero_etl` here |
| DynamoDB | Redshift | `integrations` of [`analytics/redshift`](../redshift/README.md#zero-etl) |
| RDS, Aurora | Redshift | `integrations` of [`database/rds/instance`](../../database/rds/instance/README.md) or [`database/rds/aurora`](../../database/rds/aurora/README.md) |

**Before the first apply**, in this order:

1. **The policy of the catalog must allow the copy.** Set `zero_etl` in [`account-settings/data-catalog`](../../account-settings/data-catalog/README.md#zero-etl) with the source and the target. This module cannot do it: an account has only one such policy.
2. **DynamoDB:** point-in-time recovery must be on, which is the default of `database/dynamodb`. The table must use your key or the one that AWS owns, not `aws/dynamodb`. Its policy must allow `glue.amazonaws.com`, see `orders` in the [example](examples/main.tf).
3. **A connection:** most of these systems ask a person to log in, so make the connection in the console and give its name in `connection`. The role reads the secrets of `connections` by itself. For a connection of yours it needs `zero_etl_source_role.managed_policy_arns` with `secretsmanager:GetSecretValue` on its secret.
4. **S3 Tables:** `s3_tables_catalog` of `account-settings/s3` must be on. **A database** needs `location`. Choose S3 Tables when you can: AWS cleans them up by itself. In a normal bucket turn on compaction for the new tables by hand, because Terraform does not know them.
5. With Lake Formation, give the roles of the output `zero_etl_role_arns` the right to make, change and delete tables. Salesforce always needs this for a database.

- **In S3 Tables the copy goes into a new namespace `zetl_<ID of the integration>`.** The type of AWS has no field for another name yet.
- `every_minutes` is from 15 to 8640. A longer time costs less. From 1440 on, AWS copies DynamoDB day by day.
- `data_filter` says which objects of the system are copied, such as `include: Account`. AWS calls it Maxwell syntax and shows no example for these systems: try it first.
- `once = true` copies one time and never again. Remove the entry when it is done: an account has only 25 integrations.
- One target has one role and one key for all its sources, so each database and table bucket can be in only one entry, also across calls of this module. The same table can go into a target only once.
- Limits: 100 TB for a DynamoDB table, 1000 columns for a table, 15 integrations for a source, 50 for a target. Do not rename columns in the source. [All limits](https://docs.aws.amazon.com/glue/latest/dg/zero-etl-limitations.html).
- Only [some Regions](https://docs.aws.amazon.com/glue/latest/dg/zero-etl-supported-regions.html) have it. It does not work in China, and in GovCloud not with this module, because the types of AWS take only `arn:aws:`.
- **Price:** AWS takes money for the data that it copies, for the export of DynamoDB and for the storage. See [Glue prices](https://aws.amazon.com/glue/pricing/).

**When it stops:** a missing right puts the integration into `NEEDS_ATTENTION`, and the apply does not have to fail. AWS tries again for 7 days, and then the integration is `FAILED` for good: make it again with `terraform apply -replace`. Look at the status after the first apply: `aws glue describe-integrations`. The alarm `<target>_<source>_failed` tells you later.

**Logs** are in `/aws-glue/zeroETL-integrations/logs/`, one group for all integrations of the account and Region. AWS makes it without an end and without your key, and this module does not own it. Set an end once: `aws logs put-retention-policy --log-group-name <group> --retention-in-days 30`.

The provider has no resource for it, so the module uses Cloud Control (`AWS::Glue::Integration` and `AWS::Glue::IntegrationResourceProperty`). Who applies needs `glue:CreateIntegration`, `glue:DescribeIntegrations`, `glue:ModifyIntegration`, `glue:DeleteIntegration`, `glue:CreateInboundIntegration`, `glue:CreateIntegrationResourceProperty`, `glue:GetIntegrationResourceProperty`, `glue:UpdateIntegrationResourceProperty`, `glue:DeleteIntegrationResourceProperty`, `glue:GetConnection`, `glue:GetConnections`, `glue:GetTags`, `glue:TagResource`, `glue:UntagResource`, `iam:PassRole` for the roles, `kms:CreateGrant` and `kms:DescribeKey` on the key, and for Cloud Control `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.

**Not confirmed without AWS:** that AWS takes `every_minutes` as a plain number such as `60`; which rights Glue needs on your key for the data in between and on the key of a DynamoDB table, because AWS does not describe them; and that Cloud Control waits until the integration is `ACTIVE`.

### Tables of another account or Region

A database of somebody else becomes a link, which Athena, Redshift and jobs use like an own database:

```hcl
linked_databases = {
  sales = { account_id = "444455556666", database = "sales_gold" }
}
```

1. The owner shares the database first: `grants` of [`analytics/lake-formation`](../lake-formation/README.md) with your account ID, or the policy
   in `account-settings/data-catalog`.
2. An account outside the organization also accepts the share: `accept_shares` of [`security/ram`](../../security/ram/README.md).
3. With Lake Formation, give your own roles both rights in `grants`: `see` on the link, and what they may do on the real database, with its `account_id`. A right on the link alone shows nothing.
4. The files need rights too, when Lake Formation does not manage their place: `read_s3`, and the policy and key of the bucket.

`region` is for a database in another Region. Its files stay there, and AWS charges for the way.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not here: tables are shared with `analytics/lake-formation` or the resource policy of the catalog in `account-settings/data-catalog`. For the other direction, tables of others here, see [above](#tables-of-another-account-or-region). A job can read buckets, table buckets and keys of other accounts when they allow `job_role_arns` |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS for jobs and the catalog. Call the module again, and copy the data with `replication` of `storage/s3/standard` or `storage/s3/table` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Arm workers other than the default (`G.2X.GRAVITON` ...) | Console or AWS CLI | `worker_type = null` gives `G.1X.GRAVITON`, and for streaming the module takes `G.025X`, which has no Arm form. For more memory use `G.2X` |
| Connections with `INSTANCE_URL`: Salesforce, ServiceNow, Zendesk, SAP OData and similar | Console or AWS CLI, then `statements` for `glue:GetConnection` and the secret | Or read the API with a script |
| Zero-ETL integrations of Glue | Console or AWS CLI | `integrations` of `database/rds/aurora` and `database/rds/instance` |
| Schedules of quality rules on a table, and Glue system tables | Console or AWS CLI | Check the rules in the job |

### Not covered

| Left out | Reason |
| --- | --- |
| Zero-ETL into Redshift, and from Oracle Database@AWS, whose only target is Redshift (`SourceProperties`) | `analytics/redshift` has the integrations for Redshift. See the table in [Zero-ETL](#zero-etl) |
| Zero-ETL into another account | Both accounts must then allow each other. Copy in one account, and share the tables with `analytics/lake-formation` |
| `EventBusArn` of a zero-ETL target, and `alerts` for it | The events come to the `default` bus anyway: source `aws.glue-zero-etl`, detail types that start with `Glue Zero ETL`. AWS does not describe a field that names the integration, so an alert would be for the whole account. The alarm is only for yours |
| `AdditionalEncryptionContext` of an integration | The key is only for this module |
| `role_arn`, `schema` and `type_version_id` of the Cloud Control resources | They are made with the rights of the person who applies, and the provider reads the current version of the type |
| Ray jobs, and their `runtime` | Closed to new customers |
| Python shell jobs, and `max_capacity` | Bound to old Python 3.9. AWS shows how to move away from them. Spark jobs take `workers` |
| Glue 5.0 and older, `G.025X` for `etl` | Newer versions exist, and AWS does not allow it |
| Dev endpoints, ML transforms, notebooks and visual jobs (`job_mode`) | Old, or made by people in the console |
| Hive partitions and partition indexes (`partition_index`) | Use partition projection in `properties`, or Iceberg |
| Buckets, sorting and skew of Hive tables (`bucket_columns`, `number_of_buckets`, `sort_columns`, `skewed_info`, `stored_as_sub_directories`), `compressed` | Use Iceberg with `partition_by` and `sort_by`. The formats of files say themselves if they are compressed |
| `schema_reference` and `additional_locations` of a table | `columns` says what is in the files. Delta tables come from a crawler with `delta` |
| `target_table`: a link to one table | `linked_databases` links the whole database |
| Numbers that Iceberg gives itself (`schema_id`, `spec_id`, `field_id`), and `initial_default` and `write_default` of a column | The module starts a new table with format version 2. Defaults of columns are part of version 3 |
| `federated_database`: a database in another metastore | It needs a connection for each kind of system. Athena reads other systems with `data_catalogs` of [`analytics/athena`](../athena/README.md) |
| `create_table_default_permission` | `account-settings/data-catalog` decides it for all databases |
| `catalog_id` of tables, connections and rules | They are in the account of the provider |
| Views (`view_definition`, `view_original_text`, `view_expanded_text`), functions and classifiers | Athena and scripts do this |
| Git settings of a job (`source_control_details`) | Your pipeline uploads the script |
| Passwords and tokens of a connection (`basic_authentication_credentials`, `custom_authentication_credentials`, `oauth2_credentials`) | They would be in the state. Only `secret` |
| Login of a person in the browser (`authorization_code_properties`, `aws_managed_client_application_reference`) | The code is good for one time. Do it in the console |
| `athena_properties` and `match_criteria` of a connection | Athena has its own connectors, and the jobs name their connection |
| `lineage_configuration` of a crawler | AWS does not say where the lineage goes |
| `dlq_event_queue_arn` of a crawler | The queue has its own: `dead_letter_queue` of `integration/sqs` |
| `notification_property` and `security_configuration` of a trigger | The job has them, for every start |
| `logical_operator` of a trigger | AWS has only `EQUALS` |

### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `zero_etl`: a source, its target, `every_minutes`, `once`, a label, `encryption` or `kms_key_arn` | **The integration is made again and copies everything again.** In S3 Tables this is a new namespace, and the old one stays until you delete it |
| `zero_etl`: `data_filter`, `description`, roles and `network_connection` | In place |
| Taking an entry out of `zero_etl` | The copy stops. **The tables and files stay** and cost money. Delete them by hand |
| `databases[*].name`, or `application`, `environment` and `name` when databases or Iceberg tables exist | **Refused at plan.** AWS would delete the database with its list of tables |
| `location`, `columns`, `partition_by`, `sort_by`, `key_columns`, `database` and `name` of an Iceberg table | **Refused at plan.** Use `ALTER TABLE` in a job or in Athena, and leave the input as it is |
| `description` and `properties` of an Iceberg table | Ignored after the first time, so that Terraform never puts back an old state of a table that jobs change |
| Taking `optimize.compaction` away | Not confirmed that AWS goes back. Set `compaction = {}` first, which sends the defaults |
| Removing a database or table | Goes from the catalog, **also tables that jobs and crawlers made in this database**. The files in S3 stay |
| `encryption`, `kms_key_arn` | A new security configuration. Old files keep their key |
| Labels of jobs, crawlers and triggers | Made again with the new name. Bookmarks are lost |
| `worker_type` back to `null` | The old type stays. Name the type that you want |

## Security & Compliance Guardrails

- Every job and crawler has its own role with only the named data.
- `*` is only there where AWS has no resource: `cloudwatch:PutMetricData` (limited to the namespaces of Glue), the look at the network (`ec2:Describe...`), and `glue:GetJobBookmark`, `glue:ResetJobBookmark`, `glue:GetSecurityConfiguration`, `glue:PostLineageEvent` and `lakeformation:GetDataAccess`. For `zero_etl` also `s3tables:ListTableBuckets`, `glue:ListEntities` and `glue:RefreshOAuth2Tokens`.
- `s3:ListBucket` is for the whole bucket, also when a job may read only one folder: names are visible, files are not.
- The roles trust `glue.amazonaws.com` without a limit to the account, as AWS documents it. Only somebody with `iam:PassRole` in this account can use them.
- A job without `temp_folder` may not use the shared bucket `aws-glue-assets-...` that Glue likes to make: the role has no right for it.
- `quarantine` files can hold personal data. Give the folder a `lifecycle_rules` entry in `storage/s3/standard`.

### Key policy

A key of `security/kms` needs two more statements, see the complete example: `logs.<region>.amazonaws.com` for the log groups below `/aws/glue/<application>-<environment>-<name>/`, and `maintenance.s3tables.amazonaws.com` when table buckets use the key.

With `customer_key` **jobs write their files to S3 with this key, also into a bucket with another key by default.** Use the same key for both, or give the readers this key. S3 Tables always use the key of the table bucket.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A new name for a database or an Iceberg table is refused. A destroy removes the catalog entries, never files |
| Backup | Nothing to back up: the code is the copy. Iceberg tables have snapshots, 5 days by default. For files use the versions of the bucket |
| Encryption | Your key by default, for files, bookmarks and logs. The catalog: `account-settings/data-catalog` |
| Encryption in transit | JDBC and Kafka connections use TLS. AWS services always do |
| Logging | Always on, because AWS always writes the logs of jobs: 3 days, with your key. **Crawlers and `optimize` write to `/aws-glue/crawlers` and `/aws-glue/iceberg-...`**, which AWS shares between all of the account. Set their retention once by hand |
| Alarms and alerts | Off. See [Alarms and alerts](#alarms-and-alerts) |
| IAM | One role for each job and crawler, with your policies and boundary, or your own role |
| Public access | None |
| High availability | AWS runs jobs in several zones. With `network` a run is in one subnet |
| Secrets | Only ARNs. A password fails at plan |
| Cost | By worker and second, at least 1 minute. `workers`, `timeout_minutes` and `flex` limit it. `optimize` costs the same way, a crawler at least 10 minutes for each run. No fixed price: [prices](https://aws.amazon.com/glue/pricing/) |

### Alarms and alerts

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `<target>_<source>_failed` | 1 failed copy of `zero_etl` in 5 minutes | Look at the log group `/aws-glue/zeroETL-integrations/logs/`, and repair it within 7 days |
| `<job>_failed` | 1 failed run | Look at the log group `/aws/glue/<name>/<job>/error` |
| `<job>_memory`, only with a threshold | Your percent of the memory of the executors | A bigger `worker_type` |
| `<job>_batch_time`, only for streaming and with a threshold | Your milliseconds for one batch | More `workers`, or `worker_type = "G.1X"` |

`alarms.create` turns on the observability metrics of each job, which are [paid as custom metrics](https://aws.amazon.com/cloudwatch/pricing/). **`alerts` are free and mostly enough:** `job_failed`, `job_timeout`, `job_stopped`, `job_succeeded`, `job_late`, `crawler_failed` and `quality_failed`. `job_late` comes once, when a run takes longer than `late_after_minutes` of its job, and the run goes on. A quality message comes only when the job publishes its results (`enableDataQualityCloudWatchMetrics` in `EvaluateDataQuality`).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: of Glue only Ray jobs are on the AWS lists of ending services, and no resource here is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Files and a database go to bronze, silver and gold in S3 Tables each night, bad rows go to quarantine, live clicks go to bronze, the table `orders` of DynamoDB and objects of Salesforce are copied without a job, and messages come when something breaks.

In `zero_etl` these cannot be combined: `database` and `table_bucket`; `dynamodb_table` and `connection`, `data_filter` or `once`; `once` and `every_minutes`; `role` and the policies, keys and boundary for the role of the module.

These cannot be combined: `role` and `access` (only `table_buckets`), `managed_policy_arns` or `permissions_boundary_arn`; `flex` and `streaming` or workers above `G.2X`; `bookmarks` and `streaming`; `new_folders_only` and `queue`; `queue` and `sample_size` or another source; `catalog` and another source; more than one of `schedule`, `event` and `after`; `event` and `enabled = false`. `scala_class` replaces a Python script. The other sources of a crawler and the other types of connections are in the tables above.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name `<application>-<environment>-<name>`. Letters, digits, _ and -. A change makes jobs, crawlers and connections again, and is refused when databases exist. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name `<application>-<environment>-<name>`. Letters, digits, _ and -. A change makes jobs, crawlers and connections again, and is refused when databases exist. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `encryption` | Encryption of what jobs and crawlers write to S3, of job bookmarks and of the logs: customer_key uses kms_key_arn. aws_key leaves files to the setting of their bucket, and AWS encrypts the rest. The Data Catalog has its own setting in account-settings/data-catalog. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key. Jobs write their S3 files with it, also into buckets that have another key by default, so readers need this key. Needed with encryption customer_key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `databases` | Databases of the Glue Data Catalog, by label: name (default `<application>_<environment>_<name>_<label>`), description and location, an S3 folder for tables without an own one. Namespaces of storage/s3/table are not made here. A new name is refused, because AWS would delete the list of tables. | `map(object({...}))` | `{}` | No |
| `linked_databases` | Databases of another account or Region that look like your own, by label: `{ account_id, database, region, name }`. The owner must share it first. See [above](#tables-of-another-account-or-region). | `map(object({...}))` | `{}` | No |
| `tables` | Tables that Terraform defines, by label. Tables that a job or crawler makes do not belong here. database is a label of databases or the name of another one, name is the label by default. format is iceberg (default, a real table that jobs change) or parquet, json, csv, orc or avro for files that lie in location. columns are name, type (Iceberg or Hive type), comment and required (only iceberg). partition_by is for iceberg: column and transform (identity, day, bucket[16] ...). sort_by is for iceberg too: column, direction (asc or desc), nulls (first or last) and transform. key_columns name the columns, all required, that make a row unique, for engines that update rows; AWS does not check it. partition_keys is for the others. properties and serde_parameters are passed on. optimize is only for iceberg and on by default: AWS joins small files, deletes snapshots older than snapshot_days (5) except keep_snapshots (1), and files in location that the table does not know after orphan_days (3), so nothing else may write there. every_hours (24, from 3 to 168) says how often it cleans up. compaction = { strategy, min_files, min_deletes } is for how files are joined: binpack (default), or sort or z-order for a table with sort_by, from 100 files in a partition or files with 1 deleted row. enabled = false switches it off, and is needed in Regions without it. kms_key = { arn } is the key of the bucket, for optimize. Location, columns, partition_by, sort_by and key_columns of an Iceberg table are only for the first time: later use ALTER TABLE in a job. | `map(object({...}))` | `{}` | No |
| `optimizer_role` | More for the role with which AWS cleans up the Iceberg tables of tables: managed_policy_arns and permissions_boundary_arn. | `object({...})` | `{}` | No |
| `connections` | Connections to databases, Kafka and other systems, by label. type is JDBC (default, for PostgreSQL, MySQL, Oracle, SQL Server and Redshift), KAFKA, MONGODB, NETWORK, SNOWFLAKE, BIGQUERY, OPENSEARCH or another type of AWS. url is the JDBC or MongoDB address or the Kafka servers, without password, and without user except for a crawler of Snowflake. secret = { arn } has the login, needed for JDBC and MONGODB: the module never takes a password. network puts jobs into your VPC: subnet_id, its availability_zone and security_group_ids, of which one must allow all TCP from itself. properties are more settings of AWS; for SNOWFLAKE, BIGQUERY, OPENSEARCH and similar types they are the Spark options. oauth2 is for systems with client credentials: token_url, client_id and parameters; the client secret is in secret. TLS is on for JDBC and KAFKA. | `map(object({...}))` | `{}` | No |
| `jobs` | Spark jobs, by label. script is the file in S3, which your pipeline uploads. type is etl (default) or streaming. glue_version is 6.1 (default), 6.0 or 5.1. workers is the most that a run may use (2, the smallest that AWS takes, at least 4 with --enable-lakeformation-fine-grained-access): with auto_scaling (true) AWS takes only as many as it needs. worker_type is null (default) for the smallest: G.1X.GRAVITON with Arm, G.1X with x86 for flex and 5.1, and G.025X with x86 for streaming; or G.1X, G.2X, R.1X and bigger, for streaming only G.025X, G.1X and G.2X. timeout_minutes ends a run (60; for streaming null lets AWS restart it after 7 days). late_after_minutes says when a run is late, for the event job_late of alerts. retries (0), concurrent_runs (1; AWS allows 4,000 until you ask for more), flex for cheaper runs that may start late, queue to wait for free capacity. bookmarks remembers which files were read. arguments are for your script and start with --. fixed_arguments are the same, but nobody can change them when a run starts. spark_conf are Spark settings. python_modules, python_files and jars add libraries. temp_folder and spark_ui_folder are S3 folders. scala_class is for a Scala script. table_format is iceberg (default), hudi, delta or none. connections are labels of connections. maintenance_window, such as Sun:10, is for streaming. access is what the role of the job may use, see the README. role = { arn } takes your own role, without access. | `map(object({...}))` | `{}` | No |
| `crawlers` | Crawlers that look at data and write its tables into the catalog, by label. database is a label of databases or a name. One or more kinds of source: s3 (path, exclude, sample_size, queue = { arn } for only what S3 reports, then as the only source and without sample_size, connection), iceberg, hudi and delta (paths in S3), jdbc and mongodb (connection, path, such as shop/public/%; for jdbc also metadata: COMMENTS and RAWTYPES, the comments and types of the database), dynamodb (table, scan_all, and scan_rate, the share of the read capacity that it may take, 0.1 to 1.5) and catalog (database, tables), which goes with no other. schedule is a cron expression in UTC; without it something else starts the crawler. on_change is update (default) or log, on_delete is log (default), deprecate or delete. new_folders_only looks only at folders that are new, and then changes no table. table_prefix, configuration (JSON of AWS). kms_key_arns are the keys of the data. role, managed_policy_arns and permissions_boundary_arn as for jobs. | `map(object({...}))` | `{}` | No |
| `quality_rules` | Data quality rules, by label: rules in the language DQDL, such as Rules = [ IsComplete "id" ]. table = { database, name } binds them to a table of the catalog. A job reads them by the name in quality_rule_names. | `map(object({...}))` | `{}` | No |
| `workflows` | Glue workflows, by label, which show a chain of triggers as one run: concurrent_runs (1) and properties for all its jobs. For chains with other AWS services use Step Functions. | `map(object({...}))` | `{}` | No |
| `triggers` | What starts jobs and crawlers of this call, by label: jobs and at most 2 crawlers, as labels. Set one of schedule (cron in UTC), event = { batch_size, batch_window_seconds } for EventBridge (needs workflow), and after = { jobs, crawlers, any, state }, which waits for others to end with SUCCEEDED (default), FAILED, TIMEOUT or STOPPED, and counts only runs that a trigger started. Without all three you start it by hand. enabled = false pauses schedule and after; to pause event, disable its EventBridge rule. | `map(object({...}))` | `{}` | No |
| `schemas` | Schemas of messages in a registry of this call, by label, for producers and consumers of streams: format AVRO (default), JSON or PROTOBUF, definition, and compatibility (BACKWARD). A changed definition adds a version. | `map(object({...}))` | `{}` | No |
| `log_retention_in_days` | Days that the logs of jobs stay (3). AWS always writes them. The logs of crawlers and of optimize go to log groups of AWS for the whole account. | `number` | `3` | No |
| `zero_etl` | Label of a target to `{ database or table_bucket = { arn }, network_connection, kms_key_arns = [], role = { arn }, managed_policy_arns = [], permissions_boundary_arn, sources = { <label> = { dynamodb_table = { arn } or connection, description, data_filter, every_minutes, once = false } } }`. **Paid by the copied data.** See [Zero-ETL](#zero-etl). | `map(object({...}))` | `{}` | No |
| `zero_etl_source_role` | The role with which zero_etl reads through connections: `{ role = { arn }, managed_policy_arns = [], permissions_boundary_arn }`. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms for each job and each source of zero_etl, off by default: set create = true, which also turns on the paid metrics of the jobs. Keys: `<job>_failed` (1 failed run), and only with an entry in thresholds `<job>_memory` (percent of the memory of the executors) and `<job>_batch_time` (milliseconds for one batch of a streaming job). Also `<target>_<source>_failed` for each source of zero_etl (1 failed copy). | `object({...})` | `{}` | No |
| `alerts` | Messages to an SNS topic, by label, off by default. events: job_failed, job_timeout, job_stopped, job_succeeded, job_late, crawler_failed and quality_failed; the default is all but job_stopped, job_succeeded and job_late. Only for jobs, crawlers and rules of this call. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `database_names` | Label of each database, also of `linked_databases`, to its name here, for SQL, and for `database_names` of other modules such as analytics/lake-formation. | No |
| `table_names` | Label of each table to `<database>.<table>`, for SQL. | No |
| `job_names` | Label of each job to its name, to start it from Step Functions, analytics/pipeline or an app. | No |
| `job_arns` | Label of each job to its ARN, for the policy of whoever starts it. | No |
| `job_role_arns` | Label of each job to the ARN of its role, for bucket policies, key policies and grants of Lake Formation. | No |
| `crawler_names` | Label of each crawler to its name, to start it. | No |
| `crawler_arns` | Label of each crawler to its ARN, for the policy of whoever starts it. | No |
| `crawler_role_arns` | Label of each crawler to the ARN of its role, for bucket policies, key policies and grants of Lake Formation. | No |
| `connection_names` | Label of each connection to its name, for scripts. | No |
| `quality_rule_names` | Label of each entry of quality_rules to its name, for arguments of a job. | No |
| `workflow_names` | Label of each workflow to its name. | No |
| `workflow_arns` | Label of each workflow to its ARN, for a rule of integration/eventbridge/rules that starts it. | No |
| `schema_arns` | Label of each schema to its ARN, for producers and consumers. | No |
| `zero_etl_role_arns` | Label of each target of zero_etl to the ARN of the role that writes there, for grants of Lake Formation, bucket policies and key policies. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
| `alert_rule_arns` | Rule of each alert to its ARN, `<label>-<kind>`. Use it in the policy of the SNS topic. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| `Unable to assume role` or no right on the first apply | IAM needs some seconds | Apply again |
| `NoSuchCatalogException` or `Catalog not found` | `s3_tables_catalog` is off, or the key of `table_buckets` is not the name in the script | [Bronze, silver and gold](#bronze-silver-and-gold-in-s3-tables) |
| A table with capital letters is not found | Glue and Athena know only lowercase names | Lowercase names |
| The job waits for a network interface, or runs into a timeout | The security group does not allow itself, or the subnet has no way to S3 | [Connections](#connections) |
| `AccessDenied` for `kms:Decrypt` | Another key | `access.kms_key_arns` |
| The job reads the same files again | `bookmarks` needs `job.commit()` and `transformation_ctx` in the script, and does not work for plain Spark reads | Read with `GlueContext`, or remember the last day yourself |
| The plan wants to change `parameters` of a `files` table | A crawler works on it too | Do not crawl tables of `tables` |

[Quotas](https://docs.aws.amazon.com/general/latest/gr/glue.html) for concurrent runs, workers and jobs can be raised.

### Sandbox test

**`zero_etl.tftest.hcl`** copies an empty DynamoDB table into a database in S3. It changes the settings of the Data Catalog of the account and Region, and fails when the catalog has a policy already. The Region must have zero-ETL. The log group of AWS and the copied tables stay. Not covered: S3 Tables as the target, which needs their catalog, and connections, which need an account at the other system.

`integration.tftest.hcl` makes a bucket, a database with four Iceberg tables and a JSON table, three crawlers, three jobs, a connection, an alert, a workflow and a schema. The Iceberg tables try sorting, key columns and each way to join files. A second plan must keep all of it. Then it plans to take all but the database away. It starts no job and no crawler. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Log groups below `/aws-glue/iceberg-...` can stay, because AWS makes them.
- For the crawlers and the alert it also makes an empty DynamoDB table, a secret without a value and a topic. They go at the end.
- The connection points to an address that does not exist. The test shows that AWS takes the settings, not that a login works.
- It does not test S3 Tables, keys and messages, and `job_late` never comes, because no job runs.

## AWS References

- Versions: <https://docs.aws.amazon.com/glue/latest/dg/release-notes.html>
- Workers: <https://docs.aws.amazon.com/glue/latest/dg/worker-types.html>
- Managed scaling: <https://docs.aws.amazon.com/glue/latest/dg/scaling-profile.html>
- Arguments: <https://docs.aws.amazon.com/glue/latest/dg/aws-glue-programming-etl-glue-arguments.html>
- S3 Tables in jobs: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-integrating-glue.html>
- ARNs of the catalog: <https://docs.aws.amazon.com/glue/latest/dg/glue-specifying-resource-arns.html>
- Logs: <https://docs.aws.amazon.com/glue/latest/dg/monitor-continuous-logging.html>
- Lake Formation in jobs: <https://docs.aws.amazon.com/glue/latest/dg/security-lf-enable.html>
- Clean-up of Iceberg tables: <https://docs.aws.amazon.com/glue/latest/dg/table-optimizers.html>
- Quality messages: <https://docs.aws.amazon.com/glue/latest/dg/data-quality-alerts.html>
- Moving away from Python shell: <https://docs.aws.amazon.com/glue/latest/dg/pyshell-migration.html>
