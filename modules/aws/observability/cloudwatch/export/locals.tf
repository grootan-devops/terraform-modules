locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  })

  stream_names = { for key in keys(var.metric_streams) : key => "${local.rendered_name}-${key}" }

  stream_statements = {
    for key, stream in var.metric_streams : key => merge(
      {
        PutRecords = {
          actions   = ["firehose:PutRecord", "firehose:PutRecordBatch"]
          resources = [stream.firehose_arn]
        }
      },
      { for sid, statement in {
        UseFirehoseKey = {
          actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
          resources = [stream.firehose_kms_key_arn]
          conditions = [
            { test = "StringEquals", variable = "kms:ViaService", values = ["firehose.${data.aws_region.current.region}.amazonaws.com"] },
          ]
        }
      } : sid => statement if stream.firehose_kms_key_arn != null },
    )
  }

  alarms = {
    for key in keys(var.metric_streams) : "${key}_publish_errors" => {
      description         = "Metrics of stream ${key} do not reach Firehose. Check that the Firehose stream exists and that its KMS key allows the role of the metric stream."
      namespace           = "AWS/CloudWatch/MetricStreams"
      metric_name         = "PublishErrorRate"
      dimensions          = { MetricStreamName = aws_cloudwatch_metric_stream.this[key].name }
      statistic           = "Average"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 2
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, "${key}_publish_errors", 0)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, "${key}_publish_errors")
  }

  alarm_keys = [for key in keys(var.metric_streams) : "${key}_publish_errors"]
}
