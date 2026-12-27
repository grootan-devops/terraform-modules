locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  detector_name = "${local.rendered_name}-anomaly"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  retention_effective = var.log_group_class == "DELIVERY" ? null : var.retention_in_days

  log_group_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${var.log_group_name}"

  resource_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for key, producer in var.producers : {
        Sid       = "Producer${key}"
        Effect    = "Allow"
        Principal = { Service = producer.service }
        Action    = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource  = "${local.log_group_arn_prefix}:log-stream:*"
        Condition = merge(
          length(producer.source_accounts) > 0 ? { StringEquals = { "aws:SourceAccount" = producer.source_accounts } } : {},
          length(producer.source_arns) > 0 ? { ArnLike = { "aws:SourceArn" = producer.source_arns } } : {},
        )
      }
    ]
  })

  index_policy_json = jsonencode({
    FieldsV2 = {
      for field, settings in var.index_policy.fields : field => {
        type = settings.type
      }
    }
  })

  query_targets           = [for query in values(var.scheduled_queries) : query.s3 if query.s3 != null]
  query_role_arn          = var.scheduled_query_roles.query_role == null ? one(module.query_role[*].arn) : var.scheduled_query_roles.query_role.arn
  query_delivery_role_arn = var.scheduled_query_roles.delivery_role == null ? one(module.query_delivery_role[*].arn) : var.scheduled_query_roles.delivery_role.arn

  query_log_groups = distinct(concat([aws_cloudwatch_log_group.this.arn], flatten([for query in values(var.scheduled_queries) : query.more_log_group_arns])))
  query_log_keys   = concat(data.aws_kms_key.this[*].arn, flatten([for query in values(var.scheduled_queries) : query.more_kms_key_arns]))

  query_statements = concat(
    [
      {
        Sid      = "SearchLogs"
        Effect   = "Allow"
        Action   = ["logs:StartQuery", "logs:GetQueryResults"]
        Resource = flatten([for arn in local.query_log_groups : [arn, "${arn}:*"]])
      },
      {
        Sid      = "ActionsWithoutResource"
        Effect   = "Allow"
        Action   = ["logs:StopQuery", "logs:DescribeLogGroups"]
        Resource = "*"
      },
    ],
    [
      for keys in length(local.query_log_keys) > 0 ? [local.query_log_keys] : [] : {
        Sid      = "ReadEncryptedLogs"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:DescribeKey"]
        Resource = distinct(keys)
      }
    ],
  )

  query_delivery_statements = concat(
    [
      {
        Sid       = "WriteResults"
        Effect    = "Allow"
        Action    = ["s3:PutObject"]
        Resource  = distinct([for target in local.query_targets : "${target.bucket_arn}/${target.path}*"])
        Condition = { StringEquals = { "aws:ResourceAccount" = data.aws_caller_identity.current.account_id } }
      },
    ],
    [
      for target in local.query_targets : {
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey"]
        Resource = target.kms_key_arn
        Condition = {
          StringEquals = { "kms:ViaService" = "s3.${split(":", target.kms_key_arn)[3]}.${data.aws_partition.current.dns_suffix}" }
          StringLike   = { "kms:EncryptionContext:aws:s3:arn" = "${target.bucket_arn}*" }
        }
      } if target.kms_key_arn != null
    ],
  )

  possible_alarms = merge(
    {
      for key in keys(var.subscription_filters) : "${key}_delivery_errors" => {
        problem    = "Log lines of ${var.log_group_name} do not arrive at the destination of subscription ${key}. Check that the destination exists, and its role and KMS key."
        query      = "SELECT SUM(DeliveryErrors) FROM \"AWS/Logs\" WHERE LogGroupName = '${var.log_group_name}' AND FilterName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.subscription_filters) : "${key}_delivery_throttling" => {
        problem    = "The destination of subscription ${key} is too slow for the logs of ${var.log_group_name}. Give it more capacity. AWS tries again for 24 hours, then the lines are lost."
        query      = "SELECT SUM(DeliveryThrottling) FROM \"AWS/Logs\" WHERE LogGroupName = '${var.log_group_name}' AND FilterName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 3
        datapoints = 3
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.subscription_filters) : "${key}_forwarded_bytes" => {
        problem    = "Subscription ${key} of ${var.log_group_name} sends more in an hour than expected, and the destination costs money. Make the filter pattern narrower."
        query      = "SELECT SUM(ForwardedBytes) FROM \"AWS/Logs\" WHERE LogGroupName = '${var.log_group_name}' AND FilterName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 3600
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key, filter in var.metric_filters : "${key}_count" => {
        problem    = "Metric filter ${key} of ${var.log_group_name} counted too much in 5 minutes. Search the log group with the pattern of the filter."
        namespace  = coalesce(filter.metric_namespace, local.rendered_name)
        metric     = filter.metric_name
        dimensions = {}
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      } if try(length(filter.dimensions) == 0, false)
    },
    {
      for key in length(var.transformer) > 0 ? ["transformation_errors"] : [] : key => {
        problem    = "The transformer cannot read some log lines of ${var.log_group_name}. Compare its parser with a line of the log group."
        namespace  = "AWS/Logs"
        metric     = "TransformationErrors"
        dimensions = { LogGroupName = var.log_group_name }
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key in var.anomaly_detector.create ? ["anomalies"] : [] : key => {
        problem    = "The anomaly detector found unusual lines of high priority in ${var.log_group_name}. Open Log Anomalies in CloudWatch."
        namespace  = "AWS/Logs"
        metric     = "AnomalyCount"
        dimensions = { LogAnomalyDetector = local.detector_name, LogAnomalyPriority = "HIGH" }
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      incoming_bytes = {
        problem    = "${var.log_group_name} gets more bytes in an hour than expected, and AWS charges for each GB. Look for a debug setting or a loop."
        namespace  = "AWS/Logs"
        metric     = "IncomingBytes"
        dimensions = { LogGroupName = var.log_group_name }
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 3600
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
      emf_parsing_errors = {
        problem    = "${var.log_group_name} gets metrics inside log lines that CloudWatch cannot read, so these metrics are missing. Compare a line with the embedded metric format."
        namespace  = "AWS/Logs"
        metric     = "EMFParsingErrors"
        dimensions = { LogGroupName = var.log_group_name }
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
      emf_validation_errors = {
        problem    = "${var.log_group_name} gets metrics inside log lines with wrong names, units or too many dimensions, so these metrics are missing. Compare a line with the embedded metric format."
        namespace  = "AWS/Logs"
        metric     = "EMFValidationErrors"
        dimensions = { LogGroupName = var.log_group_name }
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
      incoming_events = {
        problem    = "${var.log_group_name} gets fewer log lines in an hour than expected. Check that the app runs and may write logs."
        namespace  = "AWS/Logs"
        metric     = "IncomingLogEvents"
        dimensions = { LogGroupName = var.log_group_name }
        operator   = "LessThanThreshold"
        threshold  = null
        period     = 3600
        periods    = 1
        datapoints = 1
        missing    = "breaching"
      }
    },
  )

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.datapoints
      treat_missing_data  = alarm.missing
      namespace           = lookup(alarm, "namespace", null)
      metric_name         = lookup(alarm, "metric", null)
      dimensions          = lookup(alarm, "dimensions", {})
      statistic           = contains(keys(alarm), "query") ? null : "Sum"
      period              = contains(keys(alarm), "query") ? null : alarm.period
      metric_queries      = { for id in contains(keys(alarm), "query") ? ["q1"] : [] : id => { expression = alarm.query, period = alarm.period, return_data = true } }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
