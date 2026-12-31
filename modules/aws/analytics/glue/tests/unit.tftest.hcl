variables {
  application = "shop"
  environment = "dev"
  name        = "lake"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_glue_job" {
    defaults = { arn = "arn:aws:glue:eu-west-1:111122223333:job/mocked" }
  }

  mock_resource "aws_glue_registry" {
    defaults = { arn = "arn:aws:glue:eu-west-1:111122223333:registry/mocked" }
  }

  mock_resource "aws_glue_connection" {
    defaults = { arn = "arn:aws:glue:eu-west-1:111122223333:connection/shop-dev-lake-crm" }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "arn:aws:glue:eu-west-1:111122223333:integration:0a1b2c3d|mocked" }
  }

  mock_resource "aws_glue_crawler" {
    defaults = { arn = "arn:aws:glue:eu-west-1:111122223333:crawler/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_glue_job.this) + length(aws_glue_crawler.this) + length(aws_glue_connection.this) + length(aws_glue_catalog_database.this) + length(aws_glue_catalog_table.iceberg) + length(aws_glue_catalog_table.files) + length(aws_glue_catalog_table_optimizer.compaction) + length(aws_glue_trigger.this) + length(aws_glue_workflow.this) + length(aws_glue_registry.this) + length(aws_glue_schema.this) + length(aws_glue_data_quality_ruleset.this) + length(aws_glue_security_configuration.this) + length(aws_cloudwatch_event_rule.alert) + length(module.job_roles) + length(module.job_logs) + length(module.optimizer_role) + length(output.alarm_arns) == 0
    error_message = "Without inputs the module makes nothing."
  }
}

