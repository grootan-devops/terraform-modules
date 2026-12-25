# AWS Glue Module

Gets data out of files, databases, streams and other systems, cleans and joins it, checks its quality, and keeps the list of tables. It is the transform part of a data lake with the layers landing, bronze, silver and gold.

Nothing is made by default. A job needs only a label and a script: it then has its own role that may read only that script, runs on at most 5 Arm workers, ends after 60 minutes, and writes encrypted logs that stay for 3 days.

### Architecture & Managed Resources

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
| `aws_glue_catalog_table.iceberg["<label>"]`, `.files["<label>"]` | One per entry | `tables` |
| `aws_glue_catalog_table_optimizer.compaction`, `.retention`, `.orphan_files`, `module.optimizer_role[0]` | With Iceberg tables | `tables[*].optimize`, `optimizer_role` |
| `aws_glue_data_quality_ruleset.this["<label>"]` | One per entry | `quality_rules` |
| `aws_glue_workflow.this["<label>"]`, `aws_glue_trigger.this["<label>"]` | One per entry | `workflows`, `triggers` |
| `aws_glue_registry.this[0]`, `aws_glue_schema.this["<label>"]` | When asked | `schemas` |
| `terraform_data.region`, `terraform_data.iceberg_table["<label>"]` | Always, per Iceberg table | Keep the names of roles, and refuse changes that only Iceberg can make |
| `module.alarms`, `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | Off | `alarms`, `alerts` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Read files, a database or an API, change it and write tables | `jobs` |
| Data that never stops, from Kinesis or Kafka | `jobs` with `type = "streaming"` |
| Files into tables without own code | `analytics/firehose` |
| The list of tables for files that others write | `crawlers`, or `tables` when you know the columns. `tables` is cheaper and never surprises |
| Bronze, silver and gold | [`storage/s3/table`](../../storage/s3/table/README.md) and `access.table_buckets`. AWS cleans these tables up by itself |
| Iceberg tables in a normal bucket | `tables` with `format = "iceberg"`. `optimize` cleans them up |
| Run jobs in order, only Glue | `workflows` and `triggers` |
| Run jobs in order with Lambda, Batch, Athena and others | Step Functions with `job_names` and `job_arns`. Do not also make a trigger for the same job |
| A small script without Spark | `compute/lambda` or `compute/batch`: a Glue job pays for at least 2 workers |
| SQL only | `analytics/athena` |

These settings are shared by the whole account and Region, so they are **not** here: encryption of the catalog, its resource policy and the admins of Lake Formation (`account-settings/data-catalog`).

#### Bronze, silver and gold in S3 Tables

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
- **With Lake Formation** on the catalog, also set `access.lake_formation = true` and grant the tables to `job_role_arns`. The module then asks Spark to use full access to whole tables. For rights on rows and columns add `"--enable-lakeformation-fine-grained-access" = "true"` to `arguments`, with at least 4 workers.

#### What a job may use

`access` builds the policy of the role. Nothing is allowed that is not named.

| Field | Gives |
| --- | --- |
| `read_s3`, `write_s3` | Reading, or reading, writing and deleting, in buckets or folders. A folder ends with `/` |
| `table_buckets` | Namespaces of S3 Tables, with the catalog |
| `read_databases`, `write_databases` | Tables of the Glue catalog. A label of `databases`, or the name of another database. **The files of the tables need `read_s3` or `write_s3` too** |
| `stream_arns` | Reading Kinesis streams |
| `secret_arns` | Reading secrets. Those of `connections` come by themselves |
| `kms_key_arns` | Keys of buckets, tables, streams and secrets that are not `kms_key_arn` |
| `lake_formation` | Asking Lake Formation for data |
| `statements` | Anything else, such as Amazon MSK with IAM (`kafka-cluster:Connect` ...) or DynamoDB |

The script, `python_files`, `jars`, `temp_folder`, `spark_ui_folder`, the logs, metrics, and the network of `connections` come by themselves.

#### Connections

| `type` | `url` | Login |
| --- | --- | --- |
| `JDBC` | `jdbc:postgresql://host:5432/db` | `secret` with `username` and `password`. TLS is on |
| `KAFKA` | `host:9096,host:9096` | `secret` for SCRAM. TLS is on |
| `MONGODB` | `mongodb://host:27017/db` | `secret` |
| `NETWORK` | None | None. Only puts the job into the VPC |
| `SNOWFLAKE`, `BIGQUERY`, `OPENSEARCH`, `AZURESQL`, `AZURECOSMOS`, `TERADATA`, `VERTICA`, `SAPHANA` | None. The options are in `properties` | `secret` |
| Others | `properties` | `secret`, with `oauth2` for client credentials |

