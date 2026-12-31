locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  pipeline_name = coalesce(var.pipeline_name, local.rendered_name)
  region        = data.aws_region.current.region
  role_arn      = var.pipeline_role.role == null ? one(module.pipeline_role[*].arn) : var.pipeline_role.role.arn
  log_group     = "/aws/vendedlogs/OpenSearchIngestion/${local.pipeline_name}/pipeline"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  from_http     = var.source_data == null ? false : var.source_data.http != null
  from_otel     = var.source_data == null ? false : var.source_data.otel != null
  from_s3       = var.source_data == null ? false : var.source_data.s3 != null
  from_kinesis  = var.source_data == null ? false : var.source_data.kinesis != null
  from_dynamodb = var.source_data == null ? false : var.source_data.dynamodb != null
  from_msk      = var.source_data == null ? false : var.source_data.msk != null
  to_collection = var.sink == null ? false : var.sink.collection != null
  to_domain     = var.sink == null ? false : var.sink.domain != null
  exports       = local.from_dynamodb ? var.source_data.dynamodb.export_bucket != null : false
  receives      = var.definition != null || local.from_http || local.from_otel

  codecs = { json = "json", lines = "newline", csv = "csv" }

  push_plugin = local.from_otel ? { logs = "otel_logs_source", metrics = "otel_metrics_source", traces = "otel_trace_source" }[var.source_data.otel.signal] : "http"

  http_path = local.from_http ? var.source_data.http.path : null
  otel_path = local.from_otel ? coalesce(var.source_data.otel.path, "/v1/${var.source_data.otel.signal}") : null

  source_block = merge(
    { for name in ["http"] : name => { path = local.http_path } if local.from_http },
    { for name in local.from_otel ? [local.push_plugin] : [] : name => { path = local.otel_path } },
    { for name in ["s3"] : name => {
      acknowledgments   = true
      notification_type = "sqs"
      compression       = var.source_data.s3.compression
      codec             = { (local.codecs[var.source_data.s3.format]) = null }
      sqs               = { queue_url = var.source_data.s3.queue.url, visibility_duplication_protection = true }
      aws               = { region = local.region }
    } if local.from_s3 },
    { for name in ["kinesis_data_streams"] : name => merge(
      {
        acknowledgments   = true
        codec             = { (local.codecs[var.source_data.kinesis.format]) = null }
        consumer_strategy = var.source_data.kinesis.fan_out ? "fan-out" : "polling"
        streams           = [{ stream_arn = var.source_data.kinesis.stream_arn, initial_position = var.source_data.kinesis.from_start ? "EARLIEST" : "LATEST" }]
        aws               = { region = local.region }
      },
      { for key in ["polling"] : key => { max_polling_records = 10000, idle_time_between_reads = "250ms" } if !var.source_data.kinesis.fan_out },
    ) if local.from_kinesis },
    { for name in ["dynamodb"] : name => {
      tables = [merge(
        { table_arn = var.source_data.dynamodb.table_arn, stream = { start_position = "LATEST" } },
        { for export in ["export"] : export => merge(
          { s3_bucket = split(":::", var.source_data.dynamodb.export_bucket.arn)[1], s3_prefix = var.source_data.dynamodb.export_bucket.path },
          { for key in ["s3_sse_kms_key_id"] : key => var.source_data.dynamodb.export_bucket.kms_key_arn if var.source_data.dynamodb.export_bucket.kms_key_arn != null },
        ) if var.source_data.dynamodb.export_bucket != null },
      )]
      aws = { region = local.region }
    } if local.from_dynamodb },
    { for name in ["kafka"] : name => {
      acknowledgments = true
      topics          = [{ name = var.source_data.msk.topic, group_id = local.msk_group, serde_format = var.source_data.msk.format }]
      aws             = { msk = { arn = var.source_data.msk.cluster_arn }, region = local.region }
    } if local.from_msk },
  )

  msk_group = local.from_msk ? coalesce(var.source_data.msk.group, local.pipeline_name) : null

  dynamodb_document = {
    document_id           = "$${getMetadata(\"primary_key\")}"
    action                = "$${getMetadata(\"opensearch_action\")}"
    document_version      = "$${getMetadata(\"document_version\")}"
    document_version_type = "external"
  }

  search_sinks = [
    for sink in concat(
      [for collection in [var.sink == null ? null : var.sink.collection] : {
        endpoint    = collection.endpoint
        index       = collection.index
        document_id = collection.document_id
        aws = merge(
          { region = local.region, serverless = true },
          { for key in ["serverless_options"] : key => { network_policy_name = local.pipeline_name } if !collection.public },
        )
      } if collection != null],
      [for domain in [var.sink == null ? null : var.sink.domain] : {
        endpoint    = "https://${trimprefix(domain.endpoint, "https://")}"
        index       = domain.index
        document_id = domain.document_id
        aws         = { region = local.region }
      } if domain != null],
      ) : { opensearch = merge(
        {
          hosts = [sink.endpoint]
          index = sink.index
          aws   = sink.aws
          dlq   = { s3 = { bucket = split(":::", var.failed_records.bucket_arn)[1], key_path_prefix = trimsuffix(var.failed_records.path, "/"), region = local.region } }
        },
        { for key, value in local.dynamodb_document : key => value if local.from_dynamodb },
        { for key in ["document_id"] : key => sink.document_id if sink.document_id != null },
    ) }
  ]

  s3_sinks = [
    for bucket in [var.sink == null ? null : var.sink.s3] : { s3 = {
      bucket      = split(":::", bucket.bucket_arn)[1]
      object_key  = { path_prefix = bucket.path }
      compression = bucket.compression
      threshold   = { event_collect_timeout = "${bucket.seconds}s", maximum_size = "50mb" }
      codec       = { (bucket.format) = null }
      aws         = { region = local.region }
    } } if bucket != null
  ]

  body = var.definition != null ? var.definition : yamlencode({
    version = "2"
    main = merge(
      { source = local.source_block, sink = concat(local.search_sinks, local.s3_sinks) },
      { for key in ["processor"] : key => jsondecode(var.processors) if length(jsondecode(var.processors)) > 0 },
    )
  })

  write_buckets = concat(
    [for bucket in [var.sink == null ? null : var.sink.s3] : { objects = "${bucket.bucket_arn}/${replace(bucket.path, "/%\\{.*$/", "")}*", key = bucket.kms_key_arn } if bucket != null],
    [for bucket in [var.failed_records] : { objects = "${bucket.bucket_arn}/${bucket.path}*", key = bucket.kms_key_arn } if bucket != null],
  )

  via_s3 = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.${local.region}.${data.aws_partition.current.dns_suffix}"] }]

  role_statements = merge(
    { for sid in ["UseBufferKey"] : sid => {
      actions    = ["kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext"]
      resources  = [var.kms_key_arn]
      conditions = []
    } if var.persistent_buffer && var.encryption == "customer_key" },
    { for sid in ["ReadQueue"] : sid => {
      actions    = ["sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:ReceiveMessage"]
      resources  = [var.source_data.s3.queue.arn]
      conditions = []
    } if local.from_s3 },
    { for sid in ["ReadFiles"] : sid => {
      actions    = ["s3:GetObject"]
      resources  = [for arn in var.source_data.s3.bucket_arns : "${arn}/*"]
      conditions = []
    } if local.from_s3 },
    { for sid in ["ListBuckets"] : sid => {
      actions    = ["s3:GetBucketLocation", "s3:ListBucket"]
      resources  = var.source_data.s3.bucket_arns
      conditions = []
    } if local.from_s3 },
    { for sid in ["DecryptFiles"] : sid => {
      actions    = ["kms:Decrypt"]
      resources  = var.source_data.s3.kms_key_arns
      conditions = []
    } if local.from_s3 ? length(var.source_data.s3.kms_key_arns) > 0 : false },
    { for sid in ["ReadStream"] : sid => {
      actions = concat(
        ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"],
        var.source_data.kinesis.fan_out ? ["kinesis:ListStreamConsumers", "kinesis:RegisterStreamConsumer"] : [],
      )
      resources  = [var.source_data.kinesis.stream_arn]
      conditions = []
    } if local.from_kinesis },
    { for sid in ["ReadAsConsumer"] : sid => {
      actions    = ["kinesis:DescribeStreamConsumer", "kinesis:SubscribeToShard"]
      resources  = [var.source_data.kinesis.stream_arn, "${var.source_data.kinesis.stream_arn}/consumer/*"]
      conditions = []
    } if local.from_kinesis ? var.source_data.kinesis.fan_out : false },
    { for sid in ["DecryptStream"] : sid => {
      actions    = ["kms:Decrypt"]
      resources  = [var.source_data.kinesis.kms_key_arn]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["kinesis.${local.region}.${data.aws_partition.current.dns_suffix}"] }]
    } if local.from_kinesis ? var.source_data.kinesis.kms_key_arn != null : false },
    { for sid in ["LookAtTable"] : sid => {
      actions    = concat(["dynamodb:DescribeTable"], var.source_data.dynamodb.export_bucket == null ? [] : ["dynamodb:DescribeContinuousBackups", "dynamodb:ExportTableToPointInTime"])
      resources  = [var.source_data.dynamodb.table_arn]
      conditions = []
    } if local.from_dynamodb },
    { for sid in ["ReadChanges"] : sid => {
      actions    = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"]
      resources  = ["${var.source_data.dynamodb.table_arn}/stream/*"]
      conditions = []
    } if local.from_dynamodb },
    { for sid in ["DecryptTable"] : sid => {
      actions    = ["kms:Decrypt"]
      resources  = [var.source_data.dynamodb.kms_key_arn]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["dynamodb.${local.region}.${data.aws_partition.current.dns_suffix}"] }]
    } if local.from_dynamodb ? var.source_data.dynamodb.kms_key_arn != null : false },
    { for sid in ["LookAtExport"] : sid => {
      actions    = ["dynamodb:DescribeExport"]
      resources  = ["${var.source_data.dynamodb.table_arn}/export/*"]
      conditions = []
    } if local.exports },
    { for sid in ["UseExportFiles"] : sid => {
      actions    = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject", "s3:PutObjectAcl"]
      resources  = ["${var.source_data.dynamodb.export_bucket.arn}/${var.source_data.dynamodb.export_bucket.path}*"]
      conditions = []
    } if local.exports },
    { for sid in ["UseExportKey"] : sid => {
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = [var.source_data.dynamodb.export_bucket.kms_key_arn]
      conditions = []
    } if local.exports ? var.source_data.dynamodb.export_bucket.kms_key_arn != null : false },
    { for sid in ["ConnectToKafka"] : sid => {
      actions    = ["kafka-cluster:Connect", "kafka-cluster:DescribeCluster", "kafka:DescribeClusterV2", "kafka:GetBootstrapBrokers"]
      resources  = [var.source_data.msk.cluster_arn]
      conditions = []
    } if local.from_msk },
    { for sid in ["ReadTopic"] : sid => {
      actions    = ["kafka-cluster:DescribeTopic", "kafka-cluster:ReadData"]
      resources  = ["${replace(var.source_data.msk.cluster_arn, ":cluster/", ":topic/")}/${var.source_data.msk.topic}"]
      conditions = []
    } if local.from_msk },
    { for sid in ["KeepPosition"] : sid => {
      actions    = ["kafka-cluster:AlterGroup", "kafka-cluster:DescribeGroup"]
      resources  = ["${replace(var.source_data.msk.cluster_arn, ":cluster/", ":group/")}/${local.msk_group}"]
      conditions = []
    } if local.from_msk },
    { for sid in ["WriteCollection"] : sid => {
      actions    = ["aoss:APIAccessAll"]
      resources  = [var.sink.collection.arn]
      conditions = []
    } if local.to_collection },
    { for sid in ["OpenNetworkOfCollection"] : sid => {
      actions    = concat(["aoss:BatchGetCollection"], var.sink.collection.public ? [] : ["aoss:CreateSecurityPolicy", "aoss:GetSecurityPolicy", "aoss:UpdateSecurityPolicy"])
      resources  = ["*"]
      conditions = [{ test = "StringEquals", variable = "aoss:collection", values = [var.sink.collection.name] }]
    } if local.to_collection },
    { for sid in ["LookAtDomain"] : sid => {
      actions    = ["es:DescribeDomain"]
      resources  = [var.sink.domain.arn]
      conditions = []
    } if local.to_domain },
    { for sid in ["WriteDomain"] : sid => {
      actions    = ["es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPost", "es:ESHttpPut"]
      resources  = ["${var.sink.domain.arn}/*"]
      conditions = []
    } if local.to_domain },
    { for sid in ["WriteFiles"] : sid => {
      actions    = ["s3:PutObject"]
      resources  = local.write_buckets[*].objects
      conditions = []
    } if length(local.write_buckets) > 0 },
    { for sid in ["EncryptFiles"] : sid => {
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = distinct([for bucket in local.write_buckets : bucket.key if bucket.key != null])
      conditions = local.via_s3
    } if length([for bucket in local.write_buckets : bucket.key if bucket.key != null]) > 0 },
    var.access,
  )

  alarm_catalog = merge(
    { max_units = { metric = "computeUnits", statistic = "Maximum", threshold = var.units.max, period = 900, text = "The pipeline ${local.pipeline_name} works at its max of ${var.units.max} units and may fall behind. Raise units.max." } },
    { for key in ["refused_documents"] : key => { metric = "main.opensearch.documentErrors.count", statistic = "Sum", threshold = 1, period = 60, text = "OpenSearch refuses records of ${local.pipeline_name}. Look at the fields of the index, the rights of the role and the bucket of failed_records." } if local.to_collection || local.to_domain },
    { for key in ["failed_records"] : key => { metric = "main.opensearch.s3.dlqS3RecordsSuccess.count", statistic = "Sum", threshold = 1, period = 60, text = "Records of ${local.pipeline_name} went to the bucket of failed_records and are not in OpenSearch. Correct the cause and send them again." } if local.to_collection || local.to_domain },
    { for key in ["buffer_full"] : key => { metric = "main.BlockingBuffer.bufferUsage.value", statistic = "Average", threshold = 80, period = 900, text = "The buffer of ${local.pipeline_name} is nearly full, and senders will be refused. Raise units.max, or look if OpenSearch is slow." } if var.definition == null && !var.persistent_buffer },
    { for key in ["failed_files"] : key => { metric = "main.s3.s3ObjectsFailed.count", statistic = "Sum", threshold = 1, period = 60, text = "${local.pipeline_name} could not read a file. Look if it still exists, at its format and at the rights of the role." } if local.from_s3 },
    { for key in ["refused_senders"] : key => { metric = "main.osis_sigv4_auth.httpAuthFailure.count", statistic = "Sum", threshold = 1, period = 60, text = "Requests to ${local.pipeline_name} have no valid signature. Give the sender producer_policy_json, and sign with the service name osis." } if local.from_http || local.from_otel },
  )

  alarm_keys = sort(keys(local.alarm_catalog))

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.text
      namespace           = "AWS/OSIS"
      metric_name         = alarm.metric
      dimensions          = { PipelineName = local.pipeline_name }
      statistic           = alarm.statistic
      period              = alarm.period
      evaluation_periods  = alarm.period == 900 ? 3 : 1
      datapoints_to_alarm = alarm.period == 900 ? 3 : 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
