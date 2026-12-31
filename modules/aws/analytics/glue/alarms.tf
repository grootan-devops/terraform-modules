locals {
  alarm_kinds = {
    failed     = { metric = "glue.error.ALL", statistic = "Sum", threshold = 1, periods = 1, streaming = false, dimensions = { Type = "count", ObservabilityGroup = "error" }, text = "failed. Look at the log group .../error and at the run in Glue." }
    memory     = { metric = "glue.ALL.memory.heap.used.percentage", statistic = "Average", threshold = null, periods = 3, streaming = false, dimensions = { Type = "gauge", ObservabilityGroup = "resource_utilization" }, text = "is short of memory. Take a bigger worker_type, or more workers." }
    batch_time = { metric = "glue.driver.streaming.batchProcessingTimeInMs", statistic = "Average", threshold = null, periods = 3, streaming = true, dimensions = { Type = "count" }, text = "needs too long for one batch, so the data gets old. Take more workers." }
  }

  alarm_catalog = merge([for label, job in var.jobs : { for kind, alarm in local.alarm_kinds : "${label}_${kind}" => { label = label, kind = kind } if !alarm.streaming || job.type == "streaming" }]...)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = "The Glue job ${local.rendered_name}-${alarm.label} ${local.alarm_kinds[alarm.kind].text}"
      namespace           = "Glue"
      metric_name         = local.alarm_kinds[alarm.kind].metric
      dimensions          = merge({ JobName = "${local.rendered_name}-${alarm.label}", JobRunId = "ALL" }, local.alarm_kinds[alarm.kind].dimensions)
      statistic           = local.alarm_kinds[alarm.kind].statistic
      period              = 300
      evaluation_periods  = local.alarm_kinds[alarm.kind].periods
      datapoints_to_alarm = local.alarm_kinds[alarm.kind].periods
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_kinds[alarm.kind].threshold) / (alarm.kind == "memory" ? 100 : 1)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (local.alarm_kinds[alarm.kind].threshold != null || contains(keys(var.alarms.thresholds), key))
  }

  zero_etl_alarm_keys = { for key, source in local.zero_etl_sources : "${replace(key, "/", "_")}_failed" => key }

  zero_etl_alarms = {
    for key, source in local.zero_etl_alarm_keys : key => {
      description         = "The zero-ETL integration ${local.zero_etl_sources[source].name} could not copy. Look at the log group /aws-glue/zeroETL-integrations/logs/ and repair it within 7 days. After that AWS gives up, and the integration must be made again."
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      treat_missing_data  = "notBreaching"

      metric_queries = {
        failed = {
          expression  = "SELECT SUM(IngestionFailed) FROM \"AWS/Glue/ZeroETL\" WHERE integrationArn = '${split("|", aws_cloudcontrolapi_resource.zero_etl[source].id)[0]}'"
          label       = "Failed copies"
          period      = 300
          return_data = true
        }
      }
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }

  alarm_keys = concat(keys(local.alarm_catalog), keys(local.zero_etl_alarm_keys))

  job_states = { job_failed = "FAILED", job_timeout = "TIMEOUT", job_stopped = "STOPPED", job_succeeded = "SUCCEEDED" }

  late_jobs = [for label, job in var.jobs : label if job.late_after_minutes != null]

  alert_patterns = merge([for label, alert in var.alerts : {
    for kind, rule in {
      jobs = {
        on = length(var.jobs) > 0 && length(setintersection(alert.events, keys(local.job_states))) > 0
        pattern = {
          source        = ["aws.glue"]
          "detail-type" = ["Glue Job State Change"]
          detail        = { jobName = [for job in keys(var.jobs) : "${local.rendered_name}-${job}"], state = [for event, state in local.job_states : state if contains(alert.events, event)] }
        }
        paths    = { name = "$.detail.jobName", state = "$.detail.state", run = "$.detail.jobRunId", message = "$.detail.message" }
        template = "\"The Glue job <name> is <state>. Run <run>: <message>\""
      }
      late = {
        on = length(local.late_jobs) > 0 && contains(alert.events, "job_late")
        pattern = {
          source        = ["aws.glue"]
          "detail-type" = ["Glue Job Run Status"]
          detail        = { jobName = [for job in local.late_jobs : "${local.rendered_name}-${job}"], state = ["RUNNING"] }
        }
        paths    = { name = "$.detail.jobName", run = "$.detail.jobRunId" }
        template = "\"The Glue job <name> still runs, longer than expected. Run <run>\""
      }
      crawlers = {
        on = length(var.crawlers) > 0 && contains(alert.events, "crawler_failed")
        pattern = {
          source        = ["aws.glue"]
          "detail-type" = ["Glue Crawler State Change"]
          detail        = { crawlerName = [for crawler in keys(var.crawlers) : "${local.rendered_name}-${crawler}"], state = ["Failed"] }
        }
        paths    = { name = "$.detail.crawlerName", message = "$.detail.errorMessage" }
        template = "\"The Glue crawler <name> failed: <message>\""
      }
      quality-jobs = {
        on = length(var.jobs) > 0 && contains(alert.events, "quality_failed")
        pattern = {
          source        = ["aws.glue-dataquality"]
          "detail-type" = ["Data Quality Evaluation Results Available"]
          detail        = { state = ["FAILED"], context = { contextType = ["GLUE_JOB"], jobName = [for job in keys(var.jobs) : "${local.rendered_name}-${job}"] } }
        }
        paths    = { name = "$.detail.context.jobName", failed = "$.detail.rulesFailed", score = "$.detail.score" }
        template = "\"Data of the Glue job <name> broke <failed> quality rules. Score: <score>\""
      }
      quality-tables = {
        on = length(var.quality_rules) > 0 && contains(alert.events, "quality_failed")
        pattern = {
          source        = ["aws.glue-dataquality"]
          "detail-type" = ["Data Quality Evaluation Results Available"]
          detail        = { state = ["FAILED"], context = { contextType = ["GLUE_DATA_CATALOG"] }, rulesetNames = [for rules in keys(var.quality_rules) : "${local.rendered_name}-${rules}"] }
        }
        paths    = { database = "$.detail.context.databaseName", name = "$.detail.context.tableName", failed = "$.detail.rulesFailed" }
        template = "\"The table <database>.<name> broke <failed> quality rules.\""
      }
    } : "${label}-${kind}" => { label = label, pattern = jsonencode(rule.pattern), paths = rule.paths, template = rule.template } if rule.on
  }]...)
}

module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-glue"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = merge(local.alarms, local.zero_etl_alarms)
}

resource "aws_cloudwatch_event_rule" "alert" {
  for_each = local.alert_patterns

  name           = length("${local.rendered_name}-glue-${each.key}") <= 64 ? "${local.rendered_name}-glue-${each.key}" : "${substr("${local.rendered_name}-glue-${each.key}", 0, 58)}-${substr(md5("${local.rendered_name}-glue-${each.key}"), 0, 5)}"
  description    = "Events of the Glue jobs, crawlers and rules of ${local.rendered_name}."
  event_bus_name = "default"
  event_pattern  = each.value.pattern
  state          = var.alerts[each.value.label].enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-glue-${each.key}" })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = local.alert_patterns

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = var.alerts[each.value.label].sns_topic_arn

  input_transformer {
    input_paths    = each.value.paths
    input_template = each.value.template
  }
}