- **`network`:** one security group must allow all TCP from itself. The subnet needs a way to S3, Glue and Secrets Manager: a NAT gateway, or `gateway_endpoints` of `network/vpc` and `network/vpc-endpoint`. Give all connections of one job the same network.
- A password in `url` or `properties` fails at plan.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not here: tables are shared with `analytics/lake-formation` or the resource policy of the catalog in `account-settings/data-catalog`. A job can read buckets, table buckets and keys of other accounts when they allow `job_role_arns` |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS for jobs and the catalog. Call the module again, and copy the data with `replication` of `storage/s3/standard` or `storage/s3/table` |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Arm workers other than the default (`G.2X.GRAVITON` ...) | Console or AWS CLI | `worker_type = null` gives `G.1X.GRAVITON`. For more memory use `G.2X` |
| Connections with `INSTANCE_URL`: Salesforce, ServiceNow, Zendesk, SAP OData and similar | Console or AWS CLI, then `statements` for `glue:GetConnection` and the secret | Or read the API with a script |
| Zero-ETL integrations of Glue | Console or AWS CLI | `integrations` of `database/rds/aurora` and `database/rds/instance` |
| Schedules of quality rules on a table, and Glue system tables | Console or AWS CLI | Check the rules in the job |

#### Not covered

| Left out | Reason |
| --- | --- |
| Ray jobs | Closed to new customers |
| Python shell jobs | Bound to old Python 3.9. AWS shows how to move away from them |
| Glue 5.0 and older, `G.025X` for `etl` | Newer versions exist, and AWS does not allow it |
| Dev endpoints, ML transforms, notebooks and visual jobs | Old, or made by people in the console |
| Hive partitions and partition indexes | Use partition projection in `properties`, or Iceberg |
| Views, functions and classifiers | Athena and scripts do this |
| Git settings of a job (`source_control_details`) | Your pipeline uploads the script |
| Passwords of a connection | Only secrets |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `databases[*].name`, or `application`, `environment` and `name` when databases or Iceberg tables exist | **Refused at plan.** AWS would delete the database with its list of tables |
| `location`, `columns`, `partition_by`, `database` and `name` of an Iceberg table | **Refused at plan.** Use `ALTER TABLE` in a job or in Athena, and leave the input as it is |
| `description` and `properties` of an Iceberg table | Ignored after the first time, so that Terraform never puts back an old state of a table that jobs change |
| Removing a database or table | Goes from the catalog, **also tables that jobs and crawlers made in this database**. The files in S3 stay |
| `encryption`, `kms_key_arn` | A new security configuration. Old files keep their key |
| Labels of jobs, crawlers and triggers | Made again with the new name. Bookmarks are lost |
| `worker_type` back to `null` | The old type stays. Name the type that you want |

### Security & Compliance Guardrails

- Every job and crawler has its own role with only the named data.
- `*` is only there where AWS has no resource: `cloudwatch:PutMetricData` (limited to the namespaces of Glue), the look at the network (`ec2:Describe...`), and `glue:GetJobBookmark`, `glue:ResetJobBookmark`, `glue:GetSecurityConfiguration`, `glue:PostLineageEvent` and `lakeformation:GetDataAccess`.
- `s3:ListBucket` is for the whole bucket, also when a job may read only one folder: names are visible, files are not.
- The roles trust `glue.amazonaws.com` without a limit to the account, as AWS documents it. Only somebody with `iam:PassRole` in this account can use them.
- A job without `temp_folder` may not use the shared bucket `aws-glue-assets-...` that Glue likes to make: the role has no right for it.
- `quarantine` files can hold personal data. Give the folder a `lifecycle_rules` entry in `storage/s3/standard`.

#### Key policy

A key of `security/kms` needs two more statements, see the complete example: `logs.<region>.amazonaws.com` for the log groups below `/aws/glue/<application>-<environment>-<name>/`, and `maintenance.s3tables.amazonaws.com` when table buckets use the key.

