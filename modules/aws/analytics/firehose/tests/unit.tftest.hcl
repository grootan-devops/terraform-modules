variables {
  application = "shop"
  environment = "dev"
  name        = "events"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  bucket      = { arn = "arn:aws:s3:::shop-events" }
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

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/deliver" }
  }

  mock_resource "aws_kinesis_firehose_delivery_stream" {
    defaults = { arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.name == "shop-dev-events" && aws_kinesis_firehose_delivery_stream.this.destination == "extended_s3" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].enabled && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_type == "CUSTOMER_MANAGED_CMK" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_arn == var.kms_key_arn && length(aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration) + length(aws_kinesis_firehose_delivery_stream.this.msk_source_configuration) == 0
    error_message = "Apps send to an encrypted stream."
  }

  assert {
    condition     = jsonencode(aws_kinesis_firehose_delivery_stream.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-events" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].bucket_arn == "arn:aws:s3:::shop-events" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].kms_key_arn == var.kms_key_arn && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].compression_format == "GZIP" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].custom_time_zone == "UTC" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 300 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 64 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].prefix == null && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].error_output_prefix == "errors/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_mode == "Disabled" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].role_arn == "arn:aws:iam::111122223333:role/deliver"
    error_message = "Compressed and encrypted files in the bucket."
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options) + length(module.error_logs) + length(output.alarm_arns) == 0 && output.log_group_name == null
    error_message = "Everything else is off."
  }

  assert {
    condition     = jsonencode(keys(local.delivery_statements)) == jsonencode(["LookAtBuckets", "UseKeyOfBucket", "WriteFiles"]) && jsonencode(local.delivery_statements.WriteFiles) == jsonencode({ actions = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject"], conditions = [], resources = ["arn:aws:s3:::shop-events/*"] }) && jsonencode(local.delivery_statements.UseKeyOfBucket.conditions) == jsonencode([{ test = "StringEquals", values = ["s3.eu-west-1.amazonaws.com"], variable = "kms:ViaService" }, { test = "StringLike", values = ["arn:aws:s3:::shop-events", "arn:aws:s3:::shop-events/*"], variable = "kms:EncryptionContext:aws:s3:arn" }])
    error_message = "The role may only write to the bucket."
  }

  assert {
    condition     = output.arn == "arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events" && output.id == output.arn && output.name == "shop-dev-events" && output.role_arn == "arn:aws:iam::111122223333:role/deliver"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.producer_policy_json).Statement) == jsonencode([{ Action = ["firehose:PutRecord", "firehose:PutRecordBatch"], Effect = "Allow", Resource = ["arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events"], Sid = "SendRecords" }, { Action = ["kms:Decrypt", "kms:GenerateDataKey"], Condition = { StringEquals = { "kms:ViaService" = "firehose.eu-west-1.amazonaws.com" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseKey" }])
    error_message = "Senders may only send."
  }
}

run "every_feature_of_s3" {
  command   = apply
  state_key = "all"

  variables {
    tags        = { Team = "data", Name = "x" }
    stream_name = "aws-waf-logs-shop"
    bucket      = { arn = "arn:aws:s3:::shop-events", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f", error_path = "bad/!{firehose:error-output-type}/", other_account = true }
    destination = {
      s3 = {
        path                    = "kind=!{partitionKeyFromQuery:kind}/shop=!{partitionKeyFromQuery:shop}/tier=!{partitionKeyFromLambda:tier}/"
        time_zone               = "Asia/Kolkata"
        file_extension          = ".parquet"
        partition_by            = { kind = ".type.kind", shop = ".shop" }
        partition_retry_seconds = 60
        lambda_partitions       = true
        format                  = { database = "shop", table = "events", key_mappings = { ts = "timestamp" } }
      }
    }
    buffer = { seconds = 900, megabytes = 128 }
    processing = {
      unzip_logs   = true
      only_message = true
      split_json   = true
      lambda       = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:clean:live", megabytes = 0.2, seconds = 0, retries = 0 }
    }
    keep_original = { path = "raw/", another_bucket = { arn = "arn:aws:s3:::shop-raw" } }
    error_logs    = { create = true, retention_in_days = 7 }
    delivery_role = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    alarms        = { create = true, disabled = ["throttled"], thresholds = { delivery_late = 2000 } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.name == "aws-waf-logs-shop" && aws_kinesis_firehose_delivery_stream.this.tags["Name"] == "shop-dev-events" && aws_kinesis_firehose_delivery_stream.this.tags["Team"] == "data" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].error_output_prefix == "bad/!{firehose:error-output-type}/" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].custom_time_zone == "Asia/Kolkata" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].file_extension == ".parquet" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 900 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 128
    error_message = "The settings must reach AWS."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration[0].enabled && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration[0].retry_duration == 60 && startswith(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].prefix, "kind=!{partitionKeyFromQuery:kind}")
    error_message = "Folders by a field must be on."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].compression_format == "UNCOMPRESSED" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].output_format_configuration[0].serializer[0].parquet_ser_de[0].compression == "SNAPPY" && length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].output_format_configuration[0].serializer[0].orc_ser_de) == 0 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].column_to_json_key_mappings["ts"] == "timestamp" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].database_name == "shop" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].table_name == "events"
    error_message = "Parquet compresses by itself."
  }

  assert {
    condition     = jsonencode([for processor in aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration[0].processors : [processor.type, { for parameter in processor.parameters : parameter.parameter_name => parameter.parameter_value }]]) == jsonencode([["Decompression", { CompressionFormat = "GZIP" }], ["CloudWatchLogProcessing", { DataMessageExtraction = "true" }], ["RecordDeAggregation", { SubRecordType = "JSON" }], ["Lambda", { BufferIntervalInSeconds = "0", BufferSizeInMBs = "0.2", LambdaArn = "arn:aws:lambda:eu-west-1:111122223333:function:clean:live", NumberOfRetries = "0" }], ["MetadataExtraction", { JsonParsingEngine = "JQ-1.6", MetadataExtractionQuery = "{kind:.type.kind,shop:.shop}" }]])
    error_message = "The steps must be in the order of AWS."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_mode == "Enabled" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration[0].bucket_arn == "arn:aws:s3:::shop-raw" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration[0].prefix == "raw/" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration[0].kms_key_arn == var.kms_key_arn && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration[0].cloudwatch_logging_options[0].log_stream_name == "BackupDelivery"
    error_message = "The original must be kept in the other bucket."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options[0].enabled && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options[0].log_group_name == "/aws/kinesisfirehose/aws-waf-logs-shop" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options[0].log_stream_name == "DestinationDelivery" && output.log_group_name == "/aws/kinesisfirehose/aws-waf-logs-shop" && length(module.error_logs) == 1
    error_message = "Failures must be in the log."
  }

  assert {
    condition     = jsonencode(keys(local.delivery_statements)) == jsonencode(["LookAtBuckets", "ReadSchema", "RunFunction", "UseKeyOfBucket", "UseKeyOfOriginal", "WriteFiles", "WriteLogs"]) && contains(local.delivery_statements.WriteFiles.actions, "s3:PutObjectAcl") && jsonencode(local.delivery_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-events/*", "arn:aws:s3:::shop-raw/*"]) && jsonencode(local.delivery_statements.UseKeyOfBucket.resources) == jsonencode(["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]) && jsonencode(local.delivery_statements.ReadSchema.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/shop", "arn:aws:glue:eu-west-1:111122223333:table/shop/events"]) && jsonencode(local.delivery_statements.WriteLogs.resources) == jsonencode(["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/aws-waf-logs-shop:log-stream:BackupDelivery", "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/aws-waf-logs-shop:log-stream:DestinationDelivery"])
    error_message = "One right for each input."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["conversion_failed", "delivery_failed", "delivery_late", "key_problem", "lambda_failed", "too_many_partitions"]) && local.alarms["delivery_late"].threshold == 2000 && local.alarms["delivery_late"].metric_name == "DeliveryToS3.DataFreshness" && local.alarms["delivery_failed"].comparison_operator == "LessThanThreshold" && length(local.alarms["key_problem"].metric_queries) == 5 && local.alarms["lambda_failed"].dimensions["DeliveryStreamName"] == "aws-waf-logs-shop"
    error_message = "Only alarms that fit."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.name == "shop-dev-events" && aws_kinesis_firehose_delivery_stream.this.destination == "extended_s3" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].enabled && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_type == "CUSTOMER_MANAGED_CMK" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_arn == var.kms_key_arn && length(aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration) + length(aws_kinesis_firehose_delivery_stream.this.msk_source_configuration) == 0
    error_message = "Apps send to an encrypted stream."
  }

  assert {
    condition     = jsonencode(aws_kinesis_firehose_delivery_stream.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-events" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].bucket_arn == "arn:aws:s3:::shop-events" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].kms_key_arn == var.kms_key_arn && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].compression_format == "GZIP" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].custom_time_zone == "UTC" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 300 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 64 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].prefix == null && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].error_output_prefix == "errors/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_mode == "Disabled" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].role_arn == "arn:aws:iam::111122223333:role/deliver"
    error_message = "Compressed and encrypted files in the bucket."
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options) + length(module.error_logs) + length(output.alarm_arns) == 0 && output.log_group_name == null
    error_message = "Everything else is off."
  }

  assert {
    condition     = jsonencode(keys(local.delivery_statements)) == jsonencode(["LookAtBuckets", "UseKeyOfBucket", "WriteFiles"]) && jsonencode(local.delivery_statements.WriteFiles) == jsonencode({ actions = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject"], conditions = [], resources = ["arn:aws:s3:::shop-events/*"] }) && jsonencode(local.delivery_statements.UseKeyOfBucket.conditions) == jsonencode([{ test = "StringEquals", values = ["s3.eu-west-1.amazonaws.com"], variable = "kms:ViaService" }, { test = "StringLike", values = ["arn:aws:s3:::shop-events", "arn:aws:s3:::shop-events/*"], variable = "kms:EncryptionContext:aws:s3:arn" }])
    error_message = "The role may only write to the bucket."
  }

  assert {
    condition     = output.arn == "arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events" && output.id == output.arn && output.name == "shop-dev-events" && output.role_arn == "arn:aws:iam::111122223333:role/deliver"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.producer_policy_json).Statement) == jsonencode([{ Action = ["firehose:PutRecord", "firehose:PutRecordBatch"], Effect = "Allow", Resource = ["arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events"], Sid = "SendRecords" }, { Action = ["kms:Decrypt", "kms:GenerateDataKey"], Condition = { StringEquals = { "kms:ViaService" = "firehose.eu-west-1.amazonaws.com" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseKey" }])
    error_message = "Senders may only send."
  }
}

run "files_as_they_are" {
  command   = apply
  state_key = "plain"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    destination = { s3 = { path = "app/", compression = "UNCOMPRESSED" } }
    buffer      = { seconds = 0, megabytes = 1 }
    processing  = { add_newline = true, lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:clean:1" } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_type == "AWS_OWNED_CMK" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_arn == null && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].kms_key_arn == null && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].compression_format == "UNCOMPRESSED" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].prefix == "app/" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 0 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 1 && length(data.aws_kms_key.this) == 0
    error_message = "The key of AWS and no change of the files."
  }

  assert {
    condition     = jsonencode([for processor in aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration[0].processors : [processor.type, { for parameter in processor.parameters : parameter.parameter_name => parameter.parameter_value }]]) == jsonencode([["Lambda", { LambdaArn = "arn:aws:lambda:eu-west-1:111122223333:function:clean:1" }], ["AppendDelimiterToRecord", {}]])
    error_message = "Defaults of the function are not sent, or every plan shows a change."
  }

  assert {
    condition     = jsonencode(keys(local.delivery_statements)) == jsonencode(["LookAtBuckets", "RunFunction", "WriteFiles"]) && length(jsondecode(output.producer_policy_json).Statement) == 1
    error_message = "No key, no rights for keys."
  }
}

run "orc_with_own_times" {
  command   = apply
  state_key = "orc"

  variables {
    destination = { s3 = { format = { type = "orc", database = "a", table = "b", catalog_id = "444455556666", timestamp_formats = ["millis"] } } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].output_format_configuration[0].serializer[0].orc_ser_de[0].compression == "SNAPPY" && jsonencode(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].hive_json_ser_de[0].timestamp_formats) == jsonencode(["millis"]) && local.delivery_statements.ReadSchema.resources[1] == "arn:aws:glue:eu-west-1:444455556666:database/a"
    error_message = "Own time formats need the Hive reader."
  }
}

run "from_kinesis" {
  command   = apply
  state_key = "kinesis"

  variables {
    stream_source = { kinesis = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
    alarms        = { create = true }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration[0].kinesis_stream_arn == "arn:aws:kinesis:eu-west-1:111122223333:stream/orders" && aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration[0].role_arn == output.role_arn && length(aws_kinesis_firehose_delivery_stream.this.server_side_encryption) == 0 && output.producer_policy_json == null
    error_message = "Kinesis encrypts, and nobody sends directly."
  }

  assert {
    condition     = jsonencode(local.delivery_statements.ReadKinesis) == jsonencode({ actions = ["kinesis:DescribeStream", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"], conditions = [], resources = ["arn:aws:kinesis:eu-west-1:111122223333:stream/orders"] }) && local.delivery_statements.UseKinesisKey.conditions[0].values[0] == "kinesis.eu-west-1.amazonaws.com" && jsonencode(local.delivery_statements.UseKinesisKey.resources) == jsonencode(["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"])
    error_message = "The role may only read this stream."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["delivery_failed", "delivery_late", "source_late"])
    error_message = "Alarms for the source."
  }
}

run "from_kafka" {
  command   = apply
  state_key = "kafka"

  variables {
    stream_source = { msk = { cluster_arn = "arn:aws:kafka:eu-west-1:111122223333:cluster/shop/0a1b-2", topic = "orders", public = true, start_at = "1970-01-01T00:00:00Z" } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.msk_source_configuration[0].topic_name == "orders" && aws_kinesis_firehose_delivery_stream.this.msk_source_configuration[0].read_from_timestamp == "1970-01-01T00:00:00Z" && aws_kinesis_firehose_delivery_stream.this.msk_source_configuration[0].authentication_configuration[0].connectivity == "PUBLIC" && length(aws_kinesis_firehose_delivery_stream.this.server_side_encryption) == 0
    error_message = "The topic must reach AWS."
  }

  assert {
    condition     = jsonencode(local.delivery_statements.ConnectToKafka.resources) == jsonencode(["arn:aws:kafka:eu-west-1:111122223333:cluster/shop/0a1b-2"]) && jsonencode(local.delivery_statements.ReadKafkaTopic.resources) == jsonencode(["arn:aws:kafka:eu-west-1:111122223333:topic/shop/0a1b-2/orders"]) && jsonencode(local.delivery_statements.LookAtKafkaGroups.resources) == jsonencode(["arn:aws:kafka:eu-west-1:111122223333:group/shop/0a1b-2/*"])
    error_message = "Only one topic of the cluster."
  }
}

run "s3_tables" {
  command   = apply
  state_key = "s3tables"

  variables {
    destination = {
      iceberg = {
        table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake"
        kms_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        append_only      = false
        tables = {
          events = { database = "bronze", table = "events", unique_keys = ["id"] }
          clicks = { database = "bronze", table = "clicks" }
        }
        route = { database = "\"bronze\"", table = ".kind", operation = ".op" }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.destination == "iceberg" && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].catalog_arn == "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/lake" && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].append_only == false && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].buffering_interval == 300 && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].buffering_size == 64 && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].retry_duration == 300 && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].s3_backup_mode == "FailedDataOnly" && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].s3_configuration[0].bucket_arn == "arn:aws:s3:::shop-events" && startswith(aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].s3_configuration[0].error_output_prefix, "errors/")
    error_message = "Tables in S3 Tables, failed records in the bucket."
  }

  assert {
    condition     = jsonencode([for table in aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].destination_table_configuration : [table.database_name, table.table_name, table.unique_keys]]) == jsonencode([["bronze", "clicks", null], ["bronze", "events", ["id"]]]) && jsonencode([for processor in aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].processing_configuration[0].processors : [processor.type, { for parameter in processor.parameters : parameter.parameter_name => parameter.parameter_value }]]) == jsonencode([["MetadataExtraction", { JsonParsingEngine = "JQ-1.6", MetadataExtractionQuery = "{destinationDatabaseName:\"bronze\",destinationTableName:.kind,operation:.op}" }]])
    error_message = "Each record finds its table."
  }

  assert {
    condition     = jsonencode(local.delivery_statements.CommitTables.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog", "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/lake", "arn:aws:glue:eu-west-1:111122223333:database/s3tablescatalog/lake/bronze", "arn:aws:glue:eu-west-1:111122223333:table/s3tablescatalog/lake/bronze/clicks", "arn:aws:glue:eu-west-1:111122223333:table/s3tablescatalog/lake/bronze/events"]) && jsonencode(local.delivery_statements.WriteTables.conditions) == jsonencode([{ test = "StringEquals", values = ["bronze"], variable = "s3tables:namespace" }]) && jsonencode(local.delivery_statements.UseTableKey.conditions[1].values) == jsonencode(["arn:aws:s3tables:eu-west-1:111122223333:bucket/lake/table/*"]) && !contains(keys(local.delivery_statements), "WriteTableFiles") && !contains(keys(local.delivery_statements), "UseLakeFormation")
    error_message = "Only this namespace."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["delivery_late", "key_problem", "throttled"]) && local.alarms["delivery_late"].metric_name == "DeliveryToIceberg.DataFreshness"
    error_message = "AWS documents no success metric for tables."
  }
}

run "s3_tables_with_lake_formation" {
  command   = apply
  state_key = "lake"

  variables {
    destination = { iceberg = { table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", lake_formation = true, tables = { events = { database = "bronze", table = "events" } } } }
  }

  assert {
    condition     = jsonencode(local.delivery_statements.UseLakeFormation) == jsonencode({ actions = ["lakeformation:GetDataAccess"], conditions = [], resources = ["*"] }) && !contains(keys(local.delivery_statements), "WriteTables") && contains(keys(local.delivery_statements), "CommitTables") && aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].append_only
    error_message = "Lake Formation gives the access to the files."
  }
}

run "glue_tables" {
  command   = apply
  state_key = "glue"

  variables {
    destination = { iceberg = { data_bucket = { arn = "arn:aws:s3:::shop-lake", prefix = "bronze/" }, kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f", tables = { events = { database = "bronze", table = "events" } } } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].catalog_arn == "arn:aws:glue:eu-west-1:111122223333:catalog" && jsonencode(local.delivery_statements.WriteTableFiles) == jsonencode({ actions = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"], conditions = [], resources = ["arn:aws:s3:::shop-lake/bronze/*"] }) && jsonencode(local.delivery_statements.CommitTables.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/bronze", "arn:aws:glue:eu-west-1:111122223333:table/bronze/events"]) && jsonencode(local.delivery_statements.UseTableKey.conditions[1].values) == jsonencode(["arn:aws:s3:::shop-lake", "arn:aws:s3:::shop-lake/*"])
    error_message = "Tables in a normal bucket need rights on their files."
  }
}

run "redshift" {
  command   = apply
  state_key = "redshift"

  variables {
    destination   = { redshift = { jdbc_url = "jdbc:redshift://shop.111122223333.eu-west-1.redshift-serverless.amazonaws.com:5439/dw", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }, table = "events", columns = ["id", "kind"] } }
    keep_original = {}
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].data_table_columns == "id,kind" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].copy_options == "JSON 'auto' GZIP" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].retry_duration == 3600 && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].secrets_manager_configuration[0].enabled && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].secrets_manager_configuration[0].secret_arn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].username == null && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_configuration[0].compression_format == "GZIP" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_configuration[0].prefix == "staging/" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_configuration[0].error_output_prefix == null && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_configuration[0].buffering_interval == 300
    error_message = "The login comes only from the secret."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_backup_mode == "Enabled" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_backup_configuration[0].bucket_arn == "arn:aws:s3:::shop-events" && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_backup_configuration[0].prefix == "original/" && jsonencode(local.delivery_statements.ReadSecret.resources) == jsonencode(["arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf"]) && local.delivery_statements.UseSecretKey.conditions[0].values[0] == "secretsmanager.eu-west-1.amazonaws.com"
    error_message = "The original is kept, and only one secret is open."
  }
}

run "opensearch" {
  command   = apply
  state_key = "opensearch"

  variables {
    destination   = { opensearch = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/search", index = "events", rotate_index = "month", document_ids = "opensearch", vpc = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] } } }
    keep_original = {}
    retry_seconds = 0
    alarms        = { create = true }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].domain_arn == "arn:aws:es:eu-west-1:111122223333:domain/search" && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].index_name == "events" && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].index_rotation_period == "OneMonth" && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].document_id_options[0].default_document_id_format == "NO_DOCUMENT_ID" && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].retry_duration == 0 && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].buffering_interval == 60 && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].buffering_size == 5 && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].s3_backup_mode == "AllDocuments" && aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].s3_configuration[0].prefix == "original/" && jsonencode(aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].vpc_config[0].security_group_ids) == jsonencode(["sg-0123456789abcdef0"]) && jsonencode(aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].vpc_config[0].subnet_ids) == jsonencode(["subnet-0123456789abcdef0"])
    error_message = "The settings of the index must reach AWS."
  }

  assert {
    condition     = jsonencode(local.delivery_statements.WriteDocuments) == jsonencode({ actions = ["es:ESHttpGet", "es:ESHttpPost", "es:ESHttpPut"], conditions = [], resources = ["arn:aws:es:eu-west-1:111122223333:domain/search", "arn:aws:es:eu-west-1:111122223333:domain/search/*"] }) && jsonencode(local.delivery_statements.UseNetwork.resources) == jsonencode(["arn:aws:ec2:eu-west-1:111122223333:network-interface/*", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0123456789abcdef0", "arn:aws:ec2:eu-west-1:111122223333:security-group/sg-0123456789abcdef0"]) && jsonencode(local.delivery_statements.LookAtNetwork.resources) == jsonencode(["*"]) && jsonencode(local.delivery_statements.LookAtDomain.resources) == jsonencode(["arn:aws:es:eu-west-1:111122223333:domain/search"])
    error_message = "Only this domain and network."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "opensearch_refused") && local.alarms["opensearch_refused"].metric_name == "DeliveryToAmazonOpenSearchService.AuthFailure"
    error_message = "A refused role must be seen."
  }
}

run "opensearch_serverless" {
  command   = apply
  state_key = "aoss"

  variables {
    destination = { opensearch_serverless = { endpoint = "https://abc123.eu-west-1.aoss.amazonaws.com", collection_arn = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123", index = "events", vpc = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] } } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.destination == "opensearchserverless" && aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].collection_endpoint == "https://abc123.eu-west-1.aoss.amazonaws.com" && aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].index_name == "events" && aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].s3_backup_mode == "FailedDocumentsOnly" && aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].s3_configuration[0].prefix == null && aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].retry_duration == 300 && length(aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].vpc_config) == 1 && jsonencode(local.delivery_statements.WriteCollection) == jsonencode({ actions = ["aoss:APIAccessAll"], conditions = [], resources = ["arn:aws:aoss:eu-west-1:111122223333:collection/abc123"] })
    error_message = "Only this collection."
  }
}

run "splunk" {
  command   = apply
  state_key = "splunk"

  variables {
    destination   = { splunk = { url = "https://http-inputs-firehose-shop.splunkcloud.com:443", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" }, type = "event", wait_seconds = 300 } }
    processing    = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:clean:live", megabytes = 0.25 } }
    keep_original = {}
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].hec_endpoint_type == "Event" && aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].hec_acknowledgment_timeout == 300 && aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].hec_token == null && aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].secrets_manager_configuration[0].secret_arn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" && aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].buffering_interval == 60 && aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].buffering_size == 5 && aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].s3_backup_mode == "AllEvents" && jsonencode([for processor in aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].processing_configuration[0].processors : [processor.type, { for parameter in processor.parameters : parameter.parameter_name => parameter.parameter_value }]]) == jsonencode([["Lambda", { LambdaArn = "arn:aws:lambda:eu-west-1:111122223333:function:clean:live" }]]) && !contains(keys(local.delivery_statements), "UseSecretKey")
    error_message = "The token comes only from the secret."
  }
}

run "https" {
  command   = apply
  state_key = "https"

  variables {
    destination   = { https = { url = "https://example.com/in", name = "Tool", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" }, gzip = false, attributes = { env = "dev" } } }
    keep_original = {}
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].url == "https://example.com/in" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].name == "Tool" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].access_key == null && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].secrets_manager_configuration[0].secret_arn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].request_configuration[0].content_encoding == "NONE" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].request_configuration[0].common_attributes[0].name == "env" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].s3_backup_mode == "AllData"
    error_message = "The key comes only from the secret."
  }
}

run "https_without_secret" {
  command   = apply
  state_key = "https2"

  variables {
    destination = { https = { url = "https://example.com/in" } }
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].secrets_manager_configuration) == 0 && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].name == "shop-dev-events" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].request_configuration[0].content_encoding == "GZIP" && aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].s3_backup_mode == "FailedDataOnly" && !contains(keys(local.delivery_statements), "ReadSecret")
    error_message = "A secret is a choice."
  }
}

run "own_role" {
  command   = apply
  state_key = "own"

  variables {
    delivery_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = length(module.delivery_role) == 0 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].role_arn == "arn:aws:iam::111122223333:role/own" && output.role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "The own role must be used."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    stream_source = { kinesis = null, msk = null }
    bucket        = { arn = "arn:aws:s3:::shop-events", kms_key_arn = null, error_path = null, other_account = null }
    destination   = { s3 = { path = null, time_zone = null, compression = null, file_extension = null, partition_by = null, partition_retry_seconds = null, lambda_partitions = null, format = null } }
    buffer        = { seconds = null, megabytes = null }
    processing    = { unzip_logs = null, only_message = null, split_json = null, add_newline = null, lambda = null }
    error_logs    = { create = null, retention_in_days = null }
    delivery_role = { role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    alarms        = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.name == "shop-dev-events" && aws_kinesis_firehose_delivery_stream.this.destination == "extended_s3" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].enabled && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_type == "CUSTOMER_MANAGED_CMK" && aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_arn == var.kms_key_arn && length(aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration) + length(aws_kinesis_firehose_delivery_stream.this.msk_source_configuration) == 0
    error_message = "Apps send to an encrypted stream."
  }

  assert {
    condition     = jsonencode(aws_kinesis_firehose_delivery_stream.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-events" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].bucket_arn == "arn:aws:s3:::shop-events" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].kms_key_arn == var.kms_key_arn && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].compression_format == "GZIP" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].custom_time_zone == "UTC" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 300 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 64 && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].prefix == null && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].error_output_prefix == "errors/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_mode == "Disabled" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].role_arn == "arn:aws:iam::111122223333:role/deliver"
    error_message = "Compressed and encrypted files in the bucket."
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration) + length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options) + length(module.error_logs) + length(output.alarm_arns) == 0 && output.log_group_name == null
    error_message = "Everything else is off."
  }

  assert {
    condition     = jsonencode(keys(local.delivery_statements)) == jsonencode(["LookAtBuckets", "UseKeyOfBucket", "WriteFiles"]) && jsonencode(local.delivery_statements.WriteFiles) == jsonencode({ actions = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject"], conditions = [], resources = ["arn:aws:s3:::shop-events/*"] }) && jsonencode(local.delivery_statements.UseKeyOfBucket.conditions) == jsonencode([{ test = "StringEquals", values = ["s3.eu-west-1.amazonaws.com"], variable = "kms:ViaService" }, { test = "StringLike", values = ["arn:aws:s3:::shop-events", "arn:aws:s3:::shop-events/*"], variable = "kms:EncryptionContext:aws:s3:arn" }])
    error_message = "The role may only write to the bucket."
  }

  assert {
    condition     = output.arn == "arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events" && output.id == output.arn && output.name == "shop-dev-events" && output.role_arn == "arn:aws:iam::111122223333:role/deliver"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.producer_policy_json).Statement) == jsonencode([{ Action = ["firehose:PutRecord", "firehose:PutRecordBatch"], Effect = "Allow", Resource = ["arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events"], Sid = "SendRecords" }, { Action = ["kms:Decrypt", "kms:GenerateDataKey"], Condition = { StringEquals = { "kms:ViaService" = "firehose.eu-west-1.amazonaws.com" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseKey" }])
    error_message = "Senders may only send."
  }
}

run "china" {
  command   = apply
  state_key = "cn"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = module.delivery_role[0].data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    bucket      = { arn = "arn:aws-cn:s3:::shop-events" }
  }

  assert {
    condition     = local.delivery_statements.UseKeyOfBucket.conditions[0].values[0] == "s3.cn-north-1.amazonaws.com.cn" && jsondecode(output.producer_policy_json).Statement[0].Resource[0] == "arn:aws-cn:firehose:cn-north-1:111122223333:deliverystream/shop-dev-events"
    error_message = "ARNs must have the right partition."
  }
}

run "iceberg_in_china_fails" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = module.delivery_role[0].data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    bucket      = { arn = "arn:aws-cn:s3:::shop-events" }
    destination = { iceberg = { tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [aws_kinesis_firehose_delivery_stream.this]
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
    name = join("", [for index in range(60) : "a"])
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

run "stream_name_fails" {
  command = plan

  variables {
    stream_name = "a b"
  }

  expect_failures = [var.stream_name]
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

run "two_sources_fails" {
  command = plan

  variables {
    stream_source = { kinesis = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/a" }, msk = { cluster_arn = "arn:aws:kafka:eu-west-1:111122223333:cluster/shop/1", topic = "a" } }
  }

  expect_failures = [var.stream_source]
}

run "kinesis_fails" {
  command = plan

  variables {
    stream_source = { kinesis = { stream_arn = "a" } }
  }

  expect_failures = [var.stream_source]
}

run "kafka_fails" {
  command = plan

  variables {
    stream_source = { msk = { cluster_arn = "a", topic = "a" } }
  }

  expect_failures = [var.stream_source]
}

run "kafka_start_fails" {
  command = plan

  variables {
    stream_source = { msk = { cluster_arn = "arn:aws:kafka:eu-west-1:111122223333:cluster/shop/1", topic = "a", start_at = "now" } }
  }

  expect_failures = [var.stream_source]
}

run "kafka_to_https_fails" {
  command = plan

  variables {
    stream_source = { msk = { cluster_arn = "arn:aws:kafka:eu-west-1:111122223333:cluster/shop/1", topic = "a" } }
    destination   = { https = { url = "https://a.b" } }
  }

  expect_failures = [var.stream_source]
}

run "bucket_fails" {
  command = plan

  variables {
    bucket = { arn = "x" }
  }

  expect_failures = [var.bucket]
}

run "bucket_error_path_fails" {
  command = plan

  variables {
    bucket = { arn = "arn:aws:s3:::shop-events", error_path = "errors/" }
  }

  expect_failures = [var.bucket]
}

run "two_destinations_fails" {
  command = plan

  variables {
    destination = { s3 = {}, https = { url = "https://a.b" } }
  }

  expect_failures = [var.destination]
}

run "compression_fails" {
  command = plan

  variables {
    destination = { s3 = { compression = "BZIP" } }
  }

  expect_failures = [var.destination]
}

run "file_extension_fails" {
  command = plan

  variables {
    destination = { s3 = { file_extension = "gz" } }
  }

  expect_failures = [var.destination]
}

run "time_zone_fails" {
  command = plan

  variables {
    destination = { s3 = { time_zone = "GMT+1" } }
  }

  expect_failures = [var.destination]
}

run "path_start_fails" {
  command = plan

  variables {
    destination = { s3 = { path = "/a/" } }
  }

  expect_failures = [var.destination]
}

run "path_error_type_fails" {
  command = plan

  variables {
    destination = { s3 = { path = "!{firehose:error-output-type}/" } }
  }

  expect_failures = [var.destination]
}

run "partition_unused_fails" {
  command = plan

  variables {
    destination = { s3 = { path = "a/", partition_by = { kind = ".kind" } } }
  }

  expect_failures = [var.destination]
}

run "partition_unknown_fails" {
  command = plan

  variables {
    destination = { s3 = { path = "!{partitionKeyFromQuery:kind}/" } }
  }

  expect_failures = [var.destination]
}

run "partition_retry_fails" {
  command = plan

  variables {
    destination = { s3 = { partition_retry_seconds = 7201 } }
  }

  expect_failures = [var.destination]
}

run "lambda_partitions_fails" {
  command = plan

  variables {
    destination = { s3 = { lambda_partitions = true } }
  }

  expect_failures = [var.destination]
}

run "lambda_partitions_without_function_fails" {
  command = plan

  variables {
    destination = { s3 = { path = "!{partitionKeyFromLambda:a}/", lambda_partitions = true } }
  }

  expect_failures = [var.processing]
}

run "format_fails" {
  command = plan

  variables {
    destination = { s3 = { format = { type = "csv", database = "a", table = "b" } } }
  }

  expect_failures = [var.destination]
}

run "format_two_readers_fails" {
  command = plan

  variables {
    destination = { s3 = { format = { database = "a", table = "b", timestamp_formats = ["millis"], key_mappings = { a = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_empty_fails" {
  command = plan

  variables {
    destination = { iceberg = { tables = {} } }
  }

  expect_failures = [var.destination]
}

run "iceberg_hyphen_fails" {
  command = plan

  variables {
    destination = { iceberg = { tables = { a = { database = "a-b", table = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_without_route_fails" {
  command = plan

  variables {
    destination = { iceberg = { tables = { a = { database = "a", table = "b" }, c = { database = "a", table = "c" } } } }
  }

  expect_failures = [var.processing]
}

run "iceberg_update_fails" {
  command = plan

  variables {
    destination = { iceberg = { tables = { a = { database = "a", table = "b", unique_keys = ["id"] } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_operation_fails" {
  command = plan

  variables {
    destination = { iceberg = { route = { database = ".a", table = ".b", operation = ".c" }, tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_table_bucket_fails" {
  command = plan

  variables {
    destination = { iceberg = { table_bucket_arn = "x", tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_lake_formation_fails" {
  command = plan

  variables {
    destination = { iceberg = { lake_formation = true, tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_data_bucket_fails" {
  command = plan

  variables {
    destination = { iceberg = { data_bucket = { arn = "x" }, tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "iceberg_key_fails" {
  command = plan

  variables {
    destination = { iceberg = { kms_key_arn = "x", tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [var.destination]
}

run "redshift_url_fails" {
  command = plan

  variables {
    destination = { redshift = { jdbc_url = "a", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" }, table = "a" } }
  }

  expect_failures = [var.destination]
}

run "redshift_gzip_fails" {
  command = plan

  variables {
    destination = { redshift = { jdbc_url = "jdbc:redshift://a:5439/b", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" }, table = "a", copy_options = "gzip" } }
  }

  expect_failures = [var.destination]
}

run "secret_fails" {
  command = plan

  variables {
    destination = { https = { url = "https://a.b", secret = { arn = "x" } } }
  }

  expect_failures = [var.destination]
}

run "opensearch_domain_fails" {
  command = plan

  variables {
    destination = { opensearch = { domain_arn = "x", index = "a" } }
  }

  expect_failures = [var.destination]
}

run "opensearch_index_fails" {
  command = plan

  variables {
    destination = { opensearch = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/search", index = "A" } }
  }

  expect_failures = [var.destination]
}

run "opensearch_rotation_fails" {
  command = plan

  variables {
    destination = { opensearch = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/search", index = "a", rotate_index = "year" } }
  }

  expect_failures = [var.destination]
}

run "serverless_endpoint_fails" {
  command = plan

  variables {
    destination = { opensearch_serverless = { collection_arn = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123", endpoint = "a", index = "a" } }
  }

  expect_failures = [var.destination]
}

run "vpc_fails" {
  command = plan

  variables {
    destination = { opensearch = { domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/search", index = "a", vpc = { subnet_ids = [], security_group_ids = [] } } }
  }

  expect_failures = [var.destination]
}

run "splunk_fails" {
  command = plan

  variables {
    destination = { splunk = { url = "https://a.b", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" }, wait_seconds = 10 } }
  }

  expect_failures = [var.destination]
}

run "https_plain_fails" {
  command = plan

  variables {
    destination = { https = { url = "http://a.b" } }
  }

  expect_failures = [var.destination]
}

run "buffer_seconds_fails" {
  command = plan

  variables {
    buffer = { seconds = 901 }
  }

  expect_failures = [var.buffer]
}

run "buffer_splunk_fails" {
  command = plan

  variables {
    buffer      = { megabytes = 6 }
    destination = { splunk = { url = "https://a.b", secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/dw-AbCdEf" } } }
  }

  expect_failures = [var.buffer]
}

run "buffer_format_fails" {
  command = plan

  variables {
    buffer      = { megabytes = 63 }
    destination = { s3 = { format = { database = "a", table = "b" } } }
  }

  expect_failures = [var.buffer]
}

run "buffer_partitions_fails" {
  command = plan

  variables {
    buffer      = { seconds = 59 }
    destination = { s3 = { path = "!{partitionKeyFromQuery:a}/", partition_by = { a = ".a" } } }
  }

  expect_failures = [var.buffer]
}

run "retry_s3_fails" {
  command = plan

  variables {
    retry_seconds = 10
  }

  expect_failures = [var.retry_seconds]
}

run "retry_high_fails" {
  command = plan

  variables {
    retry_seconds = 7201
    destination   = { https = { url = "https://a.b" } }
  }

  expect_failures = [var.retry_seconds]
}

run "only_message_fails" {
  command = plan

  variables {
    processing = { only_message = true }
  }

  expect_failures = [var.processing]
}

run "split_json_fails" {
  command = plan

  variables {
    processing = { split_json = true }
  }

  expect_failures = [var.processing]
}

run "newline_fails" {
  command = plan

  variables {
    processing  = { add_newline = true }
    destination = { https = { url = "https://a.b" } }
  }

  expect_failures = [var.processing]
}

run "lambda_fails" {
  command = plan

  variables {
    processing = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:clean" } }
  }

  expect_failures = [var.processing]
}

run "original_iceberg_fails" {
  command = plan

  variables {
    keep_original = {}
    destination   = { iceberg = { tables = { a = { database = "a", table = "b" } } } }
  }

  expect_failures = [var.keep_original]
}

run "original_bucket_fails" {
  command = plan

  variables {
    keep_original = { another_bucket = { arn = "arn:aws:s3:::x-y-z" } }
    destination   = { https = { url = "https://a.b" } }
  }

  expect_failures = [var.keep_original]
}

run "original_path_fails" {
  command = plan

  variables {
    keep_original = { path = "!{timestamp:yyyy}/" }
  }

  expect_failures = [var.keep_original]
}

run "error_logs_fails" {
  command = plan

  variables {
    error_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.error_logs]
}

run "role_fails" {
  command = plan

  variables {
    delivery_role = { role = { arn = "x" } }
  }

  expect_failures = [var.delivery_role]
}

run "role_two_fails" {
  command = plan

  variables {
    delivery_role = { role = { arn = "arn:aws:iam::111122223333:role/a" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b" }
  }

  expect_failures = [var.delivery_role]
}

run "role_policy_fails" {
  command = plan

  variables {
    delivery_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.delivery_role]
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
    alarms = { disabled = ["conversion_failed"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { delivery_late = 0 } }
  }

  expect_failures = [var.alarms]
}

run "how_json_becomes_columns" {
  command = plan

  variables {
    destination = { s3 = { format = { database = "a", table = "b", table_version = "7", case_sensitive = true, dots_to_underscores = true } } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].version_id == "7" && !aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].case_insensitive && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].convert_dots_in_json_keys_to_underscores
    error_message = "The version of the table and the names of the fields must reach the stream."
  }
}

run "how_json_becomes_columns_by_default" {
  command = plan

  variables {
    destination = { s3 = { format = { database = "a", table = "b" } } }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].version_id == "LATEST" && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].case_insensitive && !aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].convert_dots_in_json_keys_to_underscores && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].column_to_json_key_mappings == null
    error_message = "By default AWS takes the newest table and does not look at capital letters."
  }
}

run "errors_of_one_table" {
  command = plan

  variables {
    destination = { iceberg = { route = { database = ".a", table = ".b" }, tables = { clicks = { database = "a", table = "clicks" }, orders = { database = "a", table = "orders", error_path = "errors/orders/" } } } }
  }

  assert {
    condition     = jsonencode(aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].destination_table_configuration[*].s3_error_output_prefix) == jsonencode([null, "errors/orders/"])
    error_message = "Only the named table may have its own folder for errors."
  }
}

run "table_version_fails" {
  command = plan

  variables {
    destination = { s3 = { format = { database = "a", table = "b", table_version = "new" } } }
  }

  expect_failures = [var.destination]
}

run "case_sensitive_with_own_times_fails" {
  command = plan

  variables {
    destination = { s3 = { format = { database = "a", table = "b", timestamp_formats = ["millis"], case_sensitive = true } } }
  }

  expect_failures = [var.destination]
}

run "table_error_path_fails" {
  command = plan

  variables {
    destination = { iceberg = { tables = { a = { database = "a", table = "b", error_path = "/errors" } } } }
  }

  expect_failures = [var.destination]
}
