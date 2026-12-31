locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags        = merge(var.tags, local.governance_tags)
  kms_key_arn = one(data.aws_kms_key.this[*].arn)
  partition   = data.aws_partition.current.partition

  canary_names = { for key in keys(var.canaries) : key => lower("${local.rendered_name}-${key}") }

  create_group = var.create_canary_group && length(var.canaries) > 0

  runtime_prefixes = {
    playwright = "syn-nodejs-playwright"
    puppeteer  = "syn-nodejs-puppeteer"
    selenium   = "syn-python-selenium"
    java       = "syn-java"
  }

  latest_runtimes = toset([for canary in values(var.canaries) : canary.runtime if contains(keys(local.runtime_prefixes), canary.runtime)])

  seconds_between_runs = {
    for key, canary in var.canaries : key => try(tonumber(regex("^rate\\(([0-9]+)", canary.schedule)[0]) * (strcontains(canary.schedule, "hour") ? 3600 : 60), 0)
  }

  timeouts = {
    for key, canary in var.canaries : key => coalesce(canary.timeout_in_seconds, local.seconds_between_runs[key] == 0 ? 300 : min(300, local.seconds_between_runs[key]))
  }

  group_memberships = merge([
    for name in var.canary_group_names : { for key in keys(var.canaries) : "${name}/${key}" => { group = name, canary = key } }
  ]...)

  results_bucket = coalesce(var.artifact_bucket, "none")

  role_statements = {
    for sid, statement in {
      WriteResults = {
        wanted    = true
        actions   = ["s3:PutObject", "s3:GetObject"]
        resources = ["arn:${local.partition}:s3:::${local.results_bucket}/${local.rendered_name}/*"]
        namespace = false
      }
      FindBucket = {
        wanted    = true
        actions   = ["s3:GetBucketLocation"]
        resources = ["arn:${local.partition}:s3:::${local.results_bucket}"]
        namespace = false
      }
      ListBuckets = {
        wanted    = true
        actions   = ["s3:ListAllMyBuckets"]
        resources = ["*"]
        namespace = false
      }
      WriteLogs = {
        wanted    = true
        actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        resources = distinct([for name in values(local.canary_names) : "arn:${local.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cwsyn-${substr(name, 0, 20)}*"])
        namespace = false
      }
      WriteMetrics = {
        wanted    = true
        actions   = ["cloudwatch:PutMetricData"]
        resources = ["*"]
        namespace = true
      }
      UseKey = {
        wanted    = var.encryption == "customer_key"
        actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
        resources = compact([local.kms_key_arn])
        namespace = false
      }
      WriteTraces = {
        wanted    = anytrue([for canary in values(var.canaries) : canary.tracing])
        actions   = ["xray:PutTraceSegments"]
        resources = ["*"]
        namespace = false
      }
      JoinVpc = {
        wanted    = anytrue([for canary in values(var.canaries) : canary.vpc != null])
        actions   = ["ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DeleteNetworkInterface"]
        resources = ["*"]
        namespace = false
      }
      } : sid => {
      actions   = statement.actions
      resources = statement.resources
      conditions = statement.namespace ? [
        { test = "StringEquals", variable = "cloudwatch:namespace", values = ["CloudWatchSynthetics"] },
      ] : []
    } if statement.wanted
  }

  canary_alarms = {
    for key, canary in var.canaries : "${key}_failing" => {
      description         = "Canary ${local.canary_names[key]} fails: less than ${lookup(var.alarms.thresholds, "${key}_failing", 90)}% of its runs succeed. Open the canary in CloudWatch Synthetics and look at the screenshot and the log of the last failed run."
      namespace           = "CloudWatchSynthetics"
      metric_name         = "SuccessPercent"
      dimensions          = { CanaryName = aws_synthetics_canary.this[key].name }
      statistic           = "Average"
      period              = startswith(canary.schedule, "cron") ? 3600 : max(300, local.seconds_between_runs[key])
      evaluation_periods  = local.seconds_between_runs[key] == 0 ? 1 : 2
      comparison_operator = "LessThanThreshold"
      threshold           = lookup(var.alarms.thresholds, "${key}_failing", 90)
      treat_missing_data  = local.seconds_between_runs[key] > 0 && canary.duration_in_seconds == 0 ? "breaching" : "notBreaching"

      warm_up_period_duration_in_minutes = local.seconds_between_runs[key] > 0 && canary.duration_in_seconds == 0 ? max(15, local.seconds_between_runs[key] / 30) : null
    } if var.alarms.create && canary.enabled && !contains(var.alarms.disabled, "${key}_failing")
  }

  slow_canary_alarms = {
    for key, canary in var.canaries : "${key}_duration" => {
      description         = "Canary ${local.canary_names[key]} is slow: its runs take ${lookup(var.alarms.thresholds, "${key}_duration", 0)} milliseconds or more. Open the canary in CloudWatch Synthetics and look which step takes long."
      namespace           = "CloudWatchSynthetics"
      metric_name         = "Duration"
      dimensions          = { CanaryName = aws_synthetics_canary.this[key].name }
      statistic           = "Average"
      period              = startswith(canary.schedule, "cron") ? 3600 : max(300, local.seconds_between_runs[key])
      evaluation_periods  = local.seconds_between_runs[key] == 0 ? 1 : 2
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = var.alarms.thresholds["${key}_duration"]
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && canary.enabled && !contains(var.alarms.disabled, "${key}_duration") && contains(keys(var.alarms.thresholds), "${key}_duration")
  }

  slow_page_alarms = {
    for key, monitor in var.app_monitors : "${key}_page_speed" => {
      description         = "Site ${aws_rum_app_monitor.this[key].name} is slow: for one of four visits the main content needs ${lookup(var.alarms.thresholds, "${key}_page_speed", 0)} milliseconds or more to appear. Look at the Performance tab of the app monitor."
      namespace           = "AWS/RUM"
      metric_name         = "WebVitalsLargestContentfulPaint"
      dimensions          = { application_name = aws_rum_app_monitor.this[key].name }
      extended_statistic  = "p75"
      period              = 900
      evaluation_periods  = 2
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = var.alarms.thresholds["${key}_page_speed"]
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, "${key}_page_speed") && contains(keys(var.alarms.thresholds), "${key}_page_speed") && contains(monitor.telemetries, "performance")
  }

  visitor_problems = {
    js_errors = {
      telemetry   = "errors"
      metric_name = "JsErrorCount"
      problem     = "JavaScript errors in the browsers of visitors. Look at the Errors tab of the app monitor and at the last release of the site."
    }
    http_5xx = {
      telemetry   = "http"
      metric_name = "Http5xxCount"
      problem     = "server errors (5xx) in requests from the browsers of visitors. Look at the HTTP requests of the app monitor and at the API that they call."
    }
  }

  visitor_alarms = merge([
    for key, monitor in var.app_monitors : {
      for alarm_key, alarm in local.visitor_problems : "${key}_${alarm_key}" => {
        description         = "Site ${aws_rum_app_monitor.this[key].name}: ${lookup(var.alarms.thresholds, "${key}_${alarm_key}", 10)} or more ${alarm.problem}"
        namespace           = "AWS/RUM"
        metric_name         = alarm.metric_name
        dimensions          = { application_name = aws_rum_app_monitor.this[key].name }
        statistic           = "Sum"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, "${key}_${alarm_key}", 10)
        treat_missing_data  = "notBreaching"
      } if var.alarms.create && !contains(var.alarms.disabled, "${key}_${alarm_key}") && contains(monitor.telemetries, alarm.telemetry)
    }
  ]...)

  alarms = merge(local.canary_alarms, local.slow_canary_alarms, local.visitor_alarms, local.slow_page_alarms)

  canary_alarm_keys  = flatten([for key in keys(var.canaries) : ["${key}_failing", "${key}_duration"]])
  visitor_alarm_keys = flatten([for key in keys(var.app_monitors) : ["${key}_js_errors", "${key}_http_5xx", "${key}_page_speed"]])
}