With `customer_key` **jobs write their files to S3 with this key, also into a bucket with another key by default.** Use the same key for both, or give the readers this key. S3 Tables always use the key of the table bucket.

#### Baseline features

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
| Cost | By worker and second, at least 1 minute. `workers`, `timeout_minutes` and `flex` limit it. Crawlers and `optimize` cost the same way. No fixed price: [prices](https://aws.amazon.com/glue/pricing/) |

#### Alarms and alerts

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `<job>_failed` | 1 failed run | Look at the log group `/aws/glue/<name>/<job>/error` |
| `<job>_memory`, only with a threshold | Your percent of the memory of the executors | A bigger `worker_type` |
| `<job>_batch_time`, only for streaming and with a threshold | Your milliseconds for one batch | More `workers` |

`alarms.create` turns on the observability metrics of each job, which are [paid as custom metrics](https://aws.amazon.com/cloudwatch/pricing/). **`alerts` are free and mostly enough:** `job_failed`, `job_timeout`, `job_stopped`, `job_succeeded`, `crawler_failed` and `quality_failed`. A quality message comes only when the job publishes its results (`enableDataQualityCloudWatchMetrics` in `EvaluateDataQuality`).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: of Glue only Ray jobs are on the AWS lists of ending services, and no resource here is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "glue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "lake"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  jobs = {
    orders = {
      script = "s3://shop-dev-code/jobs/orders.py"

      access = {
        read_s3  = ["arn:aws:s3:::shop-dev-files/landing/orders/"]
        write_s3 = ["arn:aws:s3:::shop-dev-files/clean/orders/"]
      }
    }
  }
}
```

### Complete Production Example

Files and a database go to bronze, silver and gold in S3 Tables each night, bad rows go to quarantine, live clicks go to bronze, and messages come when something breaks.

These cannot be combined: `role` and `access` (only `table_buckets`), `managed_policy_arns` or `permissions_boundary_arn`; `flex` and `streaming` or workers above `G.2X`; `bookmarks` and `streaming`; `new_folders_only` and `queue`; more than one of `schedule`, `event` and `after`. `scala_class` replaces a Python script. The other sources of a crawler and the other types of connections are in the tables above.

```hcl
provider "aws" {
  region = "eu-west-1"
}

locals {
  code      = "s3://shop-prod-code/lake"
  files     = "s3://${module.files.name}"
  topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-lake"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/glue/shop-prod-lake/*"] },
      ]
    }

    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }

    topic = {
      principals = { Service = ["events.amazonaws.com", "sns.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arn] },
      ]
    }

    alarms = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
      ]
    }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake-files"
  kms_key_arn = module.kms.arn
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn

  namespaces = {
    bronze = {}
    silver = {}
    gold   = {}
  }
}

