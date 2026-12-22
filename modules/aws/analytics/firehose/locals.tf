locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # AWS WAF accepts only streams whose name starts with aws-waf-logs-.
  stream_name = var.waf_logs_prefix ? "aws-waf-logs-${local.rendered_name}" : local.rendered_name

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

  destination_types  = [for type, config in var.destination : type if config != null]
  destination_type   = length(local.destination_types) == 1 ? local.destination_types[0] : null
  destination_config = local.destination_type == null ? null : var.destination[local.destination_type]

  kinesis_source = var.stream_source.kinesis_stream
  direct_put     = local.kinesis_source == null

  stream_arn = "arn:${local.partition}:firehose:${local.region}:${local.account_id}:deliverystream/${local.stream_name}"

  log_group_name         = "/aws/kinesisfirehose/${local.stream_name}"
  log_stream_destination = "DestinationDelivery"
  log_stream_backup      = "BackupDelivery"
  log_stream_arns = [
    for stream in [local.log_stream_destination, local.log_stream_backup] :
    "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}:log-stream:${stream}"
  ]

  # Every S3 block the stream writes: the destination's s3 target and, for extended_s3 and
  # redshift, the optional s3_backup target.
  s3_targets = merge(
    { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
    { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
  )
  s3_bucket_arns               = distinct([for target in values(local.s3_targets) : target.bucket_arn])
  s3_cross_account_bucket_arns = distinct([for target in values(local.s3_targets) : target.bucket_arn if target.cross_account])

  secret_arn         = try(local.destination_config.secret_arn, null)
  secret_kms_key_arn = local.secret_arn == null ? null : coalesce(try(local.destination_config.secret_kms_key_arn, null), var.kms_key_arn)

  format_conversion    = try(var.destination.extended_s3.format_conversion, null)
  dynamic_partitioning = try(var.destination.extended_s3.dynamic_partitioning, null)
  glue_catalog_id      = local.format_conversion == null ? null : coalesce(local.format_conversion.schema.catalog_id, local.account_id)

  opensearch_domain_arn = try(var.destination.opensearch.domain_arn, null)
  aoss_collection_arn   = try(var.destination.opensearchserverless.collection_arn, null)

  # The provider does not store processor parameters that equal the AWS default, so sending one
  # causes a permanent diff. Defaults: 3 retries, 60 s, 1 MB (256 KB for Splunk).
  lambda = var.processing.lambda
  lambda_parameters = local.lambda == null ? [] : concat(
    [{ parameter_name = "LambdaArn", parameter_value = local.lambda.function_arn }],
    local.lambda.number_of_retries == null || local.lambda.number_of_retries == 3 ? [] : [{ parameter_name = "NumberOfRetries", parameter_value = tostring(local.lambda.number_of_retries) }],
    local.lambda.buffer_size_mb == null || local.lambda.buffer_size_mb == (local.destination_type == "splunk" ? 0.256 : 1) ? [] : [{ parameter_name = "BufferSizeInMBs", parameter_value = tostring(local.lambda.buffer_size_mb) }],
    local.lambda.buffer_interval_seconds == null || local.lambda.buffer_interval_seconds == 60 ? [] : [{ parameter_name = "BufferIntervalInSeconds", parameter_value = tostring(local.lambda.buffer_interval_seconds) }],
  )
  processors = concat(
    [
      for processor in var.processing.processors : {
        type       = processor.type
        parameters = [for parameter, value in processor.parameters : { parameter_name = parameter, parameter_value = value }]
      }
    ],
    local.lambda == null ? [] : [{ type = "Lambda", parameters = local.lambda_parameters }],
  )

  backup_enabled = local.destination_config == null ? false : contains(["Enabled", "AllDocuments", "AllData", "AllEvents"], local.destination_config.s3_backup_mode)

  # Delivery role inline policy. Each statement is present only when its feature is set. The
  # bucket/* object wildcard is needed because the prefix can be an expression; the EC2 network
  # interface actions on * are required by AWS for VPC delivery (both named in the README).
  delivery_statements = {
    S3Bucket = {
      Sid      = "S3Bucket"
      Effect   = "Allow"
      Action   = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
      Resource = local.s3_bucket_arns
    }
    S3Object = {
      Sid      = "S3Object"
      Effect   = "Allow"
      Action   = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject"]
      Resource = [for bucket in local.s3_bucket_arns : "${bucket}/*"]
    }
    S3ObjectAcl = length(local.s3_cross_account_bucket_arns) == 0 ? null : {
      Sid      = "S3ObjectAcl"
      Effect   = "Allow"
      Action   = ["s3:PutObjectAcl"]
      Resource = [for bucket in local.s3_cross_account_bucket_arns : "${bucket}/*"]
    }
    S3Kms = {
      Sid      = "S3Kms"
      Effect   = "Allow"
      Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
      Resource = [var.kms_key_arn]
      Condition = {
        StringEquals = { "kms:ViaService" = "s3.${local.region}.amazonaws.com" }
        StringLike   = { "kms:EncryptionContext:aws:s3:arn" = concat(local.s3_bucket_arns, [for bucket in local.s3_bucket_arns : "${bucket}/*"]) }
      }
    }
    Logs = {
      Sid      = "Logs"
      Effect   = "Allow"
      Action   = ["logs:PutLogEvents"]
      Resource = local.log_stream_arns
    }
    KinesisSource = local.kinesis_source == null ? null : {
      Sid      = "KinesisSource"
      Effect   = "Allow"
      Action   = ["kinesis:DescribeStream", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
      Resource = [local.kinesis_source.stream_arn]
    }
    KinesisSourceKms = local.kinesis_source == null ? null : {
      Sid      = "KinesisSourceKms"
      Effect   = "Allow"
      Action   = ["kms:Decrypt"]
      Resource = [local.kinesis_source.kms_key_arn]
      Condition = {
        StringEquals = { "kms:ViaService" = "kinesis.${split(":", local.kinesis_source.stream_arn)[3]}.amazonaws.com" }
        StringLike   = { "kms:EncryptionContext:aws:kinesis:arn" = local.kinesis_source.stream_arn }
      }
    }
    Lambda = local.lambda == null ? null : {
      Sid      = "Lambda"
      Effect   = "Allow"
      Action   = ["lambda:GetFunctionConfiguration", "lambda:InvokeFunction"]
      Resource = [local.lambda.function_arn]
    }
    Glue = local.format_conversion == null ? null : {
      Sid    = "Glue"
      Effect = "Allow"
      Action = ["glue:GetTable", "glue:GetTableVersion", "glue:GetTableVersions"]
      Resource = [
        "arn:${local.partition}:glue:${local.region}:${local.glue_catalog_id}:catalog",
        "arn:${local.partition}:glue:${local.region}:${local.glue_catalog_id}:database/${local.format_conversion.schema.database_name}",
        "arn:${local.partition}:glue:${local.region}:${local.glue_catalog_id}:table/${local.format_conversion.schema.database_name}/${local.format_conversion.schema.table_name}",
      ]
    }
    Secret = local.secret_arn == null ? null : {
      Sid      = "Secret"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [local.secret_arn]
    }
    SecretKms = local.secret_arn == null ? null : {
      Sid      = "SecretKms"
      Effect   = "Allow"
      Action   = ["kms:Decrypt"]
      Resource = [local.secret_kms_key_arn]
      Condition = {
        StringEquals = { "kms:ViaService" = "secretsmanager.${split(":", local.secret_arn)[3]}.amazonaws.com" }
      }
    }
    OpenSearch = local.opensearch_domain_arn == null ? null : {
      Sid      = "OpenSearch"
      Effect   = "Allow"
      Action   = ["es:DescribeDomain", "es:DescribeDomainConfig", "es:DescribeDomains"]
      Resource = [local.opensearch_domain_arn]
    }
    OpenSearchServerless = local.aoss_collection_arn == null ? null : {
      Sid      = "OpenSearchServerless"
      Effect   = "Allow"
      Action   = ["aoss:APIAccessAll"]
      Resource = [local.aoss_collection_arn]
    }
    VpcDelivery = var.network == null ? null : {
      Sid    = "VpcDelivery"
      Effect = "Allow"
      Action = [
        "ec2:CreateNetworkInterface", "ec2:CreateNetworkInterfacePermission", "ec2:DeleteNetworkInterface",
        "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcAttribute", "ec2:DescribeVpcs",
      ]
      Resource = ["*"]
    }
  }

  delivery_policy_json = jsonencode({
    Version   = "2012-10-17"
    Statement = [for sid, statement in local.delivery_statements : statement if statement != null]
  })

  # Direct PUT writers attach this policy. A Kinesis-sourced stream rejects PutRecord, so it is null there.
  producer_policy_json = !local.direct_put ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "PutRecords"
        Effect   = "Allow"
        Action   = ["firehose:PutRecord", "firehose:PutRecordBatch"]
        Resource = [local.stream_arn]
      },
      {
        Sid       = "StreamKey"
        Effect    = "Allow"
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = [var.kms_key_arn]
        Condition = { StringEquals = { "kms:ViaService" = "firehose.${local.region}.amazonaws.com" } }
      },
    ]
  })

  metric_prefix = lookup({
    extended_s3          = "DeliveryToS3"
    redshift             = "DeliveryToRedshift"
    opensearch           = "DeliveryToAmazonOpenSearchService"
    opensearchserverless = "DeliveryToAmazonOpenSearchServerless"
    http_endpoint        = "DeliveryToHttpEndpoint"
    splunk               = "DeliveryToSplunk"
  }, coalesce(local.destination_type, "extended_s3"))

  opensearch_type = contains(["opensearch", "opensearchserverless"], coalesce(local.destination_type, "none"))

  # Default thresholds (caller overrides by key in alarms.thresholds). Only the 900 s data
  # freshness value is AWS guidance; the others are module choices pending sandbox data.
  alarm_catalog = {
    delivery_data_freshness = {
      present     = true
      metric_name = "${local.metric_prefix}.DataFreshness"
      statistic   = "Maximum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 900
      description = "Oldest record in the stream has waited at least the threshold in seconds for delivery to ${coalesce(local.destination_type, "the destination")}. Check the DestinationDelivery log stream in ${local.log_group_name} for errors, the destination's health and the delivery role's permissions; records are dropped after 24 hours."
    }
    delivery_success = {
      present     = true
      metric_name = "${local.metric_prefix}.Success"
      statistic   = local.destination_type == "http_endpoint" ? "Minimum" : "Average"
      operator    = "LessThanThreshold"
      threshold   = 1
      description = "Some deliveries to ${coalesce(local.destination_type, "the destination")} failed. Read the DestinationDelivery log stream in ${local.log_group_name}; check destination availability, credentials in the secret and the delivery role. Failed records go to the S3 backup target."
    }
    destination_auth_failure = {
      present     = local.opensearch_type
      metric_name = "${local.metric_prefix}.AuthFailure"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "OpenSearch rejected the delivery role. Check the domain access policy or collection data access policy and the fine-grained access role mapping for the delivery role."
    }
    destination_delivery_rejected = {
      present     = local.opensearch_type
      metric_name = "${local.metric_prefix}.DeliveryRejected"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "OpenSearch rejected documents (mapping or index errors). Inspect the failed documents in the S3 backup target and fix the index mapping or the transform."
    }
    throttled_records = {
      present     = local.direct_put
      metric_name = "ThrottledRecords"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "Producers are throttled by the stream's throughput quota. Retry with backoff in producers, batch with PutRecordBatch, or request a quota increase."
    }
    kms_key_access_denied = {
      present     = local.direct_put
      metric_name = "KMSKeyAccessDenied"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "Firehose cannot use the stream key. Check the key policy and the grant Firehose holds on kms_key_arn; delivery stops until access is restored."
    }
    kms_key_disabled = {
      present     = local.direct_put
      metric_name = "KMSKeyDisabled"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "The stream key is disabled. Re-enable kms_key_arn; records are dropped after 24 hours."
    }
    kms_key_invalid_state = {
      present     = local.direct_put
      metric_name = "KMSKeyInvalidState"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "The stream key is in an invalid state (for example pending deletion). Cancel deletion or restore kms_key_arn."
    }
    kms_key_not_found = {
      present     = local.direct_put
      metric_name = "KMSKeyNotFound"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "The stream key no longer exists. The stream cannot deliver; recreate the stream with a valid kms_key_arn."
    }
    kms_dry_run_key_access_denied = {
      present     = local.direct_put
      metric_name = "KMSDryRunKeyAccessDenied"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "Producers call PutRecord without kms:GenerateDataKey or kms:Decrypt on the stream key. Attach producer_policy_json to the producer role and add it to the key policy."
    }
    source_millis_behind_latest = {
      present     = !local.direct_put
      metric_name = "KinesisMillisBehindLatest"
      statistic   = "Maximum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 900000
      description = "Firehose is reading the source Kinesis stream far behind its tip. Check delivery errors, the delivery role's Kinesis and KMS access, and the source stream's retention."
    }
    processing_lambda_failures = {
      present     = local.lambda != null
      metric_name = "ExecuteProcessing.Success"
      statistic   = "Average"
      operator    = "LessThanThreshold"
      threshold   = 1
      description = "Lambda transform invocations failed. Check the function's logs, timeout and concurrency, and the delivery role's lambda:InvokeFunction permission."
    }
    format_conversion_failed_records = {
      present     = local.format_conversion != null
      metric_name = "FailedConversion.Records"
      statistic   = "Sum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "Records failed format conversion. Compare the input JSON with the Glue table schema and inspect the error output prefix in S3."
    }
    partition_count_exceeded = {
      present     = local.dynamic_partitioning != null
      metric_name = "PartitionCountExceeded"
      statistic   = "Maximum"
      operator    = "GreaterThanOrEqualToThreshold"
      threshold   = 1
      description = "Dynamic partitioning exceeded the active partition limit. Reduce partition key cardinality or request a quota increase; excess records go to the error prefix."
    }
    backup_success = {
      present     = local.backup_enabled
      metric_name = "BackupToS3.Success"
      statistic   = "Average"
      operator    = "LessThanThreshold"
      threshold   = 1
      description = "Writes to the S3 backup target failed. Check the BackupDelivery log stream in ${local.log_group_name}, the bucket policy and the S3 key permissions of the delivery role."
    }
  }

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.description
      namespace           = "AWS/Firehose"
      metric_name         = alarm.metric_name
      dimensions          = { DeliveryStreamName = local.stream_name }
      statistic           = alarm.statistic
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 300
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
    }
    if var.alarms.create && alarm.present && !contains(var.alarms.disabled, key)
  }
}
