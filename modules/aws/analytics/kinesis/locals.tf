locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  actions = {
    describe = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:ListShards"]
    read     = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
    write    = ["kinesis:DescribeStreamSummary", "kinesis:ListShards", "kinesis:PutRecord", "kinesis:PutRecords"]
    consumer = ["kinesis:DescribeStreamConsumer", "kinesis:SubscribeToShard"]
  }

  access_actions = {
    read       = local.actions.read
    write      = local.actions.write
    read_write = distinct(concat(local.actions.read, local.actions.write))
  }

  shared_consumers = { for label, consumer in var.consumers : label => consumer if length(consumer.principal_arns) > 0 }

  stream_statements = concat(
    [for label, allow in var.allow : {
      Sid       = "Allow${replace(title(replace(label, "-", " ")), " ", "")}"
      Effect    = "Allow"
      Principal = { AWS = sort(allow.principal_arns) }
      Action    = local.access_actions[allow.access]
      Resource  = aws_kinesis_stream.this.arn
    }],
    [for label, consumer in local.shared_consumers : {
      Sid       = "Consumer${replace(title(replace(label, "-", " ")), " ", "")}"
      Effect    = "Allow"
      Principal = { AWS = sort(consumer.principal_arns) }
      Action    = local.actions.describe
      Resource  = aws_kinesis_stream.this.arn
    }],
  )

  principal_accounts = [for arn in concat(flatten(values(var.allow)[*].principal_arns), flatten(values(var.consumers)[*].principal_arns)) : split(":", arn)[4]]
  other_accounts     = setsubtract(local.principal_accounts, [data.aws_caller_identity.current.account_id])

  key_statements = {
    for use, action in { read = "kms:Decrypt", write = "kms:GenerateDataKey" } : use => [for key in data.aws_kms_key.this : {
      Sid       = "UseKey"
      Effect    = "Allow"
      Action    = [action]
      Resource  = [key.arn]
      Condition = { StringEquals = { "kms:EncryptionContext:aws:kinesis:arn" = aws_kinesis_stream.this.arn } }
    }]
  }

  producer_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{ Sid = "WriteStream", Effect = "Allow", Action = local.actions.write, Resource = [aws_kinesis_stream.this.arn] }],
      local.key_statements.write,
    )
  })

  reader_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{ Sid = "ReadStream", Effect = "Allow", Action = local.actions.read, Resource = [aws_kinesis_stream.this.arn] }],
      local.key_statements.read,
    )
  })

  consumer_policy_jsons = {
    for label, consumer in aws_kinesis_stream_consumer.this : label => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          { Sid = "LookAtStream", Effect = "Allow", Action = local.actions.describe, Resource = [aws_kinesis_stream.this.arn] },
          { Sid = "ReadAsConsumer", Effect = "Allow", Action = local.actions.consumer, Resource = [consumer.arn] },
        ],
        local.key_statements.read,
      )
    })
  }

  half_retention_ms = var.retention_hours * 60 * 60 * 1000 / 2
  shards            = coalesce(var.capacity.shards, 1)
  provisioned       = var.capacity.mode == "provisioned"

  stream_alarms = {
    iterator_age    = { on = true, metric = "GetRecords.IteratorAgeMilliseconds", statistic = "Maximum", low = false, threshold = local.half_retention_ms, factor = 1, text = "A reader of ${local.rendered_name} is late. Records are deleted after ${var.retention_hours} hours, also when nobody read them. Look at the errors of the reader, or raise retention_hours until it has caught up." }
    write_throttles = { on = true, metric = "WriteProvisionedThroughputExceeded", statistic = "Sum", low = false, threshold = 1, factor = 1, text = "${local.rendered_name} refuses records, because a shard is full. Spread the partition keys, let writers try again later, or add shards." }
    read_throttles  = { on = true, metric = "ReadProvisionedThroughputExceeded", statistic = "Sum", low = false, threshold = 1, factor = 1, text = "Readers of ${local.rendered_name} read too much or too often. Give one of them an entry in consumers, or add shards." }
    failed_records  = { on = true, metric = "PutRecords.FailedRecords", statistic = "Sum", low = false, threshold = 1, factor = 1, text = "${local.rendered_name} did not take some records because of an error in AWS. Look if the writers send FailedRecordCount again, and at the AWS Health Dashboard." }
    put_success     = { on = true, metric = "PutRecord.Success", statistic = "Average", low = true, threshold = 0.99, factor = 1, text = "Writes to ${local.rendered_name} fail. Look at the errors of the writers: rights, the KMS key or full shards." }
    get_success     = { on = true, metric = "GetRecords.Success", statistic = "Average", low = true, threshold = 0.99, factor = 1, text = "Reads from ${local.rendered_name} fail. Look at the errors of the readers: rights, the KMS key or an old iterator." }
    write_capacity  = { on = local.provisioned, metric = "IncomingBytes", statistic = "Sum", low = false, threshold = 80, factor = local.shards * 1048576 * 60, text = "Writers use most of the ${local.shards} shards of ${local.rendered_name}. Raise capacity.shards before records are refused, or change to on_demand." }
    read_capacity   = { on = local.provisioned, metric = "GetRecords.Bytes", statistic = "Sum", low = false, threshold = 80, factor = local.shards * 2097152 * 60, text = "Readers use most of the ${local.shards} shards of ${local.rendered_name}. Give one of them an entry in consumers, or raise capacity.shards." }
  }

  consumer_alarms = {
    for label in keys(var.consumers) : "${label}_behind" => { on = true, metric = "SubscribeToShardEvent.MillisBehindLatest", statistic = "Maximum", low = false, threshold = local.half_retention_ms, factor = 1, text = "The consumer ${label} of ${local.rendered_name} is late. Records are deleted after ${var.retention_hours} hours, also when nobody read them. Look at the errors of the reader." }
  }

  alarm_catalog = { for key, alarm in merge(local.stream_alarms, local.consumer_alarms) : key => alarm if alarm.on }
  alarm_keys    = keys(local.alarm_catalog)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.text
      namespace           = "AWS/Kinesis"
      metric_name         = alarm.metric
      dimensions          = merge({ StreamName = aws_kinesis_stream.this.name }, { for label in keys(var.consumers) : "ConsumerName" => aws_kinesis_stream_consumer.this[label].name if key == "${label}_behind" })
      statistic           = alarm.statistic
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      comparison_operator = alarm.low ? "LessThanThreshold" : "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold) * alarm.factor / (alarm.factor == 1 ? 1 : 100)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