module "s3_account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"

  application       = "platform"
  environment       = "prod"
  name              = "s3"
  s3_tables_catalog = { create = true }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "glue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "lake"
  tags                  = { Team = "data" }
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  log_retention_in_days = 30

  databases = {
    landing = { description = "Files as they arrived", location = "${local.files}/landing/" }
  }

  tables = {
    orders = {
      database       = "landing"
      name           = "orders_json"
      description    = "Orders of the shop, one folder for each day"
      format         = "json"
      location       = "${local.files}/landing/orders/"
      columns        = [{ name = "id", type = "string", comment = "Number of the order" }, { name = "total", type = "decimal(12,2)" }]
      partition_keys = [{ name = "day", type = "string" }]
      properties = {
        "projection.enabled"    = "true"
        "projection.day.type"   = "date"
        "projection.day.format" = "yyyy-MM-dd"
        "projection.day.range"  = "2026-01-01,NOW"
      }
      serde_parameters = { "ignore.malformed.json" = "true" }
    }

    audit = {
      database     = "landing"
      location     = "${local.files}/audit/"
      columns      = [{ name = "job", type = "string", required = true }, { name = "ended_at", type = "timestamptz" }]
      partition_by = [{ column = "ended_at", transform = "month" }]
      properties   = { "write.parquet.compression-codec" = "zstd" }
      optimize     = { enabled = true, snapshot_days = 7, keep_snapshots = 3, orphan_days = 7 }
      kms_key      = { arn = module.kms.arn }
    }
  }

  optimizer_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  connections = {
    shop-db = {
      type        = "JDBC"
      description = "The database of the shop"
      url         = "jdbc:postgresql://shop.cluster-abc.eu-west-1.rds.amazonaws.com:5432/shop"
      secret      = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-db-a1b2c3" }
      network = {
        subnet_id          = "subnet-0123456789abcdef0"
        availability_zone  = "eu-west-1a"
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }

    warehouse = {
      type       = "SNOWFLAKE"
      secret     = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-snowflake-a1b2c3" }
      properties = { sfUrl = "example.snowflakecomputing.com" }
    }
  }

  crawlers = {
    shop-db = {
      database         = "landing"
      description      = "Tables of the shop database"
      schedule         = "cron(0 1 * * ? *)"
      table_prefix     = "shop_"
      on_change        = "update"
      on_delete        = "log"
      new_folders_only = false
      jdbc             = [{ connection = "shop-db", path = "shop/public/%", exclude = ["tmp_*"] }]
    }

    partner-files = {
      database = "landing"
      s3       = [{ path = "${local.files}/landing/partner/", exclude = ["**.tmp"], sample_size = 10 }]
    }
  }

  jobs = {
    bronze = {
      description     = "Reads the landed files and the database, adds the load date"
      script          = "${local.code}/bronze.py"
      bookmarks       = true
      timeout_minutes = 60
      connections     = ["shop-db"]
      temp_folder     = "${local.files}/temp/bronze/"

      access = {
        read_s3        = ["${module.files.arn}/landing/"]
        read_databases = ["landing"]
        table_buckets  = { lake = { arn = module.lake.arn, write = ["bronze"] } }
      }
    }

    silver = {
      description    = "Cleans, removes duplicates and checks the quality. Bad rows go to quarantine"
      script         = "${local.code}/silver.py"
      workers        = 10
      retries        = 1
      python_modules = ["pandera==0.27.0"]
      python_files   = ["${local.code}/shared.zip"]

      arguments = {
        "--quarantine" = "${local.files}/quarantine/"
        "--rules"      = "shop-prod-lake-orders"
      }

      access = {
        write_s3      = ["${module.files.arn}/quarantine/"]
        table_buckets = { lake = { arn = module.lake.arn, read = ["bronze"], write = ["silver"] } }
      }

      managed_policy_arns      = []
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
    }

    gold = {
      description     = "Joins and sums up for the business"
      script          = "${local.code}/gold.py"
      flex            = true
      queue           = true
      worker_type     = "G.1X"
      glue_version    = "6.1"
      auto_scaling    = true
      concurrent_runs = 1
      table_format    = "iceberg"
      spark_conf      = { "spark.sql.shuffle.partitions" = "50" }
      spark_ui_folder = "${local.files}/spark/"

      access = {
        table_buckets = { lake = { arn = module.lake.arn, read = ["silver"], write = ["gold"] } }
      }
    }

    clicks = {
      description        = "Live clicks into bronze"
      type               = "streaming"
      script             = "${local.code}/clicks.py"
      worker_type        = "G.025X"
      workers            = 2
      maintenance_window = "Sun:3"
      jars               = ["${local.code}/connector.jar"]

      access = {
        stream_arns   = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-clicks"]
        write_s3      = ["${module.files.arn}/checkpoints/clicks/"]
        table_buckets = { lake = { arn = module.lake.arn, write = ["bronze"] } }

        statements = {
          TellTheShop = {
            actions   = ["events:PutEvents"]
            resources = ["arn:aws:events:eu-west-1:111122223333:event-bus/shop"]
          }
        }
      }
    }
  }

  quality_rules = {
    orders = {
      description = "Rules for clean orders"
      rules       = "Rules = [ IsComplete \"id\", IsUnique \"id\", ColumnValues \"total\" >= 0 ]"
    }

    landed = {
      rules = "Rules = [ RowCount > 0 ]"
      table = { database = "landing", name = "orders_json" }
    }
  }

  workflows = {
    nightly = { description = "Bronze, silver and gold", concurrent_runs = 1, properties = { source = "shop" } }
  }

  triggers = {
    start  = { workflow = "nightly", schedule = "cron(0 2 * * ? *)", jobs = ["bronze"] }
    silver = { workflow = "nightly", after = { jobs = ["bronze"] }, jobs = ["silver"] }
    gold   = { workflow = "nightly", after = { jobs = ["silver"] }, jobs = ["gold"], arguments = { "--full" = "false" } }
  }

  schemas = {
    click = {
      format        = "JSON"
      compatibility = "BACKWARD"
      description   = "One click in the shop"
      definition    = jsonencode({ "$schema" = "http://json-schema.org/draft-07/schema#", type = "object", properties = { url = { type = "string" } } })
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["gold_failed"]
    thresholds    = { silver_memory = 85, clicks_batch_time = 60000 }
  }

  alerts = {
    data-team = {
      sns_topic_arn = module.alerts.arn
      events        = ["job_failed", "job_timeout", "crawler_failed", "quality_failed"]
      enabled       = true
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes jobs, crawlers and connections again, and is refused when databases exist. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes jobs, crawlers and connections again, and is refused when databases exist. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `encryption` | Encryption of what jobs and crawlers write to S3, of job bookmarks and of the logs: customer_key uses kms_key_arn. aws_key leaves files to the setting of their bucket, and AWS encrypts the rest. The Data Catalog has its own setting in account-settings/data-catalog. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key. Jobs write their S3 files with it, also into buckets that have another key by default, so readers need this key. Needed with encryption customer_key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `databases` | Databases of the Glue Data Catalog, by label: name (default <application>_<environment>_<name>_<label>), description and location, an S3 folder for tables without an own one. Namespaces of storage/s3/table are not made here. A new name is refused, because AWS would delete the list of tables. | `map(object({...}))` | `{}` | No |
| `tables` | Tables that Terraform defines, by label. Tables that a job or crawler makes do not belong here. database is a label of databases or the name of another one, name is the label by default. format is iceberg (default, a real table that jobs change) or parquet, json, csv, orc or avro for files that lie in location. columns are name, type (Iceberg or Hive type), comment and required (only iceberg). partition_by is for iceberg: column and transform (identity, day, bucket[16] ...). partition_keys is for the others. properties and serde_parameters are passed on. optimize is only for iceberg and on by default: AWS joins small files, deletes snapshots older than snapshot_days (5) except keep_snapshots (1), and files that belong to nothing after orphan_days (3); enabled = false switches it off. kms_key = { arn } is the key of the bucket, for optimize. Location, columns and partition_by of an Iceberg table are only for the first time: later use ALTER TABLE in a job. | `map(object({...}))` | `{}` | No |
| `optimizer_role` | More for the role with which AWS cleans up the Iceberg tables of tables: managed_policy_arns and permissions_boundary_arn. | `object({...})` | `{}` | No |
| `connections` | Connections to databases, Kafka and other systems, by label. type is JDBC (default), KAFKA, MONGODB, NETWORK, SNOWFLAKE, BIGQUERY, OPENSEARCH or another type of AWS. url is the JDBC or MongoDB address or the Kafka servers, without user and password. secret = { arn } has the login: the module never takes a password. network puts jobs into your VPC: subnet_id, its availability_zone and security_group_ids, of which one must allow all TCP from itself. properties are more settings of AWS; for SNOWFLAKE, BIGQUERY, OPENSEARCH and similar types they are the Spark options. oauth2 is for systems with client credentials: token_url, client_id and parameters; the client secret is in secret. TLS is on for JDBC and KAFKA. | `map(object({...}))` | `{}` | No |
| `jobs` | Spark jobs, by label. script is the file in S3, which your pipeline uploads. type is etl (default) or streaming. glue_version is 6.1 (default), 6.0 or 5.1. workers is the most that a run may use (5): with auto_scaling (true) AWS takes only as many as it needs. worker_type is null (default) for the Arm workers of AWS (G.1X.GRAVITON), or G.1X, G.2X, R.1X and bigger. timeout_minutes ends a run (60, for streaming null is no end). retries (0), concurrent_runs (1), flex for cheaper runs that may start late, queue to wait for free capacity. bookmarks remembers which files were read. arguments are for your script and start with --. spark_conf are Spark settings. python_modules, python_files and jars add libraries. temp_folder and spark_ui_folder are S3 folders. scala_class is for a Scala script. table_format is iceberg (default), hudi, delta or none. connections are labels of connections. maintenance_window, such as Sun:10, is for streaming. access is what the role of the job may use, see the README. role = { arn } takes your own role, without access. | `map(object({...}))` | `{}` | No |
| `crawlers` | Crawlers that look at data and write its tables into the catalog, by label. database is a label of databases or a name. Exactly one kind of source or more: s3 (path, exclude, sample_size, queue = { arn } for only what S3 reports, connection), iceberg, hudi and delta (paths in S3), jdbc and mongodb (connection, path, such as shop/public/%), dynamodb (table, scan_all) and catalog (database, tables). schedule is a cron expression in UTC; without it something else starts the crawler. on_change is update (default) or log, on_delete is log (default), deprecate or delete. new_folders_only looks only at folders that are new, and then changes no table. table_prefix, configuration (JSON of AWS). kms_key_arns are the keys of the data. role, managed_policy_arns and permissions_boundary_arn as for jobs. | `map(object({...}))` | `{}` | No |
| `quality_rules` | Data quality rules, by label: rules in the language DQDL, such as Rules = [ IsComplete "id" ]. table = { database, name } binds them to a table of the catalog. A job reads them by the name in quality_rule_names. | `map(object({...}))` | `{}` | No |
| `workflows` | Glue workflows, by label, which show a chain of triggers as one run: concurrent_runs (1) and properties for all its jobs. For chains with other AWS services use Step Functions. | `map(object({...}))` | `{}` | No |
| `triggers` | What starts jobs and crawlers of this call, by label: jobs and crawlers are labels. Set one of schedule (cron in UTC), event = { batch_size, batch_window_seconds } for EventBridge (needs workflow), and after = { jobs, crawlers, any, state }, which waits for others to end with SUCCEEDED (default), FAILED, TIMEOUT or STOPPED. Without all three it starts by hand. enabled = false pauses it. | `map(object({...}))` | `{}` | No |
| `schemas` | Schemas of messages in a registry of this call, by label, for producers and consumers of streams: format AVRO (default), JSON or PROTOBUF, definition, and compatibility (BACKWARD). A changed definition adds a version. | `map(object({...}))` | `{}` | No |
| `log_retention_in_days` | Days that the logs of jobs stay (3). AWS always writes them. The logs of crawlers and of optimize go to log groups of AWS for the whole account. | `number` | `3` | No |
| `alarms` | CloudWatch alarms for each job, off by default: set create = true, which also turns on the paid metrics of the jobs. Keys: <job>_failed (1 failed run), and only with an entry in thresholds <job>_memory (percent of the memory of the executors) and <job>_batch_time (milliseconds for one batch of a streaming job). | `object({...})` | `{}` | No |
| `alerts` | Messages to an SNS topic, by label, off by default. events: job_failed, job_timeout, job_stopped, job_succeeded, crawler_failed and quality_failed; the default is all but job_stopped and job_succeeded. Only for jobs, crawlers and rules of this call. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `database_names` | Label of each database to its name, for SQL, and for database_names of other modules such as analytics/lake-formation. | No |
| `table_names` | Label of each table to <database>.<table>, for SQL. | No |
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
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
| `alert_rule_arns` | Rule of each alert to its ARN, <label>-<kind>. Use it in the policy of the SNS topic. | No |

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

`tests/sandbox` makes a bucket, a database with an Iceberg and a JSON table, a crawler, three jobs, a workflow and a schema, then removes all but the database. It starts no job. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Log groups below `/aws-glue/iceberg-...` can stay, because AWS makes them.
- It does not test connections, S3 Tables, keys and messages.

## AWS References

- Versions: https://docs.aws.amazon.com/glue/latest/dg/release-notes.html
- Workers: https://docs.aws.amazon.com/glue/latest/dg/worker-types.html
- Managed scaling: https://docs.aws.amazon.com/glue/latest/dg/scaling-profile.html
- Arguments: https://docs.aws.amazon.com/glue/latest/dg/aws-glue-programming-etl-glue-arguments.html
- S3 Tables in jobs: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-integrating-glue.html
- ARNs of the catalog: https://docs.aws.amazon.com/glue/latest/dg/glue-specifying-resource-arns.html
- Logs: https://docs.aws.amazon.com/glue/latest/dg/monitor-continuous-logging.html
- Lake Formation in jobs: https://docs.aws.amazon.com/glue/latest/dg/security-lf-enable.html
- Clean-up of Iceberg tables: https://docs.aws.amazon.com/glue/latest/dg/table-optimizers.html
- Quality messages: https://docs.aws.amazon.com/glue/latest/dg/data-quality-alerts.html
- Moving away from Python shell: https://docs.aws.amazon.com/glue/latest/dg/pyshell-migration.html