run "one_job" {
  command   = apply
  state_key = "all"

  variables {
    jobs = { bronze = { script = "s3://shop-code/jobs/bronze.py" } }
  }

  assert {
    condition     = aws_glue_job.this["bronze"].name == "shop-dev-lake-bronze" && aws_glue_job.this["bronze"].glue_version == "6.1" && aws_glue_job.this["bronze"].number_of_workers == 2 && aws_glue_job.this["bronze"].timeout == 60 && aws_glue_job.this["bronze"].max_retries == 0 && aws_glue_job.this["bronze"].execution_class == "STANDARD" && !aws_glue_job.this["bronze"].job_run_queuing_enabled && one(aws_glue_job.this["bronze"].execution_property).max_concurrent_runs == 1 && one(aws_glue_job.this["bronze"].command).name == "glueetl"
    error_message = "A job has cheap and safe defaults."
  }

  assert {
    condition     = local.worker_types["bronze"] == null && aws_glue_job.this["bronze"].default_arguments["--scaling-profile"] == "balanced" && aws_glue_job.this["bronze"].default_arguments["--datalake-formats"] == "iceberg" && aws_glue_job.this["bronze"].default_arguments["--job-bookmark-option"] == "job-bookmark-disable" && aws_glue_job.this["bronze"].default_arguments["--job-language"] == "python" && aws_glue_job.this["bronze"].default_arguments["--custom-logGroup-prefix"] == "/aws/glue/shop-dev-lake/bronze" && !contains(keys(aws_glue_job.this["bronze"].default_arguments), "--enable-observability-metrics")
    error_message = "AWS picks the Arm worker, and paid metrics are off."
  }

  assert {
    condition     = jsonencode(sort(keys(local.job_statements["bronze"]))) == jsonencode(["CheckQuality", "ListBuckets", "LookAtDefaultDatabase", "LookAtJob", "ReadFiles", "RunJob", "UseKeys", "WriteLogs", "WriteMetrics"]) && jsonencode(local.job_statements["bronze"].ReadFiles.resources) == jsonencode(["arn:aws:s3:::shop-code/jobs/bronze.py"]) && jsonencode(local.job_statements["bronze"].ListBuckets.resources) == jsonencode(["arn:aws:s3:::shop-code"])
    error_message = "Without access the job reads only its script."
  }

  assert {
    condition     = one(aws_glue_security_configuration.this[0].encryption_configuration[0].s3_encryption).s3_encryption_mode == "SSE-KMS" && one(aws_glue_security_configuration.this[0].encryption_configuration[0].s3_encryption).kms_key_arn == var.kms_key_arn && one(aws_glue_security_configuration.this[0].encryption_configuration[0].job_bookmarks_encryption).job_bookmarks_encryption_mode == "CSE-KMS" && one(aws_glue_security_configuration.this[0].encryption_configuration[0].cloudwatch_encryption).cloudwatch_encryption_mode == "DISABLED"
    error_message = "Files and bookmarks use the key. The log groups have it themselves."
  }

  assert {
    condition     = jsonencode(sort(values(local.log_groups))) == jsonencode(["/aws/glue/shop-dev-lake/bronze/error", "/aws/glue/shop-dev-lake/bronze/output"]) && length(module.job_logs) == 2 && output.job_names["bronze"] == "shop-dev-lake-bronze" && output.job_arns["bronze"] == "arn:aws:glue:eu-west-1:111122223333:job/mocked" && output.job_role_arns["bronze"] == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The logs are ready before the first run, and the outputs are there."
  }

  assert {
    condition     = aws_glue_job.this["bronze"].tags["Name"] == "shop-dev-lake-bronze" && aws_glue_job.this["bronze"].tags["ManagedBy"] == "Terraform"
    error_message = "The tags must be there."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags = { Team = "data" }

    databases = {
      raw    = { location = "s3://shop-lake/raw/", description = "Raw" }
      events = { name = "events" }
    }

    linked_databases = {
      sales  = { account_id = "444455556666", database = "sales_gold" }
      stocks = { name = "stocks", account_id = "111122223333", database = "stocks", region = "us-east-1" }
    }

    tables = {
      orders = {
        database     = "raw"
        location     = "s3://shop-lake/raw/orders/"
        columns      = [{ name = "id", type = "long", required = true }, { name = "placed", type = "timestamptz", comment = "UTC" }, { name = "box", type = "{\"type\":\"list\"}" }]
        partition_by = [{ column = "placed", transform = "day" }, { column = "id", transform = "bucket[16]" }, { column = "id" }]
        sort_by      = [{ column = "placed", direction = "desc", nulls = "last" }, { column = "id", transform = "bucket[16]" }]
        key_columns  = ["id"]
        optimize     = { every_hours = 12, compaction = { strategy = "sort", min_files = 5, min_deletes = 2 } }
        properties   = { "write.format.default" = "parquet" }
        kms_key      = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
      }
      no-clean = { database = "raw", location = "s3://shop-lake/raw/x/", columns = [{ name = "id", type = "long" }], optimize = { enabled = false } }
      clicks = {
        database         = "events"
        name             = "web_clicks"
        location         = "s3://shop-lake/clicks/"
        format           = "csv"
        columns          = [{ name = "url", type = "string", comment = "page" }]
        partition_keys   = [{ name = "day", type = "string" }]
        properties       = { "skip.header.line.count" = "1" }
        serde_parameters = { separatorChar = ";" }
      }
    }

    connections = {
      shop    = { url = "jdbc:postgresql://db.example.com:5432/shop", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, network = { subnet_id = "subnet-0123456789abcdef0", availability_zone = "eu-west-1a", security_group_ids = ["sg-0123456789abcdef0"] } }
      kafka   = { type = "KAFKA", url = "b-1.example.com:9096", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } }
      mongo   = { type = "MONGODB", url = "mongodb://db.example.com:27017/shop", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, properties = { ROLE_ARN = "x" } }
      vpc     = { type = "NETWORK", network = { subnet_id = "subnet-0123456789abcdef1", availability_zone = "eu-west-1b", security_group_ids = ["sg-0123456789abcdef1"] } }
      snow    = { type = "SNOWFLAKE", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, properties = { sfUrl = "x.snowflakecomputing.com" } }
      partner = { type = "SLACK", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, oauth2 = { token_url = "https://example.com/token", client_id = "abc", parameters = { a = "b" } } }
    }

    jobs = {
      silver = {
        script             = "s3://shop-code/jobs/silver.py"
        description        = "Clean"
        workers            = 10
        worker_type        = "G.2X"
        flex               = true
        auto_scaling       = false
        timeout_minutes    = 30
        retries            = 1
        concurrent_runs    = 2
        queue              = true
        bookmarks          = true
        arguments          = { "--day" = "today" }
        fixed_arguments    = { "--stage" = "dev" }
        late_after_minutes = 20
        spark_conf         = { "spark.sql.shuffle.partitions" = "10" }
        python_modules     = ["pandas==2.3.0", "s3://shop-code/libs/a.whl"]
        python_files       = ["s3://shop-code/libs/b.zip"]
        jars               = ["s3://shop-code/libs/c.jar"]
        temp_folder        = "s3://shop-temp/glue/"
        spark_ui_folder    = "s3://shop-temp/spark/"
        connections        = ["shop", "vpc", "kafka"]

        access = {
          read_s3         = ["arn:aws:s3:::shop-landing/orders/", "arn:aws:s3:::shop-open"]
          write_s3        = ["arn:aws:s3:::shop-quarantine/orders/"]
          table_buckets   = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-lake", read = ["bronze"], write = ["silver"] } }
          read_databases  = ["events", "sales", "stocks"]
          write_databases = ["raw", "elsewhere"]
          stream_arns     = ["arn:aws:kinesis:eu-west-1:111122223333:stream/clicks"]
          secret_arns     = ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:api-abc"]
          kms_key_arns    = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
          lake_formation  = true
          statements      = { PutEvents = { actions = ["events:PutEvents"], resources = ["arn:aws:events:eu-west-1:111122223333:event-bus/shop"] } }
        }

        managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
        permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
      }
      stream = { script = "s3://shop-code/jobs/stream.py", type = "streaming", maintenance_window = "Sun:10" }
      scala  = { script = "s3://shop-code/jobs/a.scala", scala_class = "GlueApp", glue_version = "5.1", table_format = "none", role = { arn = "arn:aws:iam::111122223333:role/own" } }
    }

    crawlers = {
      files = {
        database       = "raw"
        schedule       = "cron(15 2 * * ? *)"
        table_prefix   = "c_"
        s3             = [{ path = "s3://shop-landing/orders/", exclude = ["**.tmp"], queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:files" }, connection = "vpc" }]
        kms_key_arns   = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
        lake_formation = true
        configuration  = "{\"Version\":1.0}"
        on_delete      = "delete"
      }
      databases = {
        database         = "other"
        jdbc             = [{ connection = "shop", path = "shop/public/%", exclude = ["tmp*"], metadata = ["COMMENTS", "RAWTYPES"] }]
        mongodb          = [{ connection = "mongo", path = "shop/orders" }]
        dynamodb         = [{ table = "orders" }, { table = "arn:aws:dynamodb:eu-west-1:444455556666:table/x", scan_all = true, scan_rate = 0.5 }]
        new_folders_only = true
        role             = { arn = "arn:aws:iam::111122223333:role/own" }
      }
      formats = {
        database = "raw"
        s3       = [{ path = "s3://shop-landing/clicks/", sample_size = 5 }]
        iceberg  = ["s3://shop-ice/a"]
        hudi     = ["s3://shop-hudi"]
        delta    = ["s3://shop-delta/t/"]
      }
      known = { database = "events", catalog = [{ database = "events", tables = ["web_clicks"] }] }
    }

    quality_rules = { orders = { rules = "Rules = [ IsComplete \"id\" ]", table = { database = "raw", name = "orders" } }, plain = { rules = "Rules = [ RowCount > 0 ]" } }
    workflows     = { nightly = { concurrent_runs = 2, properties = { a = "b" } } }

    triggers = {
      start  = { workflow = "nightly", schedule = "cron(0 2 * * ? *)", crawlers = ["files"] }
      then   = { workflow = "nightly", after = { crawlers = ["files"], jobs = ["scala"], any = true }, jobs = ["silver"], arguments = { "--full" = "yes" } }
      event  = { workflow = "nightly", event = { batch_size = 5 }, jobs = ["silver"] }
      manual = { jobs = ["scala"] }
      paused = { jobs = ["scala"], schedule = "cron(0 3 * * ? *)", enabled = false }
    }

    schemas               = { order = { definition = "{}", format = "JSON", compatibility = "FULL" } }
    log_retention_in_days = 7
    optimizer_role        = { permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    alarms                = { create = true, disabled = ["scala_failed"], thresholds = { silver_memory = 80, stream_batch_time = 60000 } }
    alerts                = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:team" }, one = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:team", events = ["job_succeeded"], enabled = false }, late = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:team", events = ["job_late"] } }
  }

  assert {
    condition     = jsonencode([for field in aws_glue_catalog_table.iceberg["orders"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].sort_order[0].fields : [field.source_id, field.direction, field.null_order, field.transform]]) == jsonencode([[2, "desc", "nulls-last", "identity"], [1, "asc", "nulls-first", "bucket[16]"]]) && jsonencode(aws_glue_catalog_table.iceberg["orders"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].schema[0].identifier_field_ids) == jsonencode([1])
    error_message = "The order and the key of the rows must reach Iceberg."
  }

  assert {
    condition     = length(aws_glue_catalog_table.iceberg["no-clean"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].sort_order) == 0 && aws_glue_catalog_table.iceberg["no-clean"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].schema[0].identifier_field_ids == null && !strcontains(terraform_data.iceberg_table["no-clean"].output, "sort_by") && strcontains(terraform_data.iceberg_table["orders"].output, "key_columns")
    error_message = "A table without them stays as it was, also in the note of the first time."
  }

  assert {
    condition     = jsonencode(one(one(one(aws_glue_catalog_table_optimizer.compaction["orders"].configuration).compaction_configuration).iceberg_configuration)) == jsonencode({ delete_file_threshold = 2, min_input_files = 5, strategy = "sort" }) && one(one(one(aws_glue_catalog_table_optimizer.retention["orders"].configuration).retention_configuration).iceberg_configuration).run_rate_in_hours == 12 && one(one(one(aws_glue_catalog_table_optimizer.orphan_files["orders"].configuration).orphan_file_deletion_configuration).iceberg_configuration).run_rate_in_hours == 12
    error_message = "How and how often AWS cleans up must reach it."
  }

  assert {
    condition     = jsonencode(aws_glue_job.this["silver"].non_overridable_arguments) == jsonencode({ "--stage" = "dev" }) && one(aws_glue_job.this["silver"].notification_property).notify_delay_after == 20 && aws_glue_job.this["scala"].non_overridable_arguments == null && length(aws_glue_job.this["scala"].notification_property) == 0
    error_message = "Fixed arguments and the time when a run is late are only there when set."
  }

  assert {
    condition     = jsonencode(one(aws_glue_crawler.this["databases"].jdbc_target).enable_additional_metadata) == jsonencode(["COMMENTS", "RAWTYPES"]) && jsonencode([for target in aws_glue_crawler.this["databases"].dynamodb_target : target.scan_rate]) == jsonencode([null, 0.5])
    error_message = "Metadata and the read rate must reach the crawler."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["late-late"].event_pattern)) == jsonencode({ detail = { jobName = ["shop-dev-lake-silver"], state = ["RUNNING"] }, "detail-type" = ["Glue Job Run Status"], source = ["aws.glue"] })
    error_message = "A late run must send a message, only for jobs with late_after_minutes."
  }

  assert {
    condition     = output.database_names["sales"] == "shop_dev_lake_sales" && output.database_names["stocks"] == "stocks" && aws_glue_catalog_database.link["sales"].target_database[0].catalog_id == "444455556666" && aws_glue_catalog_database.link["sales"].target_database[0].database_name == "sales_gold" && aws_glue_catalog_database.link["stocks"].target_database[0].region == "us-east-1"
    error_message = "A link must point to the database of the other account or Region."
  }

  assert {
    condition     = length(setsubtract(["arn:aws:glue:eu-west-1:111122223333:database/shop_dev_lake_sales", "arn:aws:glue:eu-west-1:444455556666:catalog", "arn:aws:glue:eu-west-1:444455556666:database/sales_gold", "arn:aws:glue:eu-west-1:444455556666:table/sales_gold/*", "arn:aws:glue:us-east-1:111122223333:table/stocks/*"], local.job_statements["silver"].ReadCatalog.resources)) == 0
    error_message = "A job needs the right on the link and on the database behind it."
  }

  assert {
    condition     = output.database_names["raw"] == "shop_dev_lake_raw" && output.database_names["events"] == "events" && aws_glue_catalog_database.this["raw"].location_uri == "s3://shop-lake/raw/" && jsonencode(output.table_names) == jsonencode({ clicks = "events.web_clicks", no-clean = "shop_dev_lake_raw.no_clean", orders = "shop_dev_lake_raw.orders" })
    error_message = "Databases and tables get their names."
  }

  assert {
    condition     = jsonencode([for field in aws_glue_catalog_table.iceberg["orders"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].schema[0].fields : [field.id, field.name, field.type, field.required]]) == jsonencode([[1, "id", "\"long\"", true], [2, "placed", "\"timestamptz\"", false], [3, "box", "{\"type\":\"list\"}", false]])
    error_message = "Columns must reach Iceberg with their number."
  }

  assert {
    condition     = jsonencode([for field in aws_glue_catalog_table.iceberg["orders"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].partition_spec[0].fields : [field.name, field.source_id, field.transform]]) == jsonencode([["placed_day", 2, "day"], ["id_bucket_16", 1, "bucket[16]"], ["id", 1, "identity"]]) && length(aws_glue_catalog_table.iceberg["no-clean"].open_table_format_input[0].iceberg_input[0].iceberg_table_input[0].partition_spec) == 0
    error_message = "Partitions name their column."
  }

  assert {
    condition     = jsonencode(keys(aws_glue_catalog_table_optimizer.compaction)) == jsonencode(["orders"]) && one(one(aws_glue_catalog_table_optimizer.retention["orders"].configuration).retention_configuration).iceberg_configuration[0].snapshot_retention_period_in_days == 5 && one(one(aws_glue_catalog_table_optimizer.orphan_files["orders"].configuration).orphan_file_deletion_configuration).iceberg_configuration[0].orphan_file_retention_period_in_days == 3 && length(module.optimizer_role) == 1
    error_message = "Iceberg tables are cleaned up, unless it is off."
  }

  assert {
    condition     = jsonencode(local.optimizer_statements.ChangeFiles.resources) == jsonencode(["arn:aws:s3:::shop-lake/raw/orders/*"]) && jsonencode(local.optimizer_statements.ListBuckets.resources) == jsonencode(["arn:aws:s3:::shop-lake"]) && contains(local.optimizer_statements.ChangeTables.resources, "arn:aws:glue:eu-west-1:111122223333:table/shop_dev_lake_raw/orders") && length(local.optimizer_statements.UseKeys.resources) == 2
    error_message = "The clean-up may change only its tables."
  }

  assert {
    condition     = aws_glue_catalog_table.files["clicks"].parameters["classification"] == "csv" && aws_glue_catalog_table.files["clicks"].parameters["skip.header.line.count"] == "1" && aws_glue_catalog_table.files["clicks"].storage_descriptor[0].ser_de_info[0].parameters["separatorChar"] == ";" && aws_glue_catalog_table.files["clicks"].storage_descriptor[0].ser_de_info[0].serialization_library == "org.apache.hadoop.hive.serde2.OpenCSVSerde" && one(aws_glue_catalog_table.files["clicks"].partition_keys).name == "day" && one(aws_glue_catalog_table.files["clicks"].storage_descriptor[0].columns).name == "url"
    error_message = "A table over files has its format."
  }

  assert {
    condition     = jsonencode(nonsensitive(aws_glue_connection.this["shop"].connection_properties)) == jsonencode({ JDBC_CONNECTION_URL = "jdbc:postgresql://db.example.com:5432/shop", JDBC_ENFORCE_SSL = "true", SECRET_ID = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }) && one(aws_glue_connection.this["shop"].physical_connection_requirements).subnet_id == "subnet-0123456789abcdef0" && one(aws_glue_connection.this["shop"].physical_connection_requirements).availability_zone == "eu-west-1a"
    error_message = "JDBC uses TLS and a secret."
  }

  assert {
    condition     = nonsensitive(aws_glue_connection.this["kafka"].connection_properties)["KAFKA_SASL_SCRAM_SECRETS_ARN"] == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" && nonsensitive(aws_glue_connection.this["kafka"].connection_properties)["KAFKA_SASL_MECHANISM"] == "SCRAM-SHA-512" && nonsensitive(aws_glue_connection.this["kafka"].connection_properties)["KAFKA_SSL_ENABLED"] == "true" && nonsensitive(aws_glue_connection.this["mongo"].connection_properties)["CONNECTION_URL"] == "mongodb://db.example.com:27017/shop" && jsondecode(nonsensitive(aws_glue_connection.this["snow"].connection_properties)["SparkProperties"]).secretId == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" && length(nonsensitive(aws_glue_connection.this["vpc"].connection_properties)) == 0
    error_message = "Each type has its own settings."
  }

  assert {
    condition     = nonsensitive(one(aws_glue_connection.this["partner"].authentication_configuration).secret_arn) == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" && nonsensitive(one(one(aws_glue_connection.this["partner"].authentication_configuration).oauth2_properties).oauth2_grant_type) == "CLIENT_CREDENTIALS" && !contains(keys(nonsensitive(aws_glue_connection.this["partner"].connection_properties)), "SECRET_ID")
    error_message = "OAuth takes the client secret from the secret."
  }

  assert {
    condition     = aws_glue_job.this["silver"].worker_type == "G.2X" && aws_glue_job.this["silver"].execution_class == "FLEX" && aws_glue_job.this["silver"].number_of_workers == 10 && aws_glue_job.this["silver"].timeout == 30 && aws_glue_job.this["silver"].max_retries == 1 && one(aws_glue_job.this["silver"].execution_property).max_concurrent_runs == 2 && aws_glue_job.this["silver"].job_run_queuing_enabled && jsonencode(aws_glue_job.this["silver"].connections) == jsonencode(["shop-dev-lake-shop", "shop-dev-lake-vpc", "shop-dev-lake-kafka"]) && one(aws_glue_job.this["silver"].command).script_location == "s3://shop-code/jobs/silver.py"
    error_message = "The settings of a job must reach AWS."
  }

  assert {
    condition     = jsonencode({ for key, value in aws_glue_job.this["silver"].default_arguments : key => value if key != "--conf" }) == jsonencode({ "--TempDir" = "s3://shop-temp/glue/", "--additional-python-modules" = "pandas==2.3.0,s3://shop-code/libs/a.whl", "--custom-logGroup-prefix" = "/aws/glue/shop-dev-lake/silver", "--datalake-formats" = "iceberg", "--day" = "today", "--enable-observability-metrics" = "true", "--enable-spark-ui" = "true", "--extra-jars" = "s3://shop-code/libs/c.jar", "--extra-py-files" = "s3://shop-code/libs/b.zip", "--job-bookmark-option" = "job-bookmark-enable", "--job-language" = "python", "--scaling-profile" = "disabled", "--spark-event-logs-path" = "s3://shop-temp/spark/" })
    error_message = "The arguments must be complete."
  }

  assert {
    condition     = strcontains(aws_glue_job.this["silver"].default_arguments["--conf"], "spark.sql.catalog.lake.glue.id=111122223333:s3tablescatalog/shop-lake --conf ") && strcontains(aws_glue_job.this["silver"].default_arguments["--conf"], "spark.sql.catalog.lake.warehouse=s3://shop-lake/warehouse/") && strcontains(aws_glue_job.this["silver"].default_arguments["--conf"], "spark.sql.shuffle.partitions=10") && strcontains(aws_glue_job.this["silver"].default_arguments["--conf"], "spark.sql.catalog.lake.glue.lakeformation-enabled=true") && !startswith(aws_glue_job.this["silver"].default_arguments["--conf"], "--conf")
    error_message = "Spark must know the table bucket."
  }

  assert {
    condition     = one(aws_glue_job.this["stream"].command).name == "gluestreaming" && local.worker_types["stream"] == "G.025X" && aws_glue_job.this["stream"].execution_class == null && aws_glue_job.this["stream"].maintenance_window == "Sun:10" && aws_glue_job.this["stream"].default_arguments["--enable-auto-scaling"] == "true" && aws_glue_job.this["stream"].default_arguments["--enable-metrics"] == "true" && !contains(keys(aws_glue_job.this["stream"].default_arguments), "--scaling-profile") && !contains(keys(aws_glue_job.this["stream"].default_arguments), "--job-bookmark-option")
    error_message = "AWS refuses the scaling profile for streaming."
  }

  assert {
    condition     = aws_glue_job.this["scala"].role_arn == "arn:aws:iam::111122223333:role/own" && aws_glue_job.this["scala"].default_arguments["--class"] == "GlueApp" && aws_glue_job.this["scala"].default_arguments["--job-language"] == "scala" && !contains(keys(aws_glue_job.this["scala"].default_arguments), "--conf") && !contains(keys(aws_glue_job.this["scala"].default_arguments), "--scaling-profile") && aws_glue_job.this["scala"].worker_type == "G.1X" && jsonencode(keys(module.job_roles)) == jsonencode(["silver", "stream"])
    error_message = "An own role, Scala and an older version must work."
  }

  assert {
    condition     = jsonencode(local.job_statements["silver"].ReadFiles.resources) == jsonencode(["arn:aws:s3:::shop-landing/orders/*", "arn:aws:s3:::shop-open/*", "arn:aws:s3:::shop-code/jobs/silver.py", "arn:aws:s3:::shop-code/libs/b.zip", "arn:aws:s3:::shop-code/libs/c.jar", "arn:aws:s3:::shop-code/libs/a.whl"]) && jsonencode(local.job_statements["silver"].WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-quarantine/orders/*", "arn:aws:s3:::shop-temp/glue/*", "arn:aws:s3:::shop-temp/spark/*"]) && !contains(local.job_statements["silver"].ReadFiles.actions, "s3:PutObject")
    error_message = "The role may use only the named files."
  }

  assert {
    condition     = jsonencode(local.job_statements["silver"].ReadTablesLake.conditions) == jsonencode([{ test = "StringEquals", values = ["bronze", "silver"], variable = "s3tables:namespace" }]) && jsonencode(local.job_statements["silver"].WriteTablesLake.conditions) == jsonencode([{ test = "StringEquals", values = ["silver"], variable = "s3tables:namespace" }]) && !contains(local.job_statements["silver"].ReadTablesLake.actions, "s3tables:PutTableData") && jsonencode(local.job_statements["silver"].WriteTablesLake.resources) == jsonencode(["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-lake", "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-lake/table/*"])
    error_message = "It reads bronze and writes only silver."
  }

  assert {
    condition     = jsonencode(local.job_statements["silver"].ChangeTableCatalogs.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog", "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/shop-lake", "arn:aws:glue:eu-west-1:111122223333:database/s3tablescatalog/shop-lake/silver", "arn:aws:glue:eu-west-1:111122223333:table/s3tablescatalog/shop-lake/silver/*"]) && contains(local.job_statements["silver"].LookAtTableCatalogs.resources, "arn:aws:glue:eu-west-1:111122223333:table/s3tablescatalog/shop-lake/bronze/*")
    error_message = "The same for the catalog."
  }

  assert {
    condition     = jsonencode(local.job_statements["silver"].WriteCatalog.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/shop_dev_lake_raw", "arn:aws:glue:eu-west-1:111122223333:table/shop_dev_lake_raw/*", "arn:aws:glue:eu-west-1:111122223333:database/elsewhere", "arn:aws:glue:eu-west-1:111122223333:table/elsewhere/*"]) && contains(local.job_statements["silver"].ReadCatalog.resources, "arn:aws:glue:eu-west-1:111122223333:database/events") && !contains(local.job_statements["silver"].WriteCatalog.actions, "glue:DeleteTable")
    error_message = "Labels and names of databases work."
  }

  assert {
    condition     = jsonencode(local.job_statements["silver"].ReadSecrets.resources) == jsonencode(["arn:aws:secretsmanager:eu-west-1:111122223333:secret:api-abc", "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc"]) && jsonencode(local.job_statements["silver"].UseKeys.resources) == jsonencode([var.kms_key_arn, "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]) && jsonencode(local.job_statements["silver"].MakeNetworkInterface.resources) == jsonencode(["arn:aws:ec2:eu-west-1:111122223333:network-interface/*", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0123456789abcdef0", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0123456789abcdef1", "arn:aws:ec2:eu-west-1:111122223333:security-group/sg-0123456789abcdef0", "arn:aws:ec2:eu-west-1:111122223333:security-group/sg-0123456789abcdef1"]) && local.job_statements["silver"].PutEvents.actions[0] == "events:PutEvents" && contains(keys(local.job_statements["silver"]), "UseLakeFormation") && contains(local.job_statements["silver"].ReadStreams.resources, "arn:aws:kinesis:eu-west-1:111122223333:stream/clicks") && contains(local.job_statements["silver"].UseConnections.resources, "arn:aws:glue:eu-west-1:111122223333:connection/shop-dev-lake-shop")
    error_message = "Secrets, keys, network and own statements must be there."
  }

  assert {
    condition     = aws_glue_crawler.this["files"].database_name == "shop_dev_lake_raw" && aws_glue_crawler.this["files"].schedule == "cron(15 2 * * ? *)" && one(aws_glue_crawler.this["files"].recrawl_policy).recrawl_behavior == "CRAWL_EVENT_MODE" && one(aws_glue_crawler.this["files"].schema_change_policy).update_behavior == "UPDATE_IN_DATABASE" && one(aws_glue_crawler.this["files"].schema_change_policy).delete_behavior == "DELETE_FROM_DATABASE" && one(aws_glue_crawler.this["files"].s3_target).event_queue_arn == "arn:aws:sqs:eu-west-1:111122223333:files" && one(aws_glue_crawler.this["files"].s3_target).connection_name == "shop-dev-lake-vpc" && one(aws_glue_crawler.this["formats"].s3_target).sample_size == 5 && length(aws_glue_crawler.this["formats"].iceberg_target) + length(aws_glue_crawler.this["formats"].hudi_target) + length(aws_glue_crawler.this["formats"].delta_target) == 3 && one(aws_glue_crawler.this["files"].lake_formation_configuration).use_lake_formation_credentials
    error_message = "A crawler has its sources."
  }

  assert {
    condition     = one(aws_glue_crawler.this["databases"].recrawl_policy).recrawl_behavior == "CRAWL_NEW_FOLDERS_ONLY" && one(aws_glue_crawler.this["databases"].schema_change_policy).update_behavior == "LOG" && one(aws_glue_crawler.this["databases"].jdbc_target).path == "shop/public/%" && one(aws_glue_crawler.this["databases"].mongodb_target).connection_name == "shop-dev-lake-mongo" && length(aws_glue_crawler.this["databases"].dynamodb_target) == 2 && one(aws_glue_crawler.this["known"].catalog_target).database_name == "events" && aws_glue_crawler.this["databases"].role == "arn:aws:iam::111122223333:role/own" && jsonencode(keys(module.crawler_roles)) == jsonencode(["files", "formats", "known"])
    error_message = "Databases can be a source."
  }

  assert {
    condition     = jsondecode(aws_glue_crawler.this["known"].configuration).Grouping.TableGroupingPolicy == "CombineCompatibleSchemas" && aws_glue_crawler.this["formats"].configuration == null && jsondecode(aws_glue_crawler.this["files"].configuration).Version == 1
    error_message = "A crawler of known tables has the configuration that AWS adds itself, so that a second plan shows no change."
  }

  assert {
    condition     = jsonencode(local.crawler_statements["files"].ReadFiles.resources) == jsonencode(["arn:aws:s3:::shop-landing/orders/*"]) && jsonencode(local.crawler_statements["formats"].ReadFiles.resources) == jsonencode(["arn:aws:s3:::shop-landing/clicks/*", "arn:aws:s3:::shop-ice/a*", "arn:aws:s3:::shop-hudi/*", "arn:aws:s3:::shop-delta/t/*"]) && jsonencode(local.crawler_statements["files"].ReadQueues.resources) == jsonencode(["arn:aws:sqs:eu-west-1:111122223333:files"]) && jsonencode(local.crawler_statements["files"].WriteCatalog.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/shop_dev_lake_raw", "arn:aws:glue:eu-west-1:111122223333:table/shop_dev_lake_raw/*"]) && contains(keys(local.crawler_statements["files"]), "MakeNetworkInterface")
    error_message = "A crawler reads only its sources and writes only its database."
  }

  assert {
    condition     = one(aws_glue_data_quality_ruleset.this["orders"].target_table).database_name == "shop_dev_lake_raw" && length(aws_glue_data_quality_ruleset.this["plain"].target_table) == 0 && output.quality_rule_names["plain"] == "shop-dev-lake-plain" && aws_glue_schema.this["order"].compatibility == "FULL" && aws_glue_registry.this[0].registry_name == "shop-dev-lake"
    error_message = "Rules and schemas must be there."
  }

  assert {
    condition     = aws_glue_trigger.this["start"].type == "SCHEDULED" && aws_glue_trigger.this["start"].start_on_creation && aws_glue_trigger.this["then"].type == "CONDITIONAL" && one(aws_glue_trigger.this["then"].predicate).logical == "ANY" && length(one(aws_glue_trigger.this["then"].predicate).conditions) == 2 && one(aws_glue_trigger.this["then"].actions).arguments["--full"] == "yes" && aws_glue_trigger.this["event"].type == "EVENT" && one(aws_glue_trigger.this["event"].event_batching_condition).batch_size == 5 && aws_glue_trigger.this["start"].enabled && aws_glue_trigger.this["event"].enabled && aws_glue_trigger.this["paused"].type == "SCHEDULED" && !aws_glue_trigger.this["paused"].enabled && one(aws_glue_trigger.this["start"].actions).crawler_name == "shop-dev-lake-files" && aws_glue_workflow.this["nightly"].max_concurrent_runs == 2
    error_message = "Each trigger has its type."
  }

  assert {
    condition     = aws_glue_trigger.this["manual"].type == "ON_DEMAND" && !aws_glue_trigger.this["manual"].enabled
    error_message = "A trigger by hand must not run its jobs in the apply."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["silver_failed", "silver_memory", "stream_batch_time", "stream_failed"]) && jsonencode(local.alarms["silver_failed"].dimensions) == jsonencode({ JobName = "shop-dev-lake-silver", JobRunId = "ALL", ObservabilityGroup = "error", Type = "count" }) && local.alarms["silver_memory"].threshold == 0.8
    error_message = "Alarms are for single jobs, and AWS counts memory from 0 to 1."
  }

  assert {
    condition     = jsonencode(keys(output.alert_rule_arns)) == jsonencode(["late-late", "one-jobs", "team-crawlers", "team-jobs", "team-quality-jobs", "team-quality-tables"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["one-jobs"].event_pattern)) == jsonencode({ detail = { jobName = ["shop-dev-lake-scala", "shop-dev-lake-silver", "shop-dev-lake-stream"], state = ["SUCCEEDED"] }, "detail-type" = ["Glue Job State Change"], source = ["aws.glue"] }) && aws_cloudwatch_event_rule.alert["one-jobs"].state == "DISABLED" && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["team-jobs"].event_pattern).detail.state) == jsonencode(["FAILED", "TIMEOUT"]) && jsondecode(aws_cloudwatch_event_rule.alert["team-quality-tables"].event_pattern).detail.context.contextType[0] == "GLUE_DATA_CATALOG" && !strcontains(aws_cloudwatch_event_rule.alert["one-jobs"].event_pattern, "$or")
    error_message = "One event must work without $or, and only for own jobs."
  }

  assert {
    condition     = alltrue([for names in [output.crawler_names, output.crawler_arns, output.crawler_role_arns] : length(names) == 4]) && length(output.connection_names) == 6 && output.workflow_names["nightly"] == "shop-dev-lake-nightly" && length(output.workflow_arns) == 1 && length(output.schema_arns) == 1
    error_message = "The outputs must be there."
  }
}

run "everything_off_again" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_glue_job.this) + length(aws_glue_crawler.this) + length(aws_glue_connection.this) + length(aws_glue_catalog_database.this) + length(aws_glue_catalog_table.iceberg) + length(aws_glue_catalog_table.files) + length(aws_glue_catalog_table_optimizer.compaction) + length(aws_glue_trigger.this) + length(aws_glue_workflow.this) + length(aws_glue_registry.this) + length(aws_glue_schema.this) + length(aws_glue_data_quality_ruleset.this) + length(aws_glue_security_configuration.this) + length(aws_cloudwatch_event_rule.alert) + length(module.job_roles) + length(module.job_logs) + length(module.optimizer_role) + length(output.alarm_arns) == 0
    error_message = "Without inputs the module makes nothing."
  }
}

run "aws_key" {
  command   = apply
  state_key = "awskey"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    jobs        = { a = { script = "s3://b/a.py" } }
  }

  assert {
    condition     = one(aws_glue_security_configuration.this[0].encryption_configuration[0].s3_encryption).s3_encryption_mode == "DISABLED" && one(aws_glue_security_configuration.this[0].encryption_configuration[0].job_bookmarks_encryption).job_bookmarks_encryption_mode == "DISABLED" && length(data.aws_kms_key.this) == 0 && !contains(keys(local.job_statements["a"]), "UseKeys")
    error_message = "With aws_key the bucket decides."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    jobs     = { a = { script = "s3://b/a.py", description = null, type = null, glue_version = null, workers = null, worker_type = null, auto_scaling = null, timeout_minutes = null, retries = null, concurrent_runs = null, flex = null, queue = null, bookmarks = null, maintenance_window = null, arguments = null, spark_conf = null, python_modules = null, python_files = null, jars = null, scala_class = null, table_format = null, temp_folder = null, spark_ui_folder = null, connections = null, access = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null } }
    crawlers = { c = { database = "x", s3 = [{ path = "s3://b" }], on_change = null, on_delete = null, iceberg = null, jdbc = null, role = null } }
    alarms   = { create = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_glue_job.this["a"].number_of_workers == 2 && aws_glue_job.this["a"].timeout == 60 && length(module.job_roles) == 1 && one(aws_glue_crawler.this["c"].schema_change_policy).delete_behavior == "LOG" && one(aws_glue_crawler.this["c"].recrawl_policy).recrawl_behavior == "CRAWL_EVERYTHING" && jsonencode(local.crawler_statements["c"].ReadFiles.resources) == jsonencode(["arn:aws:s3:::b/*"])
    error_message = "Null must be the same as not set."
  }
}

run "short_access" {
  command   = apply
  state_key = "short"

  variables {
    jobs = { a = { script = "s3://b/a.py", access = { table_buckets = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-lake", read = ["gold"] } } } } }
  }

  assert {
    condition     = !contains(keys(local.job_statements["a"]), "WriteTablesLake") && !contains(keys(local.job_statements["a"]), "ChangeTableCatalogs") && !contains(keys(local.job_statements["a"]), "WriteFiles") && !strcontains(aws_glue_job.this["a"].default_arguments["--conf"], "lakeformation")
    error_message = "Reading alone gives no right to write."
  }
}

run "china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = module.job_roles["a"].data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    jobs        = { a = { script = "s3://b/a.py", access = { read_databases = ["x"] }, role = null } }
  }

  assert {
    condition     = local.job_statements["a"].ReadFiles.resources[0] == "arn:aws-cn:s3:::b/a.py" && local.job_statements["a"].ReadCatalog.resources[1] == "arn:aws-cn:glue:cn-north-1:111122223333:database/x"
    error_message = "ARNs must have the right partition."
  }
}

run "table_before" {
  command   = apply
  state_key = "guard"

  variables {
    databases = { d = {} }
    tables    = { t = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }] } }
  }

  assert {
    condition     = output.table_names["t"] == "shop_dev_lake_d.t"
    error_message = "The table must exist."
  }
}

run "iceberg_columns_fails" {
  command   = plan
  state_key = "guard"

  variables {
    databases = { d = {} }
    tables    = { t = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "int" }] } }
  }

  expect_failures = [terraform_data.iceberg_table]
}

run "database_name_fails" {
  command   = plan
  state_key = "guard"

  variables {
    databases = { d = { name = "other" } }
  }

  expect_failures = [aws_glue_catalog_database.this]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(120) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "link_label_fails" {
  command = plan

  variables {
    databases        = { sales = {} }
    linked_databases = { sales = { account_id = "444455556666", database = "sales" } }
  }

  expect_failures = [var.linked_databases]
}

run "link_name_fails" {
  command = plan

  variables {
    linked_databases = { sales = { account_id = "444455556666", database = "Sales.Gold" } }
  }

  expect_failures = [var.linked_databases]
}

run "link_account_fails" {
  command = plan

  variables {
    linked_databases = { sales = { account_id = "4444", database = "sales" } }
  }

  expect_failures = [var.linked_databases]
}

run "link_region_fails" {
  command = plan

  variables {
    linked_databases = { sales = { account_id = "444455556666", database = "sales", region = "Ireland" } }
  }

  expect_failures = [var.linked_databases]
}

run "database_label_fails" {
  command = plan

  variables {
    databases = { A = {} }
  }

  expect_failures = [var.databases]
}

run "database_name_characters_fails" {
  command = plan

  variables {
    databases = { a = { name = "A-b" } }
  }

  expect_failures = [var.databases]
}

run "database_location_fails" {
  command = plan

  variables {
    databases = { a = { location = "b" } }
  }

  expect_failures = [var.databases]
}

run "allowed_values" {
  command = plan

  variables {
    connections = {
      crawl-snowflake = { url = "jdbc:snowflake://shop.snowflakecomputing.com/?user=reader&db=shop&role=read&warehouse=small", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } }
      own-login       = { type = "POSTGRESQL", properties = { HOST = "db.example.com" }, secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, oauth2 = { token_url = "https://example.com/token", client_id = "abc" } }
      kafka           = { type = "KAFKA", url = "b-1.example.com:9094" }
    }

    jobs = {
      many   = { script = "s3://b/a.py", concurrent_runs = 4000 }
      stream = { script = "s3://b/a.py", type = "streaming", worker_type = "G.2X" }
    }

    tables = {
      one   = { database = "d", location = "s3://b/one/", columns = [{ name = "id", type = "long" }] }
      one2  = { database = "d", location = "s3://b/one2/", columns = [{ name = "id", type = "long" }] }
      again = { database = "e", location = "s3://b/two/", columns = [{ name = "id", type = "long" }], optimize = { enabled = false } }
      two   = { database = "d", location = "s3://b/two/", columns = [{ name = "id", type = "long" }], optimize = { enabled = false } }
    }
  }

  assert {
    condition     = strcontains(nonsensitive(aws_glue_connection.this["crawl-snowflake"].connection_properties)["JDBC_CONNECTION_URL"], "?user=reader&") && one(aws_glue_job.this["many"].execution_property).max_concurrent_runs == 4000 && local.worker_types["stream"] == "G.2X" && length(aws_glue_catalog_table_optimizer.orphan_files) == 2
    error_message = "What AWS allows must pass."
  }
}

run "table_label_fails" {
  command = plan

  variables {
    tables = { A = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }] } }
  }

  expect_failures = [var.tables]
}

run "table_name_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", name = "A", columns = [{ name = "id", type = "long" }] } }
  }

  expect_failures = [var.tables]
}

run "table_format_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", format = "xml", columns = [{ name = "id", type = "long" }] } }
  }

  expect_failures = [var.tables]
}

run "table_columns_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", columns = [] } }
  }

  expect_failures = [var.tables]
}

run "table_partition_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }], partition_by = [{ column = "x" }] } }
  }

  expect_failures = [var.tables]
}

run "table_partition_keys_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }], partition_keys = [{ name = "d", type = "string" }] } }
  }

  expect_failures = [var.tables]
}

run "table_required_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", format = "json", columns = [{ name = "id", type = "int", required = true }] } }
  }

  expect_failures = [var.tables]
}

run "table_optimize_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }], optimize = { snapshot_days = 0 } } }
  }

  expect_failures = [var.tables]
}

run "table_same_location_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }] }, b = { database = "e", location = "s3://b/t/", columns = [{ name = "id", type = "long" }] } }
  }

  expect_failures = [var.tables]
}

run "table_location_inside_fails" {
  command = plan

  variables {
    tables = { a = { database = "d", location = "s3://b/t/", columns = [{ name = "id", type = "long" }] }, b = { database = "d", location = "s3://b/t/new/", format = "json", columns = [{ name = "id", type = "long" }] } }
  }

  expect_failures = [var.tables]
}

run "optimizer_role_fails" {
  command = plan

  variables {
    optimizer_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.optimizer_role]
}

run "connection_label_fails" {
  command = plan

  variables {
    connections = { A = { url = "jdbc:x", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
  }

  expect_failures = [var.connections]
}

run "connection_url_fails" {
  command = plan

  variables {
    connections = { a = { type = "JDBC", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
  }

  expect_failures = [var.connections]
}

run "connection_network_fails" {
  command = plan

  variables {
    connections = { a = { type = "NETWORK" } }
  }

  expect_failures = [var.connections]
}

run "connection_secret_fails" {
  command = plan

  variables {
    connections = { a = { url = "jdbc:x", secret = { arn = "x" } } }
  }

  expect_failures = [var.connections]
}

run "connection_login_fails" {
  command = plan

  variables {
    connections = { a = { url = "jdbc:postgresql://db.example.com:5432/shop" } }
  }

  expect_failures = [var.connections]
}

run "connection_mongodb_login_fails" {
  command = plan

  variables {
    connections = { a = { type = "MONGODB", url = "mongodb://db.example.com:27017/shop" } }
  }

  expect_failures = [var.connections]
}

run "connection_database_type_fails" {
  command = plan

  variables {
    connections = { a = { type = "POSTGRESQL", properties = { HOST = "db.example.com" }, secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
  }

  expect_failures = [var.connections]
}

run "connection_password_fails" {
  command = plan

  variables {
    connections = { a = { url = "jdbc:x", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, properties = { PASSWORD = "x" } } }
  }

  expect_failures = [var.connections]
}

run "connection_url_password_fails" {
  command = plan

  variables {
    connections = { a = { url = "jdbc:x?password=y", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
  }

  expect_failures = [var.connections]
}

run "connection_url_user_name_fails" {
  command = plan

  variables {
    connections = { a = { url = "jdbc:postgresql://db.example.com:5432/shop?user=reader", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
  }

  expect_failures = [var.connections]
}

run "connection_url_user_fails" {
  command = plan

  variables {
    connections = { a = { type = "MONGODB", url = "mongodb://a:b@c/d", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
  }

  expect_failures = [var.connections]
}

run "connection_subnet_fails" {
  command = plan

  variables {
    connections = { a = { url = "jdbc:x", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" }, network = { subnet_id = "x", availability_zone = "a", security_group_ids = ["sg-0123456789abcdef0"] } } }
  }

  expect_failures = [var.connections]
}

run "connection_oauth2_fails" {
  command = plan

  variables {
    connections = { a = { type = "SLACK", oauth2 = { token_url = "https://x", client_id = "a" } } }
  }

  expect_failures = [var.connections]
}

run "job_label_fails" {
  command = plan

  variables {
    jobs = { A = { script = "s3://b/a.py" } }
  }

  expect_failures = [var.jobs]
}

run "job_script_fails" {
  command = plan

  variables {
    jobs = { a = { script = "a.py" } }
  }

  expect_failures = [var.jobs]
}

run "job_type_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", type = "pythonshell" } }
  }

  expect_failures = [var.jobs]
}

run "job_version_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", glue_version = "4.0" } }
  }

  expect_failures = [var.jobs]
}

run "job_worker_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", worker_type = "Z.2X" } }
  }

  expect_failures = [var.jobs]
}

run "job_small_worker_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", worker_type = "G.025X" } }
  }

  expect_failures = [var.jobs]
}

run "job_stream_worker_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", type = "streaming", worker_type = "G.4X" } }
  }

  expect_failures = [var.jobs]
}

run "job_concurrent_runs_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", concurrent_runs = 0 } }
  }

  expect_failures = [var.jobs]
}

run "job_workers_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", workers = 1 } }
  }

  expect_failures = [var.jobs]
}

run "job_fine_grained_access_workers_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", arguments = { "--enable-lakeformation-fine-grained-access" = "true" } } }
  }

  expect_failures = [var.jobs]
}

run "job_fine_grained_access_fixed_workers_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", workers = 3, fixed_arguments = { "--enable-lakeformation-fine-grained-access" = "true" } } }
  }

  expect_failures = [var.jobs]
}

run "job_more_workers" {
  command = plan

  variables {
    jobs = {
      rows   = { script = "s3://b/a.py", workers = 4, arguments = { "--enable-lakeformation-fine-grained-access" = "true" } }
      big    = { script = "s3://b/a.py", workers = 20 }
      stream = { script = "s3://b/a.py", type = "streaming" }
    }
  }

  assert {
    condition     = aws_glue_job.this["rows"].number_of_workers == 4 && aws_glue_job.this["big"].number_of_workers == 20 && aws_glue_job.this["stream"].number_of_workers == 2 && aws_glue_job.this["stream"].worker_type == "G.025X"
    error_message = "More workers work, and a streaming job has the smallest worker."
  }
}

run "job_timeout_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", timeout_minutes = 10081 } }
  }

  expect_failures = [var.jobs]
}

run "job_flex_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", flex = true, worker_type = "G.4X" } }
  }

  expect_failures = [var.jobs]
}

run "job_window_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", maintenance_window = "Sun:10" } }
  }

  expect_failures = [var.jobs]
}

run "job_stream_bookmarks_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", type = "streaming", bookmarks = true } }
  }

  expect_failures = [var.jobs]
}

run "job_argument_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", arguments = { day = "x" } } }
  }

  expect_failures = [var.jobs]
}

run "job_reserved_argument_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", arguments = { "--conf" = "x" } } }
  }

  expect_failures = [var.jobs]
}

run "job_table_format_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", table_format = "x" } }
  }

  expect_failures = [var.jobs]
}

run "job_folder_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", temp_folder = "s3://b/x" } }
  }

  expect_failures = [var.jobs]
}

run "job_connection_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", connections = ["x"] } }
  }

  expect_failures = [var.jobs]
}

run "job_s3_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", access = { read_s3 = ["arn:aws:s3:::b/*"] } } }
  }

  expect_failures = [var.jobs]
}

run "job_table_bucket_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", access = { table_buckets = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-lake" } } } } }
  }

  expect_failures = [var.jobs]
}

run "job_table_bucket_format_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", table_format = "none", access = { table_buckets = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-lake", read = ["a"] } } } } }
  }

  expect_failures = [var.jobs]
}

run "job_stream_arn_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", access = { stream_arns = ["x"] } } }
  }

  expect_failures = [var.jobs]
}

run "job_role_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", role = { arn = "x" } } }
  }

  expect_failures = [var.jobs]
}

run "job_role_and_access_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", role = { arn = "arn:aws:iam::111122223333:role/a" }, access = { read_s3 = ["arn:aws:s3:::b"] } } }
  }

  expect_failures = [var.jobs]
}

run "job_policy_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", managed_policy_arns = ["x"] } }
  }

  expect_failures = [var.jobs]
}

run "crawler_label_fails" {
  command = plan

  variables {
    crawlers = { A = { database = "d", s3 = [{ path = "s3://b/" }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_source_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_path_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "b" }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_change_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], on_change = "x" } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_schedule_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], schedule = "x" } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_connection_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", jdbc = [{ connection = "x", path = "a" }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_sample_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/", sample_size = 250 }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_queue_sample_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/", sample_size = 5, queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:files" } }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_queue_sources_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/x/", queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:files" } }, { path = "s3://b/y/" }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_catalog_sources_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], catalog = [{ database = "d", tables = ["t"] }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_configuration_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], configuration = "x" } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_catalog_delete_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", catalog = [{ database = "d", tables = ["t"] }], on_delete = "deprecate" } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_key_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], kms_key_arns = ["x"] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_role_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], role = { arn = "x" } } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_policy_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "d", s3 = [{ path = "s3://b/" }], managed_policy_arns = ["x"] } }
  }

  expect_failures = [var.crawlers]
}

run "quality_label_fails" {
  command = plan

  variables {
    quality_rules = { A = { rules = "Rules = [ RowCount > 0 ]" } }
  }

  expect_failures = [var.quality_rules]
}

run "quality_text_fails" {
  command = plan

  variables {
    quality_rules = { a = { rules = "x" } }
  }

  expect_failures = [var.quality_rules]
}

run "workflow_label_fails" {
  command = plan

  variables {
    workflows = { A = {} }
  }

  expect_failures = [var.workflows]
}

run "workflow_runs_fails" {
  command = plan

  variables {
    workflows = { a = { concurrent_runs = 0 } }
  }

  expect_failures = [var.workflows]
}

run "trigger_label_fails" {
  command = plan

  variables {
    jobs     = { a = { script = "s3://b/a.py" } }
    triggers = { A = { jobs = ["a"] } }
  }

  expect_failures = [var.triggers]
}

run "trigger_two_kinds_fails" {
  command = plan

  variables {
    jobs     = { a = { script = "s3://b/a.py" } }
    triggers = { a = { jobs = ["a"], schedule = "cron(0 1 * * ? *)", after = { jobs = ["a"] } } }
  }

  expect_failures = [var.triggers]
}

run "trigger_job_fails" {
  command = plan

  variables {
    triggers = { a = { jobs = ["x"] } }
  }

  expect_failures = [var.triggers]
}

run "trigger_crawlers_fails" {
  command = plan

  variables {
    crawlers = { for label in ["a", "b", "c"] : label => { database = "d", s3 = [{ path = "s3://b/" }] } }
    triggers = { a = { crawlers = ["a", "b", "c"] } }
  }

  expect_failures = [var.triggers]
}

run "trigger_event_off_fails" {
  command = plan

  variables {
    jobs      = { a = { script = "s3://b/a.py" } }
    workflows = { w = {} }
    triggers  = { a = { jobs = ["a"], workflow = "w", event = {}, enabled = false } }
  }

  expect_failures = [var.triggers]
}

run "trigger_after_fails" {
  command = plan

  variables {
    jobs     = { a = { script = "s3://b/a.py" } }
    triggers = { a = { jobs = ["a"], after = {} } }
  }

  expect_failures = [var.triggers]
}

run "trigger_schedule_fails" {
  command = plan

  variables {
    jobs     = { a = { script = "s3://b/a.py" } }
    triggers = { a = { jobs = ["a"], schedule = "x" } }
  }

  expect_failures = [var.triggers]
}

run "trigger_batch_fails" {
  command = plan

  variables {
    jobs      = { a = { script = "s3://b/a.py" } }
    workflows = { w = {} }
    triggers  = { a = { jobs = ["a"], workflow = "w", event = { batch_size = 0 } } }
  }

  expect_failures = [var.triggers]
}

run "schema_label_fails" {
  command = plan

  variables {
    schemas = { A = { definition = "{}" } }
  }

  expect_failures = [var.schemas]
}

run "schema_format_fails" {
  command = plan

  variables {
    schemas = { a = { definition = "{}", format = "XML" } }
  }

  expect_failures = [var.schemas]
}

run "log_days_fails" {
  command = plan

  variables {
    log_retention_in_days = 2
  }

  expect_failures = [var.log_retention_in_days]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    jobs   = { a = { script = "s3://b/a.py" } }
    alarms = { thresholds = { a_failed = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:a", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "clean_up_defaults" {
  command   = apply
  state_key = "clean"

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }] }, b = { database = "x", location = "s3://b/b/", columns = [{ name = "id", type = "long" }], optimize = { compaction = {} } } }
  }

  assert {
    condition     = length(one(aws_glue_catalog_table_optimizer.compaction["a"].configuration).compaction_configuration) == 0 && jsonencode(one(one(one(aws_glue_catalog_table_optimizer.compaction["b"].configuration).compaction_configuration).iceberg_configuration)) == jsonencode({ delete_file_threshold = 1, min_input_files = 100, strategy = "binpack" }) && one(one(one(aws_glue_catalog_table_optimizer.retention["a"].configuration).retention_configuration).iceberg_configuration).run_rate_in_hours == 24
    error_message = "Left out, AWS decides how to join files. Empty sends the defaults of AWS."
  }
}

run "table_every_hours_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], optimize = { every_hours = 2 } } }
  }

  expect_failures = [var.tables]
}

run "table_strategy_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], optimize = { compaction = { strategy = "x" } } } }
  }

  expect_failures = [var.tables]
}

run "table_min_files_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], optimize = { compaction = { min_files = 0 } } } }
  }

  expect_failures = [var.tables]
}

run "table_sort_column_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], sort_by = [{ column = "no" }] } }
  }

  expect_failures = [var.tables]
}

run "table_sort_direction_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], sort_by = [{ column = "id", direction = "up" }] } }
  }

  expect_failures = [var.tables]
}

run "table_sort_format_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], format = "json", sort_by = [{ column = "id" }] } }
  }

  expect_failures = [var.tables]
}

run "table_key_optional_fails" {
  command = plan

  variables {
    tables = { a = { database = "x", location = "s3://b/a/", columns = [{ name = "id", type = "long" }, { name = "key", type = "long", required = true }], key_columns = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "job_late_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", late_after_minutes = 0 } }
  }

  expect_failures = [var.jobs]
}

run "job_fixed_arguments_twice_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", arguments = { "--a" = "1" }, fixed_arguments = { "--a" = "2" } } }
  }

  expect_failures = [var.jobs]
}

run "job_fixed_arguments_reserved_fails" {
  command = plan

  variables {
    jobs = { a = { script = "s3://b/a.py", fixed_arguments = { "--conf" = "x" } } }
  }

  expect_failures = [var.jobs]
}

run "crawler_metadata_fails" {
  command = plan

  variables {
    connections = { db = { url = "jdbc:postgresql://db.example.com:5432/shop", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-abc" } } }
    crawlers    = { a = { database = "x", jdbc = [{ connection = "db", path = "a/%", metadata = ["X"] }] } }
  }

  expect_failures = [var.crawlers]
}

run "crawler_scan_rate_fails" {
  command = plan

  variables {
    crawlers = { a = { database = "x", dynamodb = [{ table = "t", scan_rate = 2 }] } }
  }

  expect_failures = [var.crawlers]
}

run "alert_late_without_job_fails" {
  command = plan

  variables {
    jobs   = { a = { script = "s3://b/a.py" } }
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:a", events = ["job_late"] } }
  }

  expect_failures = [var.alerts]
}

run "zero_etl_from_dynamodb" {
  command   = apply
  state_key = "zero-etl"

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { orders = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.zero_etl["lake/orders"].desired_state) == {
      IntegrationName = "shop-dev-lake-lake-orders"
      SourceArn       = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders"
      TargetArn       = "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/lake"
      Description     = "Copies lake/orders for shop-dev-lake"
      KmsKeyId        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      Tags            = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-lake-lake-orders" }]
    } && aws_cloudcontrolapi_resource.zero_etl["lake/orders"].type_name == "AWS::Glue::Integration"
    error_message = "The table must go into the catalog of the table bucket, with your key and the interval of AWS."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.zero_etl_target["lake"].desired_state).TargetProcessingProperties == { RoleArn = "arn:aws:iam::111122223333:role/mocked", KmsArn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } && jsondecode(aws_cloudcontrolapi_resource.zero_etl_target["lake"].desired_state).ResourceArn == "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/lake" && aws_cloudcontrolapi_resource.zero_etl_target["lake"].type_name == "AWS::Glue::IntegrationResourceProperty"
    error_message = "The target must know its role and key."
  }

  assert {
    condition     = jsonencode(local.zero_etl_statements["lake"].WriteTableBucket.resources) == jsonencode(["arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake/table/*"]) && contains(local.zero_etl_statements["lake"].WriteTableBucket.actions, "s3tables:PutTableData") && jsonencode(local.zero_etl_statements["lake"].WriteMetrics.conditions[0].values) == jsonencode(["AWS/Glue/ZeroETL"]) && jsonencode(local.zero_etl_statements["lake"].WriteLogs.resources) == jsonencode(["arn:aws:logs:eu-west-1:111122223333:log-group:/aws-glue/zeroETL-integrations/*"]) && jsonencode(local.zero_etl_statements["lake"].UseKeys.resources) == jsonencode(["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"]) && length(setintersection(keys(local.zero_etl_statements["lake"]), ["WriteFiles", "WriteTables", "ListBucket", "UseConnection"])) == 0
    error_message = "The role may write only to this table bucket."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.zero_etl_source) + length(module.zero_etl_source_role) + length(output.alarm_arns) == 0 && output.zero_etl_role_arns == tomap({ lake = "arn:aws:iam::111122223333:role/mocked" })
    error_message = "A table needs no role for the source."
  }
}

run "zero_etl_off_again" {
  command   = apply
  state_key = "zero-etl"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.zero_etl) + length(aws_cloudcontrolapi_resource.zero_etl_target) + length(module.zero_etl_roles) + length(output.zero_etl_role_arns) == 0
    error_message = "Everything of zero-ETL must go."
  }
}

run "zero_etl_from_connections" {
  command   = apply
  state_key = "zero-etl-connections"

  variables {
    databases = { sales = { location = "s3://shop-lake/sales/" } }

    connections = {
      crm = { type = "SALESFORCE", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:crm-a1b2c3" } }
      net = { type = "NETWORK", network = { subnet_id = "subnet-0123456789abcdef0", availability_zone = "eu-west-1a", security_group_ids = ["sg-0123456789abcdef0"] } }
    }

    zero_etl = {
      crm = {
        database                 = "sales"
        network_connection       = "net"
        kms_key_arns             = ["arn:aws:kms:eu-west-1:111122223333:key/bucket"]
        managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
        permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

        sources = {
          accounts = { connection = "crm", data_filter = "include: Account", every_minutes = 15, description = "Customers" }
          tickets  = { connection = "zendesk", once = true }
        }
      }
    }

    zero_etl_source_role = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/secret"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    alarms               = { create = true, disabled = ["crm_tickets_failed"], thresholds = { crm_accounts_failed = 3 } }
  }

  assert {
    condition     = jsonencode([for key in ["DataFilter", "Description", "IntegrationConfig", "TargetArn"] : jsondecode(aws_cloudcontrolapi_resource.zero_etl["crm/accounts"].desired_state)[key]]) == jsonencode(["include: Account", "Customers", { RefreshInterval = "15" }, "arn:aws:glue:eu-west-1:111122223333:database/shop_dev_lake_sales"])
    error_message = "Filter, text, interval and target must reach AWS."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudcontrolapi_resource.zero_etl["crm/tickets"].desired_state).IntegrationConfig) == jsonencode({ ContinuousSync = false }) && jsondecode(aws_cloudcontrolapi_resource.zero_etl["crm/tickets"].desired_state).SourceArn == "arn:aws:glue:eu-west-1:111122223333:connection/zendesk" && jsondecode(aws_cloudcontrolapi_resource.zero_etl["crm/accounts"].desired_state).SourceArn == aws_glue_connection.this["crm"].arn
    error_message = "once must copy a single time, and a connection of somebody else goes by its name."
  }

  assert {
    condition     = jsonencode(keys(aws_cloudcontrolapi_resource.zero_etl_source)) == jsonencode(["crm", "zendesk"]) && jsonencode(jsondecode(aws_cloudcontrolapi_resource.zero_etl_source["zendesk"].desired_state).SourceProcessingProperties) == jsonencode({ RoleArn = "arn:aws:iam::111122223333:role/mocked" }) && jsonencode(local.zero_etl_source_statements.ReadSecrets.resources) == jsonencode(["arn:aws:secretsmanager:eu-west-1:111122223333:secret:crm-a1b2c3"]) && jsonencode(local.zero_etl_source_statements.ReadSecrets.actions) == jsonencode(["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"])
    error_message = "Each connection must know the role that reads through it."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.zero_etl_target["crm"].desired_state).TargetProcessingProperties.ConnectionName == aws_glue_connection.this["net"].name && contains(keys(local.zero_etl_statements["crm"]), "MakeNetworkInterface") && contains(keys(local.zero_etl_statements["crm"]), "UseConnection")
    error_message = "The copy must run in the VPC, and may do so."
  }

  assert {
    condition     = jsonencode(local.zero_etl_statements["crm"].WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-lake/sales/*"]) && jsonencode(local.zero_etl_statements["crm"].ListBucket.resources) == jsonencode(["arn:aws:s3:::shop-lake"]) && jsonencode(local.zero_etl_statements["crm"].WriteTables.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/shop_dev_lake_sales", "arn:aws:glue:eu-west-1:111122223333:table/shop_dev_lake_sales/*"]) && jsonencode(local.zero_etl_statements["crm"].UseKeys.resources) == jsonencode(["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:eu-west-1:111122223333:key/bucket"]) && !contains(keys(local.zero_etl_statements["crm"]), "WriteTableBucket")
    error_message = "The role may write only to this database and its folder."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["crm_accounts_failed"]) && local.zero_etl_alarms["crm_accounts_failed"].threshold == 3 && strcontains(local.zero_etl_alarms["crm_accounts_failed"].metric_queries.failed.expression, "integrationArn = 'arn:aws:glue:eu-west-1:111122223333:integration:0a1b2c3d'")
    error_message = "The alarm must look only at this integration."
  }
}

run "zero_etl_own_roles_and_aws_key" {
  command   = apply
  state_key = "zero-etl-roles"

  variables {
    encryption           = "aws_key"
    kms_key_arn          = null
    databases            = { sales = { location = "s3://shop-lake/" } }
    zero_etl             = { crm = { database = "sales", role = { arn = "arn:aws:iam::111122223333:role/target" }, sources = { a = { connection = "crm" } } } }
    zero_etl_source_role = { role = { arn = "arn:aws:iam::111122223333:role/source" } }
  }

  assert {
    condition     = length(module.zero_etl_roles) + length(module.zero_etl_source_role) == 0 && jsonencode(jsondecode(aws_cloudcontrolapi_resource.zero_etl_target["crm"].desired_state).TargetProcessingProperties) == jsonencode({ RoleArn = "arn:aws:iam::111122223333:role/target" }) && jsondecode(aws_cloudcontrolapi_resource.zero_etl_source["crm"].desired_state).SourceProcessingProperties.RoleArn == "arn:aws:iam::111122223333:role/source" && !contains(keys(jsondecode(aws_cloudcontrolapi_resource.zero_etl["crm/a"].desired_state)), "KmsKeyId") && !contains(keys(jsondecode(aws_cloudcontrolapi_resource.zero_etl["crm/a"].desired_state)), "IntegrationConfig")
    error_message = "Your roles must be used, and no key and no empty settings sent."
  }
}

run "zero_etl_in_govcloud_fails" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-us-gov", dns_suffix = "amazonaws.com" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    zero_etl    = { lake = { table_bucket = { arn = "arn:aws-us-gov:s3tables:us-gov-west-1:111122223333:bucket/lake" }, sources = { orders = { dynamodb_table = { arn = "arn:aws-us-gov:dynamodb:us-gov-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.zero_etl_target]
}

run "zero_etl_label_fails" {
  command = plan

  variables {
    zero_etl = { Lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_source_label_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { A = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_without_sources_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = {} } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_without_target_fails" {
  command = plan

  variables {
    zero_etl = { lake = { sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_table_bucket_arn_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3:::lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_unknown_database_fails" {
  command = plan

  variables {
    zero_etl = { lake = { database = "nothing", sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_two_entries_for_a_bucket_fails" {
  command = plan

  variables {
    zero_etl = { a = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } }, b = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_source_missing_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { description = "x" } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_two_kinds_of_source_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_table_arn_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:s3:::orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_connection_name_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "a/b" } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_table_twice_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } }, b = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_too_often_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", every_minutes = 14 } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_too_seldom_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", every_minutes = 8641 } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_part_of_a_minute_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", every_minutes = 15.5 } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_filter_for_a_table_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" }, data_filter = "include: a" } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_once_for_a_table_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" }, once = true } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_once_with_interval_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", once = true, every_minutes = 60 } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_empty_filter_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", data_filter = "" } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_long_description_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, sources = { a = { connection = "crm", description = join("", [for index in range(1001) : "a"]) } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_unknown_network_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, network_connection = "nothing", sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_role_with_policies_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, role = { arn = "arn:aws:iam::111122223333:role/a" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/a"], sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_long_role_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, role = { arn = "arn:aws:iam::111122223333:role/${join("", [for index in range(100) : "a"])}" }, sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_boundary_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, permissions_boundary_arn = "boundary", sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_key_fails" {
  command = plan

  variables {
    zero_etl = { lake = { table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }, kms_key_arns = ["alias/a"], sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_database_without_location_fails" {
  command = plan

  variables {
    databases = { sales = {} }
    zero_etl  = { lake = { database = "sales", sources = { a = { dynamodb_table = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } } } } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_source_role_with_policies_fails" {
  command = plan

  variables {
    zero_etl_source_role = { role = { arn = "arn:aws:iam::111122223333:role/a" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/a"] }
  }

  expect_failures = [var.zero_etl_source_role]
}

run "zero_etl_source_role_boundary_fails" {
  command = plan

  variables {
    zero_etl_source_role = { permissions_boundary_arn = "boundary" }
  }

  expect_failures = [var.zero_etl_source_role]
}
