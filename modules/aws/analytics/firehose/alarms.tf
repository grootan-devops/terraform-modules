locals {
  metric_prefix = { s3 = "DeliveryToS3", iceberg = "DeliveryToIceberg", redshift = "DeliveryToRedshift", opensearch = "DeliveryToAmazonOpenSearchService", opensearch_serverless = "DeliveryToAmazonOpenSearchServerless", splunk = "DeliveryToSplunk", https = "DeliveryToHttpEndpoint" }[local.kind]

  alarm_catalog = {
    delivery_late       = { on = true, metric = "${local.metric_prefix}.DataFreshness", statistic = "Maximum", below = false, threshold = max(900, local.buffer.seconds + 600), text = "Records wait too long in ${local.stream_name}. Look at the destination, the rights of the role and the error log. After 24 hours records of apps are lost." }
    delivery_failed     = { on = local.kind != "iceberg", metric = "${local.metric_prefix}.Success", statistic = local.kind == "https" ? "Minimum" : "Average", below = true, threshold = 1, text = "Some deliveries of ${local.stream_name} fail. AWS tries again, then puts the records into errors/ of the bucket. Look at the destination, its secret and the rights of the role." }
    throttled           = { on = local.direct_put, metric = "ThrottledRecords", statistic = "Sum", below = false, threshold = 1, text = "Senders are faster than ${local.stream_name} may take. Let them try again and send in batches, or ask AWS for a higher quota." }
    key_problem         = { on = local.direct_put && var.encryption == "customer_key", metric = null, statistic = null, below = false, threshold = 1, text = "${local.stream_name} cannot use its KMS key: it is off, will be deleted or its policy refuses. Repair the key within 24 hours, or records are lost." }
    source_late         = { on = var.stream_source.kinesis != null, metric = "KinesisMillisBehindLatest", statistic = "Maximum", below = false, threshold = 900000, text = "${local.stream_name} is far behind the Kinesis stream. Look at failed deliveries and at the retention of the Kinesis stream." }
    lambda_failed       = { on = var.processing.lambda != null, metric = "ExecuteProcessing.Success", statistic = "Average", below = true, threshold = 1, text = "The function of ${local.stream_name} fails. Look at its log, its timeout and its concurrency." }
    conversion_failed   = { on = local.converts, metric = "FailedConversion.Records", statistic = "Sum", below = false, threshold = 1, text = "Records of ${local.stream_name} do not fit the Glue table. They are in errors/ of the bucket. Compare them with the columns." }
    too_many_partitions = { on = local.partitions, metric = "PartitionCountExceeded", statistic = "Maximum", below = false, threshold = 1, text = "${local.stream_name} has too many folders at once, and records go to errors/. Take a field with fewer values, or ask AWS for a higher quota." }
    opensearch_refused  = { on = startswith(local.kind, "opensearch"), metric = "${local.metric_prefix}.AuthFailure", statistic = "Maximum", below = false, threshold = 1, text = "OpenSearch refuses the role of ${local.stream_name}. Allow it in the access policy, and map it to a role of OpenSearch." }
  }

  alarm_keys  = [for key, alarm in local.alarm_catalog : key if alarm.on]
  key_metrics = ["KMSKeyAccessDenied", "KMSKeyDisabled", "KMSKeyInvalidState", "KMSKeyNotFound"]

  alarms = {
    for key in local.alarm_keys : key => {
      description         = local.alarm_catalog[key].text
      comparison_operator = local.alarm_catalog[key].below ? "LessThanThreshold" : "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_catalog[key].threshold)
      evaluation_periods  = key == "delivery_late" ? 3 : 1
      datapoints_to_alarm = key == "delivery_late" ? 3 : 1
      treat_missing_data  = "notBreaching"
      namespace           = key == "key_problem" ? null : "AWS/Firehose"
      metric_name         = local.alarm_catalog[key].metric
      statistic           = local.alarm_catalog[key].statistic
      period              = key == "key_problem" ? null : 300
      dimensions          = key == "key_problem" ? {} : { DeliveryStreamName = local.stream_name }

      metric_queries = key == "key_problem" ? merge(
        { total = { expression = "SUM(METRICS())", label = "KMS errors", return_data = true, namespace = null, metric_name = null, period = null, stat = null, dimensions = {} } },
        { for index, metric in local.key_metrics : "m${index}" => { expression = null, label = null, return_data = false, namespace = "AWS/Firehose", metric_name = metric, period = 300, stat = "Sum", dimensions = { DeliveryStreamName = local.stream_name } } },
      ) : {}
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}

module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-firehose"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}
