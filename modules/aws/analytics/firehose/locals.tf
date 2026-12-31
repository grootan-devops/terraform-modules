locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  stream_name   = coalesce(var.stream_name, local.rendered_name)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  partition  = data.aws_partition.current.partition
  dns_suffix = data.aws_partition.current.dns_suffix
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id
  glue_arn   = "arn:${local.partition}:glue:${local.region}:${local.account_id}"
  stream_arn = "arn:${local.partition}:firehose:${local.region}:${local.account_id}:deliverystream/${local.stream_name}"

  kind       = one(concat([for kind, config in var.destination : kind if config != null], length([for config in values(var.destination) : true if config != null]) == 1 ? [] : ["s3"]))
  direct_put = var.stream_source.kinesis == null && var.stream_source.msk == null

  s3 = {
    path                    = try(var.destination.s3.path, "")
    time_zone               = try(var.destination.s3.time_zone, "UTC")
    compression             = local.converts ? "UNCOMPRESSED" : try(var.destination.s3.compression, "GZIP")
    file_extension          = try(var.destination.s3.file_extension, null)
    partition_by            = try(var.destination.s3.partition_by, {})
    partition_retry_seconds = try(var.destination.s3.partition_retry_seconds, 300)
  }

  converts   = try(var.destination.s3.format, null) != null
  partitions = length(try(var.destination.s3.partition_by, {})) > 0 || try(var.destination.s3.lambda_partitions, false)

  buffer_limits = lookup({ splunk = { seconds = 60, megabytes = 5 }, https = { seconds = 900, megabytes = 64 }, opensearch = { seconds = 900, megabytes = 100 }, opensearch_serverless = { seconds = 900, megabytes = 100 } }, local.kind, { seconds = 900, megabytes = 128 })

  buffer_defaults = contains(["s3", "iceberg", "redshift"], local.kind) ? { seconds = 300, megabytes = 64 } : { seconds = 60, megabytes = 5 }

  buffer = {
    seconds   = coalesce(var.buffer.seconds, local.buffer_defaults.seconds)
    megabytes = coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes)
  }

  retry_seconds = var.retry_seconds == null ? (local.kind == "redshift" ? 3600 : 300) : var.retry_seconds

  module_key     = var.encryption == "customer_key" ? var.kms_key_arn : null
  bucket_key     = var.bucket.kms_key_arn == null ? local.module_key : var.bucket.kms_key_arn
  bucket_has_key = var.encryption == "customer_key" || var.bucket.kms_key_arn != null

  original_bucket = {
    arn         = try(var.keep_original.another_bucket, null) == null ? var.bucket.arn : var.keep_original.another_bucket.arn
    kms_key_arn = try(var.keep_original.another_bucket, null) == null ? local.bucket_key : (var.keep_original.another_bucket.kms_key_arn == null ? local.module_key : var.keep_original.another_bucket.kms_key_arn)
    has_key     = try(var.keep_original.another_bucket, null) == null ? local.bucket_has_key : (var.encryption == "customer_key" || var.keep_original.another_bucket.kms_key_arn != null)
  }

  log_group_name = "/aws/kinesisfirehose/${local.stream_name}"
  log_streams    = { delivery = "DestinationDelivery", backup = "BackupDelivery" }
  logging        = var.error_logs.create ? { delivery = { group = local.log_group_name, stream = local.log_streams.delivery } } : {}
  backup_logging = var.error_logs.create ? { backup = { group = local.log_group_name, stream = local.log_streams.backup } } : {}

  delivery_role_arn = var.delivery_role.role == null ? one(module.delivery_role[*].arn) : var.delivery_role.role.arn

  table_bucket_name = try(split("/", var.destination.iceberg.table_bucket_arn)[1], null)
  iceberg_catalog   = local.table_bucket_name == null ? "${local.glue_arn}:catalog" : "${local.glue_arn}:catalog/s3tablescatalog/${local.table_bucket_name}"

  partition_query = "{${join(",", [for key, query in local.s3.partition_by : "${key}:${query}"])}}"
  route_query     = try("{destinationDatabaseName:${var.destination.iceberg.route.database},destinationTableName:${var.destination.iceberg.route.table},operation:${var.destination.iceberg.route.operation}}", "")

  jq_queries = concat(
    length(local.s3.partition_by) > 0 ? [local.partition_query] : [],
    try(var.destination.iceberg.route, null) == null ? [] : [local.route_query],
  )

  lambda_default_megabytes = local.kind == "splunk" ? 0.25 : 1
  lambda_parameters = var.processing.lambda == null ? {} : { for name, value in {
    LambdaArn               = var.processing.lambda.arn
    NumberOfRetries         = var.processing.lambda.retries == 3 ? null : tostring(var.processing.lambda.retries)
    BufferIntervalInSeconds = var.processing.lambda.seconds == 60 ? null : tostring(var.processing.lambda.seconds)
    BufferSizeInMBs         = var.processing.lambda.megabytes == null || var.processing.lambda.megabytes == local.lambda_default_megabytes ? null : tostring(var.processing.lambda.megabytes)
  } : name => value if value != null }

  processors = concat(
    [for on in [var.processing.unzip_logs] : { type = "Decompression", parameters = { CompressionFormat = "GZIP" } } if on],
    [for on in [var.processing.unzip_logs] : { type = "CloudWatchLogProcessing", parameters = { DataMessageExtraction = tostring(var.processing.only_message) } } if on],
    [for on in [var.processing.split_json] : { type = "RecordDeAggregation", parameters = { SubRecordType = "JSON" } } if on],
    [for on in [var.processing.lambda != null] : { type = "Lambda", parameters = local.lambda_parameters } if on],
    [for query in local.jq_queries : { type = "MetadataExtraction", parameters = { JsonParsingEngine = "JQ-1.6", MetadataExtractionQuery = query } }],
    [for on in [var.processing.add_newline] : { type = "AppendDelimiterToRecord", parameters = {} } if on],
  )

  processing = length(local.processors) > 0 ? { on = local.processors } : {}

  producer_statements = concat(
    [{ Sid = "SendRecords", Effect = "Allow", Action = ["firehose:PutRecord", "firehose:PutRecordBatch"], Resource = [local.stream_arn] }],
    [for used in [var.encryption == "customer_key"] : {
      Sid       = "UseKey"
      Effect    = "Allow"
      Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
      Resource  = [var.kms_key_arn]
      Condition = { StringEquals = { "kms:ViaService" = "firehose.${local.region}.${local.dns_suffix}" } }
    } if used],
  )
}
