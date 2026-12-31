locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  table_name    = replace(lower(local.rendered_name), "-", "_")

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id
  s3_arn     = "arn:${local.partition}:s3:::"
  glue_arn   = "arn:${local.partition}:glue:${local.region}:${local.account_id}"
  ec2_arn    = "arn:${local.partition}:ec2:${local.region}:${local.account_id}"
  own_keys   = var.encryption == "customer_key" ? [var.kms_key_arn] : []
  has_runs   = length(var.jobs) + length(var.crawlers) > 0

  wanted_database_names = { for label, database in var.databases : label => coalesce(database.name, "${local.table_name}_${replace(label, "-", "_")}") }
  database_names        = { for label, database in merge(aws_glue_catalog_database.this, aws_glue_catalog_database.link) : label => database.name }

  linked_arns = {
    for label, link in var.linked_databases : label => [
      for resource in ["catalog", "database/${link.database}", "table/${link.database}/*"] : "arn:${local.partition}:glue:${coalesce(link.region, local.region)}:${link.account_id}:${resource}"
    ]
  }

  iceberg_tables = { for label, table in var.tables : label => table if table.format == "iceberg" }
  file_tables    = { for label, table in var.tables : label => table if table.format != "iceberg" }
  table_names    = { for label, table in var.tables : label => coalesce(table.name, replace(label, "-", "_")) }

  optimized_tables = { for label, table in local.iceberg_tables : label => table if table.optimize.enabled }

  iceberg_first = {
    for label, table in local.iceberg_tables : label => jsonencode(merge(
      { database = lookup(local.wanted_database_names, table.database, table.database), name = local.table_names[label], location = table.location, columns = table.columns, partition_by = table.partition_by },
      { for key, value in { sort_by = table.sort_by, key_columns = table.key_columns } : key => value if length(value) > 0 },
    ))
  }

  file_formats = {
    parquet = {
      input  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
      output = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"
      serde  = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }
    json = {
      input  = "org.apache.hadoop.mapred.TextInputFormat"
      output = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
      serde  = "org.openx.data.jsonserde.JsonSerDe"
    }
    csv = {
      input  = "org.apache.hadoop.mapred.TextInputFormat"
      output = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
      serde  = "org.apache.hadoop.hive.serde2.OpenCSVSerde"
    }
    orc = {
      input  = "org.apache.hadoop.hive.ql.io.orc.OrcInputFormat"
      output = "org.apache.hadoop.hive.ql.io.orc.OrcOutputFormat"
      serde  = "org.apache.hadoop.hive.ql.io.orc.OrcSerde"
    }
    avro = {
      input  = "org.apache.hadoop.hive.ql.io.avro.AvroContainerInputFormat"
      output = "org.apache.hadoop.hive.ql.io.avro.AvroContainerOutputFormat"
      serde  = "org.apache.hadoop.hive.serde2.avro.AvroSerDe"
    }
  }

  spark_types = ["AZURECOSMOS", "AZURESQL", "BIGQUERY", "OPENSEARCH", "SAPHANA", "SNOWFLAKE", "TERADATA", "VERTICA"]

  connection_properties = {
    for label, connection in var.connections : label => contains(local.spark_types, connection.type) ? {
      SparkProperties = jsonencode(merge(connection.properties, { for secret in connection.secret[*] : "secretId" => secret.arn }))
      } : merge(
      connection.type == "JDBC" ? { JDBC_CONNECTION_URL = connection.url, JDBC_ENFORCE_SSL = "true" } : {},
      connection.type == "MONGODB" ? { CONNECTION_URL = connection.url } : {},
      connection.type == "KAFKA" ? { KAFKA_BOOTSTRAP_SERVERS = connection.url, KAFKA_SSL_ENABLED = "true" } : {},
      { for secret in connection.secret[*] : "KAFKA_SASL_MECHANISM" => "SCRAM-SHA-512" if connection.type == "KAFKA" },
      { for secret in connection.secret[*] : (connection.type == "KAFKA" ? "KAFKA_SASL_SCRAM_SECRETS_ARN" : "SECRET_ID") => secret.arn if connection.oauth2 == null },
      connection.properties,
    )
  }

  reserved_arguments = [
    "--class", "--conf", "--custom-logGroup-prefix", "--datalake-formats", "--enable-auto-scaling", "--enable-metrics", "--enable-observability-metrics", "--enable-spark-ui",
    "--extra-jars", "--extra-py-files", "--job-bookmark-option", "--job-language", "--scaling-profile", "--spark-event-logs-path", "--TempDir", "--additional-python-modules",
  ]

  log_prefixes = { for label, job in var.jobs : label => "/aws/glue/${local.rendered_name}/${label}" }
  log_groups   = merge([for label, prefix in local.log_prefixes : { for kind in ["error", "output"] : "${label}/${kind}" => "${prefix}/${kind}" }]...)

  spark_conf = {
    for label, job in var.jobs : label => merge(
      job.table_format == "iceberg" ? { "spark.sql.extensions" = "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions" } : {},
      job.table_format == "iceberg" ? {
        "spark.sql.catalog.glue_catalog"              = "org.apache.iceberg.spark.SparkCatalog"
        "spark.sql.catalog.glue_catalog.catalog-impl" = "org.apache.iceberg.aws.glue.GlueCatalog"
        "spark.sql.catalog.glue_catalog.io-impl"      = "org.apache.iceberg.aws.s3.S3FileIO"
      } : {},
      merge([for name, bucket in job.access.table_buckets : {
        "spark.sql.catalog.${name}"              = "org.apache.iceberg.spark.SparkCatalog"
        "spark.sql.catalog.${name}.catalog-impl" = "org.apache.iceberg.aws.glue.GlueCatalog"
        "spark.sql.catalog.${name}.glue.id"      = "${split(":", bucket.arn)[4]}:s3tablescatalog/${split("/", bucket.arn)[1]}"
        "spark.sql.catalog.${name}.warehouse"    = "s3://${split("/", bucket.arn)[1]}/warehouse/"
      }]...),
      job.access.lake_formation && job.table_format == "iceberg" ? { for name in concat(["glue_catalog"], keys(job.access.table_buckets)) : "spark.sql.catalog.${name}.glue.lakeformation-enabled" => "true" } : {},
      job.spark_conf,
    )
  }

  job_arguments = {
    for label, job in var.jobs : label => merge(
      { "--job-language" = job.scala_class == null ? "python" : "scala", "--custom-logGroup-prefix" = local.log_prefixes[label] },
      job.type == "etl" && job.glue_version != "5.1" ? { "--scaling-profile" = job.auto_scaling ? "balanced" : "disabled" } : { "--enable-auto-scaling" = tostring(job.auto_scaling) },
      job.scala_class == null ? {} : { "--class" = job.scala_class },
      job.table_format == "none" ? {} : { "--datalake-formats" = job.table_format },
      length(local.spark_conf[label]) == 0 ? {} : { "--conf" = join(" --conf ", [for key, value in local.spark_conf[label] : "${key}=${value}"]) },
      job.type == "streaming" ? {} : { "--job-bookmark-option" = job.bookmarks ? "job-bookmark-enable" : "job-bookmark-disable" },
      length(job.python_modules) == 0 ? {} : { "--additional-python-modules" = join(",", job.python_modules) },
      length(job.python_files) == 0 ? {} : { "--extra-py-files" = join(",", job.python_files) },
      length(job.jars) == 0 ? {} : { "--extra-jars" = join(",", job.jars) },
      job.temp_folder == null ? {} : { "--TempDir" = job.temp_folder },
      job.spark_ui_folder == null ? {} : { "--enable-spark-ui" = "true", "--spark-event-logs-path" = job.spark_ui_folder },
      var.alarms.create ? { "--enable-observability-metrics" = "true" } : {},
      var.alarms.create && job.type == "streaming" ? { "--enable-metrics" = "true" } : {},
      job.arguments,
    )
  }

  worker_types = {
    for label, job in var.jobs : label => job.worker_type != null ? job.worker_type : job.type == "streaming" ? "G.025X" : job.glue_version != "5.1" && !job.flex ? null : "G.1X"
  }

  trigger_types = { for label, trigger in var.triggers : label => trigger.schedule != null ? "SCHEDULED" : trigger.event != null ? "EVENT" : trigger.after != null ? "CONDITIONAL" : "ON_DEMAND" }
}
