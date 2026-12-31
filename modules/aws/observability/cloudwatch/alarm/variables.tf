variable "application" {
  description = "Application name. First part of every rendered name and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.application)) > 0
    error_message = "application is \"${var.application}\". Allowed: a non-empty string."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name of the alarm set, usually the calling service module's primary name. Alarm and mute rule names are <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "name is \"${var.name}\". Allowed: a non-empty string."
  }
}

variable "tags" {
  description = "Caller tags merged under the mandatory tags. At most 46, because the four mandatory tags take the rest of the 50-tag limit. Provider default_tags count against the same limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "sns_topic_arn" {
  description = "SNS topic ARN used as the default alarm and OK action of every alarm, also of the log and composite ones. Null creates alarms with no default actions."
  type        = string
  default     = null

  validation {
    condition     = var.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.sns_topic_arn))
    error_message = "sns_topic_arn is \"${coalesce(var.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }
}

variable "alarms" {
  description = "CloudWatch metric alarms keyed by stable alarm key. Each entry has exactly one mode: namespace and metric_name (simple), metric_queries (metric math, Metrics Insights or anomaly detection) or promql_query. Only description is always required. See the README for every field and its default."
  type = map(object({
    description                                             = string
    comparison_operator                                     = optional(string)
    threshold                                               = optional(number)
    threshold_metric_id                                     = optional(string)
    evaluation_periods                                      = optional(number)
    datapoints_to_alarm                                     = optional(number)
    namespace                                               = optional(string)
    metric_name                                             = optional(string)
    dimensions                                              = optional(map(string), {})
    statistic                                               = optional(string)
    extended_statistic                                      = optional(string)
    unit                                                    = optional(string)
    period                                                  = optional(number)
    treat_missing_data                                      = optional(string)
    evaluate_low_sample_count_percentiles                   = optional(string)
    actions_enabled                                         = optional(bool, true)
    alarm_actions                                           = optional(list(string))
    ok_actions                                              = optional(list(string))
    insufficient_data_actions                               = optional(list(string))
    promql_query                                            = optional(string)
    promql_pending_period                                   = optional(number)
    promql_recovery_period                                  = optional(number)
    evaluation_interval                                     = optional(number)
    wall_clock_window                                       = optional(bool, false)
    wall_clock_timezone                                     = optional(string)
    warm_up_period_duration_in_minutes                      = optional(number)
    warm_up_only_start_evaluating_after_warm_up_period_ends = optional(bool, false)
    metric_queries = optional(map(object({
      account_id  = optional(string)
      expression  = optional(string)
      label       = optional(string)
      return_data = optional(bool, false)
      period      = optional(number)
      metric_name = optional(string)
      namespace   = optional(string)
      dimensions  = optional(map(string), {})
      stat        = optional(string)
      unit        = optional(string)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alarms) : can(regex("^[a-z][a-z0-9_-]{0,127}$", key))])
    error_message = "alarms keys ${jsonencode([for key in keys(var.alarms) : key if !can(regex("^[a-z][a-z0-9_-]{0,127}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,127}$."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 255])
    error_message = "Rendered alarm names are too long: ${join(", ", [for key in keys(var.alarms) : "${key} (${length("${var.application}-${var.environment}-${var.name}-${key}")} characters)" if length("${var.application}-${var.environment}-${var.name}-${key}") > 255])}. Allowed: <application>-<environment>-<name>-<key> of at most 255 characters."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : length([
        for on in [alarm.namespace != null && alarm.metric_name != null, length(alarm.metric_queries) > 0, alarm.promql_query != null] : on if on
      ]) == 1
    ])
    error_message = "Alarms without exactly one mode: ${join(", ", [
      for key, alarm in var.alarms : "${key} (modes set: ${jsonencode([
        for mode, on in {
          simple         = alarm.namespace != null && alarm.metric_name != null
          metric_queries = length(alarm.metric_queries) > 0
          promql_query   = alarm.promql_query != null
        } : mode if on
      ])})"
      if length([for on in [alarm.namespace != null && alarm.metric_name != null, length(alarm.metric_queries) > 0, alarm.promql_query != null] : on if on]) != 1
    ])}. Allowed: exactly one of namespace and metric_name (simple), a non-empty metric_queries, or promql_query."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : length(alarm.metric_queries) == 0 ? true : alltrue([
        alarm.metric_name == null, alarm.namespace == null, alarm.period == null, alarm.statistic == null, alarm.extended_statistic == null, alarm.unit == null, length(alarm.dimensions) == 0,
      ])
    ])
    error_message = "Alarms that mix metric_queries with top-level metric fields: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${join(", ", [
        for field, value in {
          metric_name        = alarm.metric_name
          namespace          = alarm.namespace
          period             = alarm.period
          statistic          = alarm.statistic
          extended_statistic = alarm.extended_statistic
          unit               = alarm.unit
          dimensions         = length(alarm.dimensions) > 0 ? "set" : null
        } : field if value != null
      ])})"
      if length(alarm.metric_queries) > 0 && !alltrue([alarm.metric_name == null, alarm.namespace == null, alarm.period == null, alarm.statistic == null, alarm.extended_statistic == null, alarm.unit == null, length(alarm.dimensions) == 0])
    ])}. Allowed: metric_queries without metric_name, namespace, period, statistic, extended_statistic, unit or dimensions (set unit and dimensions on each query)."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : !(alarm.namespace != null && alarm.metric_name != null) ? true : (alarm.statistic == null) != (alarm.extended_statistic == null)
    ])
    error_message = "Simple-mode alarms must set exactly one of statistic or extended_statistic. Offending: ${join(", ", [
      for key, alarm in var.alarms : "${key} (statistic = ${coalesce(alarm.statistic, "null")}, extended_statistic = ${coalesce(alarm.extended_statistic, "null")})"
      if alarm.namespace != null && alarm.metric_name != null && (alarm.statistic == null) == (alarm.extended_statistic == null)
    ])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.statistic == null ? true : contains(["SampleCount", "Average", "Sum", "Minimum", "Maximum"], alarm.statistic)])
    error_message = "Invalid statistic: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.statistic})" if alarm.statistic == null ? false : !contains(["SampleCount", "Average", "Sum", "Minimum", "Maximum"], alarm.statistic)])}. Allowed: SampleCount, Average, Sum, Minimum, Maximum."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.extended_statistic == null ? true : can(regex("^((p|tm|tc|ts|wm)[0-9]+(\\.[0-9]+)?|IQM|(PR|TC|TM|TS|WM)\\(.+\\))$", alarm.extended_statistic))])
    error_message = "Invalid extended_statistic: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.extended_statistic})" if alarm.extended_statistic == null ? false : !can(regex("^((p|tm|tc|ts|wm)[0-9]+(\\.[0-9]+)?|IQM|(PR|TC|TM|TS|WM)\\(.+\\))$", alarm.extended_statistic))])}. Allowed: p, tm, tc, ts or wm followed by a number (for example p99.9, tm90), IQM, or PR(..), TC(..), TM(..), TS(..), WM(..)."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.description == null ? false : length(trimspace(alarm.description)) > 0 && length(alarm.description) <= 1024])
    error_message = "Invalid description: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.description == null ? "null" : "${length(alarm.description)} characters"})" if alarm.description == null ? true : length(trimspace(alarm.description)) == 0 || length(alarm.description) > 1024])}. Allowed: a non-empty description of at most 1024 characters that says what to do when the alarm fires."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.comparison_operator == null ? alarm.promql_query != null : contains([
        "GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold",
        "LessThanLowerOrGreaterThanUpperThreshold", "LessThanLowerThreshold", "GreaterThanUpperThreshold",
      ], alarm.comparison_operator)
    ])
    error_message = "Invalid comparison_operator: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${coalesce(alarm.comparison_operator, "null")})"
      if alarm.comparison_operator == null ? alarm.promql_query == null : !contains([
        "GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold",
        "LessThanLowerOrGreaterThanUpperThreshold", "LessThanLowerThreshold", "GreaterThanUpperThreshold",
      ], alarm.comparison_operator)
    ])}. Allowed on every non-PromQL alarm: GreaterThanOrEqualToThreshold, GreaterThanThreshold, LessThanThreshold, LessThanOrEqualToThreshold, LessThanLowerOrGreaterThanUpperThreshold, LessThanLowerThreshold, GreaterThanUpperThreshold."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.comparison_operator == null ? true : (
        contains(["LessThanLowerOrGreaterThanUpperThreshold", "LessThanLowerThreshold", "GreaterThanUpperThreshold"], alarm.comparison_operator)
        ? alarm.threshold_metric_id != null && alarm.threshold == null
        : true
      )
    ])
    error_message = "Anomaly detection operators need threshold_metric_id and no threshold. Offending: ${join(", ", [
      for key, alarm in var.alarms : "${key} (comparison_operator = ${alarm.comparison_operator}, threshold_metric_id = ${coalesce(alarm.threshold_metric_id, "null")}, threshold = ${alarm.threshold == null ? "null" : alarm.threshold})"
      if alarm.comparison_operator == null ? false : contains(["LessThanLowerOrGreaterThanUpperThreshold", "LessThanLowerThreshold", "GreaterThanUpperThreshold"], alarm.comparison_operator) && !(alarm.threshold_metric_id != null && alarm.threshold == null)
    ])}. Allowed: LessThanLowerOrGreaterThanUpperThreshold, LessThanLowerThreshold and GreaterThanUpperThreshold with threshold_metric_id set and threshold null."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.comparison_operator == null ? true : (
        contains(["GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold"], alarm.comparison_operator)
        ? alarm.threshold != null && alarm.threshold_metric_id == null
        : true
      )
    ])
    error_message = "Static threshold operators need threshold and no threshold_metric_id. Offending: ${join(", ", [
      for key, alarm in var.alarms : "${key} (comparison_operator = ${alarm.comparison_operator}, threshold = ${alarm.threshold == null ? "null" : alarm.threshold}, threshold_metric_id = ${coalesce(alarm.threshold_metric_id, "null")})"
      if alarm.comparison_operator == null ? false : contains(["GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold"], alarm.comparison_operator) && !(alarm.threshold != null && alarm.threshold_metric_id == null)
    ])}. Allowed: GreaterThanOrEqualToThreshold, GreaterThanThreshold, LessThanThreshold and LessThanOrEqualToThreshold with a numeric threshold and threshold_metric_id null."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.threshold_metric_id == null ? true : contains(keys(alarm.metric_queries), alarm.threshold_metric_id)])
    error_message = "threshold_metric_id must name a metric_queries key of the same alarm. Offending: ${join(", ", [for key, alarm in var.alarms : "${key} (threshold_metric_id = ${alarm.threshold_metric_id}, metric_queries keys = ${jsonencode(keys(alarm.metric_queries))})" if alarm.threshold_metric_id == null ? false : !contains(keys(alarm.metric_queries), alarm.threshold_metric_id)])}."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.promql_query != null ? true : (
        alarm.evaluation_periods == null ? false : alarm.evaluation_periods >= 1 && floor(alarm.evaluation_periods) == alarm.evaluation_periods
      )
    ])
    error_message = "Invalid evaluation_periods: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${alarm.evaluation_periods == null ? "null" : alarm.evaluation_periods})"
      if alarm.promql_query != null ? false : (alarm.evaluation_periods == null ? true : alarm.evaluation_periods < 1 || floor(alarm.evaluation_periods) != alarm.evaluation_periods)
    ])}. Allowed: a whole number >= 1, required on every non-PromQL alarm."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.datapoints_to_alarm == null ? true : (
        alarm.evaluation_periods == null ? false : (
          alarm.datapoints_to_alarm >= 1 && floor(alarm.datapoints_to_alarm) == alarm.datapoints_to_alarm && alarm.datapoints_to_alarm <= alarm.evaluation_periods
        )
      )
    ])
    error_message = "Invalid datapoints_to_alarm: ${join(", ", [
      for key, alarm in var.alarms : "${key} (datapoints_to_alarm = ${alarm.datapoints_to_alarm}, evaluation_periods = ${alarm.evaluation_periods == null ? "null" : alarm.evaluation_periods})"
      if alarm.datapoints_to_alarm == null ? false : (
        alarm.evaluation_periods == null ? true : !(alarm.datapoints_to_alarm >= 1 && floor(alarm.datapoints_to_alarm) == alarm.datapoints_to_alarm && alarm.datapoints_to_alarm <= alarm.evaluation_periods)
      )
    ])}. Allowed: a whole number from 1 to evaluation_periods (M out of N)."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.period == null ? !(alarm.namespace != null && alarm.metric_name != null) : (
        contains([10, 20, 30], alarm.period) || (alarm.period >= 60 && alarm.period % 60 == 0)
      )
    ])
    error_message = "Invalid period: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${alarm.period == null ? "null" : alarm.period})"
      if alarm.period == null ? (alarm.namespace != null && alarm.metric_name != null) : !(contains([10, 20, 30], alarm.period) || (alarm.period >= 60 && alarm.period % 60 == 0))
    ])}. Allowed: 10, 20, 30 or a multiple of 60; required in simple mode."
  }

  validation {
    condition = alltrue(flatten([
      for alarm in values(var.alarms) : [
        for period in [length(alarm.metric_queries) > 0 ? max(concat([0], [for query in values(alarm.metric_queries) : query.period if query.period != null])...) : coalesce(alarm.period, 0)] :
        period == 0 || alarm.evaluation_periods == null ? true : (
          period * alarm.evaluation_periods <= 604800 && (period >= 3600 || period * alarm.evaluation_periods <= 86400)
        )
      ]
    ]))
    error_message = "period times evaluation_periods is too long: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for period in [length(alarm.metric_queries) > 0 ? max(concat([0], [for query in values(alarm.metric_queries) : query.period if query.period != null])...) : coalesce(alarm.period, 0)] :
        "${key} (period = ${period}, evaluation_periods = ${alarm.evaluation_periods}, product = ${period * alarm.evaluation_periods})"
        if period == 0 || alarm.evaluation_periods == null ? false : !(period * alarm.evaluation_periods <= 604800 && (period >= 3600 || period * alarm.evaluation_periods <= 86400))
      ]
    ]))}. Allowed: at most 604800 seconds (7 days), and at most 86400 seconds (1 day) when the period is under 3600. With metric_queries the largest query period is used."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.treat_missing_data == null ? true : contains(["missing", "ignore", "breaching", "notBreaching"], alarm.treat_missing_data)])
    error_message = "Invalid treat_missing_data: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.treat_missing_data})" if alarm.treat_missing_data == null ? false : !contains(["missing", "ignore", "breaching", "notBreaching"], alarm.treat_missing_data)])}. Allowed: missing, ignore, breaching, notBreaching."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.promql_query == null ? true : alarm.treat_missing_data == null])
    error_message = "treat_missing_data is set on PromQL alarms: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.treat_missing_data})" if alarm.promql_query != null && alarm.treat_missing_data != null])}. Allowed: null when promql_query is set."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.evaluate_low_sample_count_percentiles == null ? true : (
        contains(["evaluate", "ignore"], alarm.evaluate_low_sample_count_percentiles) && alarm.extended_statistic != null
      )
    ])
    error_message = "Invalid evaluate_low_sample_count_percentiles: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${alarm.evaluate_low_sample_count_percentiles}, extended_statistic = ${coalesce(alarm.extended_statistic, "null")})"
      if alarm.evaluate_low_sample_count_percentiles == null ? false : !(contains(["evaluate", "ignore"], alarm.evaluate_low_sample_count_percentiles) && alarm.extended_statistic != null)
    ])}. Allowed: evaluate or ignore, only with extended_statistic."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for unit in concat([alarm.unit], [for query in values(alarm.metric_queries) : query.unit]) : unit == null ? true : contains([
          "Seconds", "Microseconds", "Milliseconds", "Bytes", "Kilobytes", "Megabytes", "Gigabytes", "Terabytes",
          "Bits", "Kilobits", "Megabits", "Gigabits", "Terabits", "Percent", "Count",
          "Bytes/Second", "Kilobytes/Second", "Megabytes/Second", "Gigabytes/Second", "Terabytes/Second",
          "Bits/Second", "Kilobits/Second", "Megabits/Second", "Gigabits/Second", "Terabits/Second", "Count/Second", "None",
        ], unit)
      ])
    ])
    error_message = "Invalid unit (alarm or metric query): ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for unit in concat([alarm.unit], [for query in values(alarm.metric_queries) : query.unit]) : "${key} (${unit})"
        if unit == null ? false : !contains([
          "Seconds", "Microseconds", "Milliseconds", "Bytes", "Kilobytes", "Megabytes", "Gigabytes", "Terabytes",
          "Bits", "Kilobits", "Megabits", "Gigabits", "Terabits", "Percent", "Count",
          "Bytes/Second", "Kilobytes/Second", "Megabytes/Second", "Gigabytes/Second", "Terabytes/Second",
          "Bits/Second", "Kilobits/Second", "Megabits/Second", "Gigabits/Second", "Terabits/Second", "Count/Second", "None",
        ], unit)
      ]
    ]))}. Allowed: Seconds, Microseconds, Milliseconds, Bytes, Kilobytes, Megabytes, Gigabytes, Terabytes, Bits, Kilobits, Megabits, Gigabits, Terabits, Percent, Count, Bytes/Second, Kilobytes/Second, Megabytes/Second, Gigabytes/Second, Terabytes/Second, Bits/Second, Kilobits/Second, Megabits/Second, Gigabits/Second, Terabits/Second, Count/Second, None."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : length(alarm.dimensions) <= 30 && alltrue([for query in values(alarm.metric_queries) : length(query.dimensions) <= 30])
    ])
    error_message = "Too many dimensions: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${max(concat([length(alarm.dimensions)], [for query in values(alarm.metric_queries) : length(query.dimensions)])...)})"
      if !(length(alarm.dimensions) <= 30 && alltrue([for query in values(alarm.metric_queries) : length(query.dimensions) <= 30]))
    ])}. Allowed: at most 30 dimensions per alarm or metric query."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for namespace in concat([alarm.namespace], [for query in values(alarm.metric_queries) : query.namespace]) : namespace == null ? true : (
          length(namespace) >= 1 && length(namespace) <= 255 && !startswith(namespace, ":")
        )
      ])
    ])
    error_message = "Invalid namespace (alarm or metric query): ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for namespace in concat([alarm.namespace], [for query in values(alarm.metric_queries) : query.namespace]) : "${key} (\"${namespace}\")"
        if namespace == null ? false : !(length(namespace) >= 1 && length(namespace) <= 255 && !startswith(namespace, ":"))
      ]
    ]))}. Allowed: 1 to 255 characters, not starting with \":\"."
  }

  validation {
    condition = alltrue(flatten([
      for alarm in values(var.alarms) : [
        for queries in [values(alarm.metric_queries)] : length([for query in queries : query if query.metric_name != null]) <= 10 && length([for query in queries : query if query.expression != null]) <= 10
      ]
    ]))
    error_message = "Too many metric_queries: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for queries in [values(alarm.metric_queries)] : "${key} (${length([for query in queries : query if query.metric_name != null])} with metric_name, ${length([for query in queries : query if query.expression != null])} with expression)"
        if length([for query in queries : query if query.metric_name != null]) > 10 || length([for query in queries : query if query.expression != null]) > 10
      ]
    ]))}. Allowed per alarm: at most 10 with metric_name and at most 10 with expression. For more metrics use one expression with SELECT."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alltrue([for id in keys(alarm.metric_queries) : can(regex("^[a-z][A-Za-z0-9_]{0,254}$", id))])])
    error_message = "Invalid metric_queries keys: ${join(", ", flatten([for key, alarm in var.alarms : [for id in keys(alarm.metric_queries) : "${key}.${id}" if !can(regex("^[a-z][A-Za-z0-9_]{0,254}$", id))]]))}. Allowed: ^[a-z][A-Za-z0-9_]{0,254}$ (first character a lowercase letter)."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alltrue([for query in values(alarm.metric_queries) : (query.metric_name == null) != (query.expression == null)])])
    error_message = "Metric queries must set exactly one of metric_name or expression. Offending: ${join(", ", flatten([for key, alarm in var.alarms : [for id, query in alarm.metric_queries : "${key}.${id} (${query.metric_name == null ? "neither metric_name nor expression is set" : "both metric_name and expression are set"})" if(query.metric_name == null) == (query.expression == null)]]))}."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for query in values(alarm.metric_queries) : query.metric_name == null ? true : query.namespace != null && query.stat != null && query.period != null
      ])
    ])
    error_message = "Metric queries with metric_name need namespace, stat and period. Offending: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for id, query in alarm.metric_queries : "${key}.${id} (missing: ${join(", ", [for field, value in { namespace = query.namespace, stat = query.stat, period = query.period } : field if value == null])})"
        if query.metric_name == null ? false : !(query.namespace != null && query.stat != null && query.period != null)
      ]
    ]))}."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for query in values(alarm.metric_queries) : query.stat == null ? true : contains(["SampleCount", "Average", "Sum", "Minimum", "Maximum"], query.stat) || can(regex("^((p|tm|tc|ts|wm)[0-9]+(\\.[0-9]+)?|IQM|(PR|TC|TM|TS|WM)\\(.+\\))$", query.stat))
      ])
    ])
    error_message = "Invalid metric query stat: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for id, query in alarm.metric_queries : "${key}.${id} (${query.stat})"
        if query.stat == null ? false : !(contains(["SampleCount", "Average", "Sum", "Minimum", "Maximum"], query.stat) || can(regex("^((p|tm|tc|ts|wm)[0-9]+(\\.[0-9]+)?|IQM|(PR|TC|TM|TS|WM)\\(.+\\))$", query.stat)))
      ]
    ]))}. Allowed: SampleCount, Average, Sum, Minimum, Maximum, or an extended statistic (p, tm, tc, ts or wm followed by a number, IQM, PR(..), TC(..), TM(..), TS(..), WM(..))."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alltrue([for query in values(alarm.metric_queries) : query.account_id == null ? true : can(regex("^[0-9]{12}$", query.account_id))])])
    error_message = "Invalid metric query account_id: ${join(", ", flatten([for key, alarm in var.alarms : [for id, query in alarm.metric_queries : "${key}.${id} (${query.account_id})" if query.account_id == null ? false : !can(regex("^[0-9]{12}$", query.account_id))]]))}. Allowed: a 12-digit AWS account ID."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for query in values(alarm.metric_queries) : query.period == null ? true : contains([1, 5, 10, 20, 30], query.period) || (query.period >= 60 && query.period % 60 == 0)
      ])
    ])
    error_message = "Invalid metric query period: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for id, query in alarm.metric_queries : "${key}.${id} (${query.period})"
        if query.period == null ? false : !(contains([1, 5, 10, 20, 30], query.period) || (query.period >= 60 && query.period % 60 == 0))
      ]
    ]))}. Allowed: 1, 5, 10, 20, 30 or a multiple of 60."
  }

  validation {
    condition = alltrue(flatten([
      for alarm in values(var.alarms) : [
        for results in [length([for query in values(alarm.metric_queries) : query if query.return_data])] : length(alarm.metric_queries) == 0 ? true : alarm.threshold_metric_id == null ? results == 1 : results >= 1
      ]
    ]))
    error_message = "Wrong number of metric_queries with return_data = true: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for results in [length([for query in values(alarm.metric_queries) : query if query.return_data])] : "${key} (${results})"
        if length(alarm.metric_queries) == 0 ? false : alarm.threshold_metric_id == null ? results != 1 : results < 1
      ]
    ]))}. Allowed: exactly one, the result that the alarm watches. With threshold_metric_id the metric and its band both have it."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.promql_query == null ? true : (
        alarm.evaluation_interval == null ? false : (contains([10, 20, 30], alarm.evaluation_interval) || alarm.evaluation_interval % 60 == 0) && alarm.evaluation_interval >= 10 && alarm.evaluation_interval <= 3600
      )
    ])
    error_message = "Invalid evaluation_interval on PromQL alarms: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${alarm.evaluation_interval == null ? "null" : alarm.evaluation_interval})"
      if alarm.promql_query == null ? false : (
        alarm.evaluation_interval == null ? true : !((contains([10, 20, 30], alarm.evaluation_interval) || alarm.evaluation_interval % 60 == 0) && alarm.evaluation_interval >= 10 && alarm.evaluation_interval <= 3600)
      )
    ])}. Allowed: required with promql_query; 10, 20, 30 or a multiple of 60, from 10 to 3600."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for value in [alarm.promql_pending_period, alarm.promql_recovery_period] : value == null ? true : value >= 0 && value <= 86400 && floor(value) == value
      ])
    ])
    error_message = "Invalid promql_pending_period or promql_recovery_period: ${join(", ", [
      for key, alarm in var.alarms : "${key} (pending = ${alarm.promql_pending_period == null ? "null" : alarm.promql_pending_period}, recovery = ${alarm.promql_recovery_period == null ? "null" : alarm.promql_recovery_period})"
      if !alltrue([for value in [alarm.promql_pending_period, alarm.promql_recovery_period] : value == null ? true : value >= 0 && value <= 86400 && floor(value) == value])
    ])}. Allowed: whole seconds from 0 to 86400."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.promql_query == null ? true : length([
        for field, value in {
          comparison_operator                   = alarm.comparison_operator
          threshold                             = alarm.threshold
          threshold_metric_id                   = alarm.threshold_metric_id
          evaluation_periods                    = alarm.evaluation_periods
          datapoints_to_alarm                   = alarm.datapoints_to_alarm
          namespace                             = alarm.namespace
          metric_name                           = alarm.metric_name
          dimensions                            = length(alarm.dimensions) > 0 ? "set" : null
          statistic                             = alarm.statistic
          extended_statistic                    = alarm.extended_statistic
          unit                                  = alarm.unit
          period                                = alarm.period
          evaluate_low_sample_count_percentiles = alarm.evaluate_low_sample_count_percentiles
        } : field if value != null
      ]) == 0
    ])
    error_message = "PromQL alarms set metric-alarm fields: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${join(", ", [
        for field, value in {
          comparison_operator                   = alarm.comparison_operator
          threshold                             = alarm.threshold
          threshold_metric_id                   = alarm.threshold_metric_id
          evaluation_periods                    = alarm.evaluation_periods
          datapoints_to_alarm                   = alarm.datapoints_to_alarm
          namespace                             = alarm.namespace
          metric_name                           = alarm.metric_name
          dimensions                            = length(alarm.dimensions) > 0 ? "set" : null
          statistic                             = alarm.statistic
          extended_statistic                    = alarm.extended_statistic
          unit                                  = alarm.unit
          period                                = alarm.period
          evaluate_low_sample_count_percentiles = alarm.evaluate_low_sample_count_percentiles
        } : field if value != null
      ])})"
      if alarm.promql_query != null && anytrue([
        alarm.comparison_operator != null, alarm.threshold != null, alarm.threshold_metric_id != null, alarm.evaluation_periods != null,
        alarm.datapoints_to_alarm != null, alarm.namespace != null, alarm.metric_name != null, length(alarm.dimensions) > 0,
        alarm.statistic != null, alarm.extended_statistic != null, alarm.unit != null, alarm.period != null,
        alarm.evaluate_low_sample_count_percentiles != null,
      ])
    ])}. Allowed with promql_query: description, actions, actions_enabled, evaluation_interval, promql_pending_period, promql_recovery_period and warm-up fields."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.promql_query == null ? true : !alarm.wall_clock_window])
    error_message = "wall_clock_window is set on PromQL alarms: ${join(", ", [for key, alarm in var.alarms : key if alarm.promql_query != null && alarm.wall_clock_window])}. Allowed: wall_clock_window = false when promql_query is set."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.promql_query != null ? true : (
        alarm.evaluation_interval == null && alarm.promql_pending_period == null && alarm.promql_recovery_period == null
      )
    ])
    error_message = "PromQL-only fields on non-PromQL alarms: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${join(", ", [
        for field, value in {
          evaluation_interval    = alarm.evaluation_interval
          promql_pending_period  = alarm.promql_pending_period
          promql_recovery_period = alarm.promql_recovery_period
        } : field if value != null
      ])})"
      if alarm.promql_query == null && !(alarm.evaluation_interval == null && alarm.promql_pending_period == null && alarm.promql_recovery_period == null)
    ])}. Allowed: evaluation_interval, promql_pending_period and promql_recovery_period only with promql_query."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : !alarm.wall_clock_window ? true : (
        length(alarm.metric_queries) > 0
        ? length([for query in values(alarm.metric_queries) : query.period if query.period != null]) > 0 && alltrue([
          for query in values(alarm.metric_queries) : query.period == null ? true : contains([60, 300, 3600, 86400, 604800], query.period)
        ])
        : (alarm.period == null ? alarm.promql_query != null : contains([60, 300, 3600, 86400, 604800], alarm.period))
      )
    ])
    error_message = "wall_clock_window needs a supported period: ${join(", ", [
      for key, alarm in var.alarms : "${key} (periods = ${jsonencode(length(alarm.metric_queries) > 0 ? [for query in values(alarm.metric_queries) : query.period] : [alarm.period])})"
      if alarm.wall_clock_window && !(
        length(alarm.metric_queries) > 0
        ? length([for query in values(alarm.metric_queries) : query.period if query.period != null]) > 0 && alltrue([
          for query in values(alarm.metric_queries) : query.period == null ? true : contains([60, 300, 3600, 86400, 604800], query.period)
        ])
        : (alarm.period == null ? alarm.promql_query != null : contains([60, 300, 3600, 86400, 604800], alarm.period))
      )
    ])}. Allowed: period of 60, 300, 3600, 86400 or 604800; with metric_queries, at least one query sets a period and every query period that is set is one of these."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.wall_clock_timezone == null ? true : alarm.wall_clock_window && length(trimspace(alarm.wall_clock_timezone)) > 0 && length(alarm.wall_clock_timezone) <= 50])
    error_message = "Invalid wall_clock_timezone: ${join(", ", [for key, alarm in var.alarms : "${key} (\"${alarm.wall_clock_timezone}\", wall_clock_window = ${alarm.wall_clock_window})" if alarm.wall_clock_timezone == null ? false : !(alarm.wall_clock_window && length(trimspace(alarm.wall_clock_timezone)) > 0 && length(alarm.wall_clock_timezone) <= 50)])}. Allowed: a time zone of 1 to 50 characters, only with wall_clock_window = true."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.warm_up_period_duration_in_minutes == null ? true : (
        alarm.warm_up_period_duration_in_minutes >= 1 && alarm.warm_up_period_duration_in_minutes <= 2880 && floor(alarm.warm_up_period_duration_in_minutes) == alarm.warm_up_period_duration_in_minutes
      )
    ])
    error_message = "Invalid warm_up_period_duration_in_minutes: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${alarm.warm_up_period_duration_in_minutes})"
      if alarm.warm_up_period_duration_in_minutes == null ? false : !(alarm.warm_up_period_duration_in_minutes >= 1 && alarm.warm_up_period_duration_in_minutes <= 2880 && floor(alarm.warm_up_period_duration_in_minutes) == alarm.warm_up_period_duration_in_minutes)
    ])}. Allowed: whole minutes from 1 to 2880."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.warm_up_only_start_evaluating_after_warm_up_period_ends ? alarm.warm_up_period_duration_in_minutes != null : true])
    error_message = "warm_up_only_start_evaluating_after_warm_up_period_ends = true without warm_up_period_duration_in_minutes: ${join(", ", [for key, alarm in var.alarms : key if alarm.warm_up_only_start_evaluating_after_warm_up_period_ends && alarm.warm_up_period_duration_in_minutes == null])}. Allowed: the flag only with a warm-up duration."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? true : length(actions) <= 5
      ])
    ])
    error_message = "Too many actions: ${join(", ", [
      for key, alarm in var.alarms : "${key} (alarm_actions = ${alarm.alarm_actions == null ? 0 : length(alarm.alarm_actions)}, ok_actions = ${alarm.ok_actions == null ? 0 : length(alarm.ok_actions)}, insufficient_data_actions = ${alarm.insufficient_data_actions == null ? 0 : length(alarm.insufficient_data_actions)})"
      if !alltrue([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? true : length(actions) <= 5])
    ])}. Allowed: at most 5 ARNs per action list."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for arn in flatten([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) :
        can(regex("^arn:aws[a-z-]*:(sns|lambda|autoscaling|automate|swf|ssm|ssm-incidents|aiops):", arn))
      ])
    ])
    error_message = "Invalid action ARNs: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for arn in flatten([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) : "${key} (${coalesce(arn, "null")})"
        if !can(regex("^arn:aws[a-z-]*:(sns|lambda|autoscaling|automate|swf|ssm|ssm-incidents|aiops):", arn))
      ]
    ]))}. Allowed: ARNs of the services sns, lambda, autoscaling, automate (EC2 actions), swf, ssm, ssm-incidents or aiops (aiops only in alarm_actions)."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.threshold_metric_id == null ? true : !anytrue([
        for arn in flatten([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) :
        can(regex("^arn:aws[a-z-]*:autoscaling:", arn))
      ])
    ])
    error_message = "Anomaly detection alarms cannot use Auto Scaling actions: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for arn in flatten([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) :
        "${key} (threshold_metric_id = ${alarm.threshold_metric_id}, action = ${arn})"
        if alarm.threshold_metric_id != null && can(regex("^arn:aws[a-z-]*:autoscaling:", arn))
      ]
    ]))}. Allowed: no autoscaling action ARN when threshold_metric_id is set."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : !anytrue([
        for arn in flatten([for actions in [alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) :
        can(regex("^arn:aws[a-z-]*:aiops:", arn))
      ])
    ])
    error_message = "aiops actions are set outside alarm_actions: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for field, actions in {
          ok_actions                = alarm.ok_actions
          insufficient_data_actions = alarm.insufficient_data_actions
        } : [for arn in(actions == null ? [] : actions) : "${key}.${field} (${arn})" if can(regex("^arn:aws[a-z-]*:aiops:", arn))]
      ]
    ]))}. Allowed: aiops ARNs only in alarm_actions."
  }
}

variable "log_alarms" {
  description = "Alarms on a search in logs, by key. AWS runs query on log_group_arns every run_every_minutes, makes a number with aggregation, and compares it with threshold. Each run costs by the data that it reads. kms_key_arns are the keys of encrypted log groups. See the README for every field and its default."
  type = map(object({
    description                                             = string
    log_group_arns                                          = list(string)
    kms_key_arns                                            = optional(list(string), [])
    query                                                   = string
    aggregation                                             = optional(string, "count(*)")
    run_every_minutes                                       = optional(number, 5)
    window_minutes                                          = optional(number)
    delay_seconds                                           = optional(number, 120)
    comparison_operator                                     = string
    threshold                                               = number
    evaluation_periods                                      = optional(number, 1)
    datapoints_to_alarm                                     = optional(number)
    treat_missing_data                                      = optional(string, "missing")
    actions_enabled                                         = optional(bool, true)
    alarm_actions                                           = optional(list(string))
    ok_actions                                              = optional(list(string))
    insufficient_data_actions                               = optional(list(string))
    log_lines                                               = optional(number, 0)
    warm_up_period_duration_in_minutes                      = optional(number)
    warm_up_only_start_evaluating_after_warm_up_period_ends = optional(bool, false)
    tags_in_messages = optional(object({
      only   = optional(set(string), [])
      except = optional(set(string), [])
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.log_alarms) : can(regex("^[a-z][a-z0-9_-]{0,127}$", key))])
    error_message = "log_alarms keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 128. Invalid keys: ${join(", ", [for key in keys(var.log_alarms) : key if !can(regex("^[a-z][a-z0-9_-]{0,127}$", key))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm != null])
    error_message = "log_alarms entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, alarm in var.log_alarms : key if alarm == null])}."
  }

  validation {
    condition     = length(setintersection(keys(var.log_alarms), keys(var.alarms))) == 0
    error_message = "log_alarms and alarms must not use the same key, because the names of the alarms would be the same. Used twice: ${join(", ", setintersection(keys(var.log_alarms), keys(var.alarms)))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.log_alarms) : length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 <= 255])
    error_message = "log_alarms names <application>-<environment>-<name>-<key> must be at most 255 characters."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(length(trimspace(alarm.description)) > 0 && length(alarm.description) <= 1024, false)])
    error_message = "log_alarms[*].description must be 1 to 1,024 characters that say what to do when the alarm fires. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(length(trimspace(alarm.description)) > 0 && length(alarm.description) <= 1024, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(length(alarm.log_group_arns) >= 1 && length(alarm.log_group_arns) <= 50 && alltrue([for arn in alarm.log_group_arns : can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:log-group:[A-Za-z0-9_./#-]{1,512}$", arn))]), false)])
    error_message = "log_alarms[*].log_group_arns needs 1 to 50 ARNs of log groups, without :* at the end. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(length(alarm.log_group_arns) >= 1 && length(alarm.log_group_arns) <= 50 && alltrue([for arn in alarm.log_group_arns : can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:log-group:[A-Za-z0-9_./#-]{1,512}$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alltrue([for arn in alarm.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", arn))]), false)])
    error_message = "log_alarms[*].kms_key_arns must be ARNs of KMS keys, not aliases. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alltrue([for arn in alarm.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(length(trimspace(alarm.query)) > 0 && length(alarm.query) <= 10000, false)])
    error_message = "log_alarms[*].query must be 1 to 10,000 characters. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(length(trimspace(alarm.query)) > 0 && length(alarm.query) <= 10000, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(length(alarm.aggregation) <= 2048 && can(regex("^(?i:(count\\(\\*\\)|(count|avg|sum|min|max)\\([^()|]+\\))(\\s+by\\s+[^|()]+)?(\\s*\\|\\s*sort\\s+(asc|desc))?)$", alarm.aggregation)), false)])
    error_message = "log_alarms[*].aggregation must be one of count(*), count(field), avg(field), sum(field), min(field) or max(field), then if you like by and fields without bin(), and | sort asc or | sort desc, at most 2,048 characters. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(length(alarm.aggregation) <= 2048 && can(regex("^(?i:(count\\(\\*\\)|(count|avg|sum|min|max)\\([^()|]+\\))(\\s+by\\s+[^|()]+)?(\\s*\\|\\s*sort\\s+(asc|desc))?)$", alarm.aggregation)), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(length(split(",", alarm.aggregation)) <= 5, false)])
    error_message = "log_alarms[*].aggregation may group by at most 5 fields. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(length(split(",", alarm.aggregation)) <= 5, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.run_every_minutes >= 1 && alarm.run_every_minutes <= 43200 && floor(alarm.run_every_minutes) == alarm.run_every_minutes, false)])
    error_message = "log_alarms[*].run_every_minutes must be a whole number from 1 to 43200 (30 days, as far as a search looks back). Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.run_every_minutes >= 1 && alarm.run_every_minutes <= 43200 && floor(alarm.run_every_minutes) == alarm.run_every_minutes, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try((alarm.window_minutes == null ? true : alarm.window_minutes >= 1 && floor(alarm.window_minutes) == alarm.window_minutes) && alarm.delay_seconds >= 0 && floor(alarm.delay_seconds) == alarm.delay_seconds && coalesce(alarm.window_minutes, alarm.run_every_minutes) * 60 + alarm.delay_seconds <= 2592000, false)])
    error_message = "log_alarms[*].window_minutes must be a whole number from 1, delay_seconds one from 0, and both together at most 30 days (2,592,000 seconds). Without window_minutes the window is run_every_minutes. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try((alarm.window_minutes == null ? true : alarm.window_minutes >= 1 && floor(alarm.window_minutes) == alarm.window_minutes) && alarm.delay_seconds >= 0 && floor(alarm.delay_seconds) == alarm.delay_seconds && coalesce(alarm.window_minutes, alarm.run_every_minutes) * 60 + alarm.delay_seconds <= 2592000, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(contains(["GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold"], alarm.comparison_operator), false)])
    error_message = "log_alarms[*].comparison_operator must be GreaterThanOrEqualToThreshold, GreaterThanThreshold, LessThanThreshold or LessThanOrEqualToThreshold. A log alarm knows no band. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(contains(["GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold"], alarm.comparison_operator), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.threshold != null, false)])
    error_message = "log_alarms[*].threshold must be a number. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.threshold != null, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.evaluation_periods >= 1 && alarm.evaluation_periods <= 100 && floor(alarm.evaluation_periods) == alarm.evaluation_periods && (alarm.datapoints_to_alarm == null ? true : alarm.datapoints_to_alarm >= 1 && alarm.datapoints_to_alarm <= alarm.evaluation_periods && floor(alarm.datapoints_to_alarm) == alarm.datapoints_to_alarm), false)])
    error_message = "log_alarms[*].evaluation_periods must be a whole number from 1 to 100, and datapoints_to_alarm one from 1 to evaluation_periods. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.evaluation_periods >= 1 && alarm.evaluation_periods <= 100 && floor(alarm.evaluation_periods) == alarm.evaluation_periods && (alarm.datapoints_to_alarm == null ? true : alarm.datapoints_to_alarm >= 1 && alarm.datapoints_to_alarm <= alarm.evaluation_periods && floor(alarm.datapoints_to_alarm) == alarm.datapoints_to_alarm), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(contains(["missing", "ignore", "breaching", "notBreaching"], alarm.treat_missing_data), false)])
    error_message = "log_alarms[*].treat_missing_data must be missing, ignore, breaching or notBreaching. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(contains(["missing", "ignore", "breaching", "notBreaching"], alarm.treat_missing_data), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alltrue([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null || try(length(actions) <= 5 && alltrue([for arn in actions : can(regex("^arn:aws[a-z-]*:(sns|lambda|ssm):", arn))]), false)]), false)])
    error_message = "log_alarms[*] allow at most 5 actions of each kind, all ARNs of SNS, Lambda or Systems Manager OpsItems. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alltrue([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null || try(length(actions) <= 5 && alltrue([for arn in actions : can(regex("^arn:aws[a-z-]*:(sns|lambda|ssm):", arn))]), false)]), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(!anytrue([for arn in flatten([for actions in [alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) : can(regex("^arn:aws[a-z-]*:ssm:", arn))]), false)])
    error_message = "log_alarms[*] take ARNs of Systems Manager only in alarm_actions. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(!anytrue([for arn in flatten([for actions in [alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? [] : actions]) : can(regex("^arn:aws[a-z-]*:ssm:", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.log_lines >= 0 && alarm.log_lines <= 50 && floor(alarm.log_lines) == alarm.log_lines, false)])
    error_message = "log_alarms[*].log_lines must be a whole number from 0 to 50. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.log_lines >= 0 && alarm.log_lines <= 50 && floor(alarm.log_lines) == alarm.log_lines, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.log_lines == 0 || (!can(regex("(?i)\\sby\\s", alarm.aggregation)) && !can(regex("(?i)unmask\\s*\\(", alarm.query))), false)])
    error_message = "log_alarms[*].log_lines works only without by in aggregation and without unmask() in query. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.log_lines == 0 || (!can(regex("(?i)\\sby\\s", alarm.aggregation)) && !can(regex("(?i)unmask\\s*\\(", alarm.query))), false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.warm_up_period_duration_in_minutes == null ? !alarm.warm_up_only_start_evaluating_after_warm_up_period_ends : alarm.warm_up_period_duration_in_minutes >= 1 && alarm.warm_up_period_duration_in_minutes <= 2880 && floor(alarm.warm_up_period_duration_in_minutes) == alarm.warm_up_period_duration_in_minutes, false)])
    error_message = "log_alarms[*].warm_up_period_duration_in_minutes must be a whole number from 1 to 2880, and warm_up_only_start_evaluating_after_warm_up_period_ends needs it. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.warm_up_period_duration_in_minutes == null ? !alarm.warm_up_only_start_evaluating_after_warm_up_period_ends : alarm.warm_up_period_duration_in_minutes >= 1 && alarm.warm_up_period_duration_in_minutes <= 2880 && floor(alarm.warm_up_period_duration_in_minutes) == alarm.warm_up_period_duration_in_minutes, false))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.log_alarms) : alarm == null || try(alarm.tags_in_messages == null ? true : (length(alarm.tags_in_messages.only) == 0 || length(alarm.tags_in_messages.except) == 0) && max(length(alarm.tags_in_messages.only), length(alarm.tags_in_messages.except)) <= 50 && alltrue([for tag in setunion(alarm.tags_in_messages.only, alarm.tags_in_messages.except) : length(tag) >= 1 && length(tag) <= 128]), false)])
    error_message = "log_alarms[*].tags_in_messages takes only or except, not both, each with at most 50 tag keys of 1 to 128 characters. Invalid keys: ${join(", ", [for key, alarm in var.log_alarms : key if !(alarm == null || try(alarm.tags_in_messages == null ? true : (length(alarm.tags_in_messages.only) == 0 || length(alarm.tags_in_messages.except) == 0) && max(length(alarm.tags_in_messages.only), length(alarm.tags_in_messages.except)) <= 50 && alltrue([for tag in setunion(alarm.tags_in_messages.only, alarm.tags_in_messages.except) : length(tag) >= 1 && length(tag) <= 128]), false))])}."
  }
}

variable "log_alarm_roles" {
  description = "Roles of all log_alarms of this call. By default the module makes one that runs the searches, and one that reads log lines when an alarm has log_lines. query_policy_arns and log_lines_policy_arns attach more policies, and permissions_boundary_arn limits both. query_role and log_lines_role take your own role instead: { arn }."
  type = object({
    query_role               = optional(object({ arn = string }))
    query_policy_arns        = optional(list(string), [])
    log_lines_role           = optional(object({ arn = string }))
    log_lines_policy_arns    = optional(list(string), [])
    permissions_boundary_arn = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for role in [var.log_alarm_roles.query_role, var.log_alarm_roles.log_lines_role] : role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.arn))])
    error_message = "log_alarm_roles.query_role and log_lines_role need the ARN of an IAM role in arn."
  }

  validation {
    condition     = (var.log_alarm_roles.query_role == null || length(var.log_alarm_roles.query_policy_arns) == 0) && (var.log_alarm_roles.log_lines_role == null || length(var.log_alarm_roles.log_lines_policy_arns) == 0)
    error_message = "log_alarm_roles attaches policies only to roles that the module makes. Leave out query_policy_arns with query_role, and log_lines_policy_arns with log_lines_role."
  }

  validation {
    condition     = var.log_alarm_roles.query_role == null || alltrue([for alarm in values(var.log_alarms) : try(length(alarm.kms_key_arns) == 0, true)])
    error_message = "log_alarms[*].kms_key_arns has no effect with log_alarm_roles.query_role. Give your own role kms:Decrypt and kms:DescribeKey, and leave out kms_key_arns."
  }

  validation {
    condition     = alltrue([for arn in concat(var.log_alarm_roles.query_policy_arns, var.log_alarm_roles.log_lines_policy_arns, var.log_alarm_roles.permissions_boundary_arn == null ? [] : [var.log_alarm_roles.permissions_boundary_arn]) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "log_alarm_roles.query_policy_arns, log_lines_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "composite_alarms" {
  description = "Alarms that combine other alarms, so that one problem sends one message. Per key: description; rule, such as ALARM(cpu) AND NOT ALARM(deploy), with keys of alarms and log_alarms; other_alarms, key to name or ARN of alarms from another call. suppressor mutes the actions while its alarm is on; alarm is a key of alarms or log_alarms, a name or an ARN."
  type = map(object({
    description               = string
    rule                      = string
    other_alarms              = optional(map(string), {})
    actions_enabled           = optional(bool, true)
    alarm_actions             = optional(list(string))
    ok_actions                = optional(list(string))
    insufficient_data_actions = optional(list(string))
    suppressor = optional(object({
      alarm             = string
      wait_seconds      = optional(number, 60)
      extension_seconds = optional(number, 60)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.composite_alarms) : can(regex("^[a-z][a-z0-9_-]{0,127}$", key))])
    error_message = "composite_alarms keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 128. Invalid keys: ${join(", ", [for key in keys(var.composite_alarms) : key if !can(regex("^[a-z][a-z0-9_-]{0,127}$", key))])}."
  }

  validation {
    condition     = alltrue([for alarm in values(var.composite_alarms) : alarm != null])
    error_message = "composite_alarms entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, alarm in var.composite_alarms : key if alarm == null])}."
  }

  validation {
    condition     = length(setintersection(keys(var.composite_alarms), concat(keys(var.alarms), keys(var.log_alarms)))) == 0
    error_message = "composite_alarms must not use a key of alarms or log_alarms, because the names of the alarms would be the same. Used twice: ${join(", ", setintersection(keys(var.composite_alarms), concat(keys(var.alarms), keys(var.log_alarms))))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.composite_alarms) : length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 <= 255])
    error_message = "composite_alarms names <application>-<environment>-<name>-<key> must be at most 255 characters."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(length(trimspace(alarm.description)) > 0 && length(alarm.description) <= 1024, false)])
    error_message = "composite_alarms[*].description must be 1 to 1,024 characters that say what to do when the alarm fires. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(length(trimspace(alarm.description)) > 0 && length(alarm.description) <= 1024, false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(trimspace(alarm.rule) == alarm.rule && length(alarm.rule) > 0 && can(regex("^[A-Za-z0-9_%(), \\n-]+$", alarm.rule)), false)])
    error_message = "composite_alarms[*].rule must be a rule such as ALARM(cpu) AND NOT ALARM(deploy), with keys of alarms and log_alarms and not with names in quotes. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(trimspace(alarm.rule) == alarm.rule && length(alarm.rule) > 0 && can(regex("^[A-Za-z0-9_%(), \\n-]+$", alarm.rule)), false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(length(setsubtract(regexall("[A-Za-z_][A-Za-z0-9_-]*", alarm.rule), concat(["ALARM", "OK", "INSUFFICIENT_DATA", "AND", "OR", "NOT", "TRUE", "FALSE", "AT_LEAST"], keys(var.alarms), keys(var.log_alarms), keys(alarm.other_alarms)))) == 0, false)])
    error_message = "composite_alarms[*].rule may use only keys of alarms, log_alarms and of its own other_alarms, and the words ALARM, OK, INSUFFICIENT_DATA, AND, OR, NOT, TRUE, FALSE and AT_LEAST. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(length(setsubtract(regexall("[A-Za-z_][A-Za-z0-9_-]*", alarm.rule), concat(["ALARM", "OK", "INSUFFICIENT_DATA", "AND", "OR", "NOT", "TRUE", "FALSE", "AT_LEAST"], keys(var.alarms), keys(var.log_alarms), keys(alarm.other_alarms)))) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(length(regexall("\\(", alarm.rule)) == length(regexall("\\)", alarm.rule)), false)])
    error_message = "composite_alarms[*].rule needs as many closing as opening parentheses. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(length(regexall("\\(", alarm.rule)) == length(regexall("\\)", alarm.rule)), false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(length(setsubtract(keys(alarm.other_alarms), regexall("[A-Za-z_][A-Za-z0-9_-]*", alarm.rule))) == 0, false)])
    error_message = "composite_alarms[*].other_alarms has a key that the rule does not use. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(length(setsubtract(keys(alarm.other_alarms), regexall("[A-Za-z_][A-Za-z0-9_-]*", alarm.rule))) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(alltrue([for key, name in alarm.other_alarms : can(regex("^[a-z][a-z0-9_-]{0,127}$", key)) && !contains(concat(keys(var.alarms), keys(var.log_alarms)), key) && length(name) >= 1 && !can(regex("[\"\\\\]", name))]), false)])
    error_message = "composite_alarms[*].other_alarms needs keys of lowercase letters, digits, _ and - that alarms and log_alarms do not use, and names or ARNs without quotes. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(alltrue([for key, name in alarm.other_alarms : can(regex("^[a-z][a-z0-9_-]{0,127}$", key)) && !contains(concat(keys(var.alarms), keys(var.log_alarms)), key) && length(name) >= 1 && !can(regex("[\"\\\\]", name))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(alltrue([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null || try(length(actions) <= 5 && alltrue([for arn in actions : can(regex("^arn:aws[a-z-]*:(sns|lambda|ssm|ssm-incidents|aiops):", arn))]), false)]), false)])
    error_message = "composite_alarms[*] allow at most 5 actions of each kind, all ARNs of SNS, Lambda, Systems Manager, Incident Manager or AI operations. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(alltrue([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null || try(length(actions) <= 5 && alltrue([for arn in actions : can(regex("^arn:aws[a-z-]*:(sns|lambda|ssm|ssm-incidents|aiops):", arn))]), false)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, alarm in var.composite_alarms : alarm == null || try(alarm.suppressor == null || try(length(alarm.suppressor.alarm) > 0 && alarm.suppressor.wait_seconds >= 0 && floor(alarm.suppressor.wait_seconds) == alarm.suppressor.wait_seconds && alarm.suppressor.extension_seconds >= 0 && floor(alarm.suppressor.extension_seconds) == alarm.suppressor.extension_seconds, false), false)])
    error_message = "composite_alarms[*].suppressor needs alarm, and whole seconds of 0 or more. Invalid keys: ${join(", ", [for key, alarm in var.composite_alarms : key if !(alarm == null || try(alarm.suppressor == null || try(length(alarm.suppressor.alarm) > 0 && alarm.suppressor.wait_seconds >= 0 && floor(alarm.suppressor.wait_seconds) == alarm.suppressor.wait_seconds && alarm.suppressor.extension_seconds >= 0 && floor(alarm.suppressor.extension_seconds) == alarm.suppressor.extension_seconds, false), false))])}."
  }
}

variable "mute_rules" {
  description = "Alarm mute rules keyed by stable rule key. Each rule mutes only alarms of this call, named by their key of alarms, log_alarms or composite_alarms in alarm_keys. expression is cron(...) or at(yyyy-MM-ddThh:mm); duration uses day, hour and minute fields only (PnDTnHnM, for example PT30M, PT4H, P1DT12H), from 1 minute to 15 days."
  type = map(object({
    alarm_keys  = set(string)
    expression  = string
    duration    = string
    timezone    = optional(string)
    description = optional(string)
    start_date  = optional(string)
    expire_date = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.mute_rules) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "mute_rules keys ${jsonencode([for key in keys(var.mute_rules) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,63}$."
  }

  validation {
    condition     = alltrue([for key in keys(var.mute_rules) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 255])
    error_message = "Rendered mute rule names are too long: ${join(", ", [for key in keys(var.mute_rules) : "${key} (${length("${var.application}-${var.environment}-${var.name}-${key}")} characters)" if length("${var.application}-${var.environment}-${var.name}-${key}") > 255])}. Allowed: <application>-<environment>-<name>-<key> of at most 255 characters."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.description == null ? true : length(rule.description) <= 1024])
    error_message = "Mute rule descriptions too long: ${join(", ", [for key, rule in var.mute_rules : "${key} (${length(rule.description)} characters)" if rule.description == null ? false : length(rule.description) > 1024])}. Allowed: at most 1024 characters."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.alarm_keys == null ? false : length(rule.alarm_keys) >= 1 && length(rule.alarm_keys) <= 100])
    error_message = "Invalid alarm_keys count: ${join(", ", [for key, rule in var.mute_rules : "${key} (${rule.alarm_keys == null ? 0 : length(rule.alarm_keys)})" if rule.alarm_keys == null ? true : length(rule.alarm_keys) < 1 || length(rule.alarm_keys) > 100])}. Allowed: 1 to 100 alarm keys per mute rule."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.alarm_keys == null ? true : alltrue([for alarm_key in rule.alarm_keys : contains(concat(keys(var.alarms), keys(var.log_alarms), keys(var.composite_alarms)), alarm_key)])])
    error_message = "Mute rules name unknown alarm keys: ${join(", ", flatten([for key, rule in var.mute_rules : rule.alarm_keys == null ? [] : [for alarm_key in rule.alarm_keys : "${key} (${alarm_key})" if !contains(concat(keys(var.alarms), keys(var.log_alarms), keys(var.composite_alarms)), alarm_key)]]))}. Allowed: keys of alarms, log_alarms and composite_alarms in this call: ${jsonencode(concat(keys(var.alarms), keys(var.log_alarms), keys(var.composite_alarms)))}."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : (rule.expression == null ? false : can(regex("^(cron\\([^()]+\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}\\))$", rule.expression)) && length(rule.expression) <= 256)])
    error_message = "Invalid mute rule expression: ${join(", ", [for key, rule in var.mute_rules : "${key} (${coalesce(rule.expression, "null")}, ${rule.expression == null ? 0 : length(rule.expression)} characters)" if !(rule.expression == null ? false : can(regex("^(cron\\([^()]+\\)|at\\([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}\\))$", rule.expression)) && length(rule.expression) <= 256)])}. Allowed: cron(...) or at(yyyy-MM-ddThh:mm), at most 256 characters."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.duration == null ? false : can(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)) && !contains(["P", "PT"], rule.duration) && !endswith(rule.duration, "T")])
    error_message = "Invalid mute rule duration: ${join(", ", [for key, rule in var.mute_rules : "${key} (${coalesce(rule.duration, "null")})" if rule.duration == null ? true : !(can(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)) && !contains(["P", "PT"], rule.duration) && !endswith(rule.duration, "T"))])}. Allowed: day, hour and minute fields only (PnDTnHnM), for example PT30M, PT4H, P1DT12H. Week (W) and second (S) fields are not accepted."
  }

  validation {
    condition = alltrue([
      for rule in values(var.mute_rules) : try(
        (
          tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[0], "0")) * 1440
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[1], "0")) * 60
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[2], "0"))
        ) >= 1
        &&
        (
          tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[0], "0")) * 1440
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[1], "0")) * 60
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[2], "0"))
        ) <= 21600,
        true
      )
    ])
    error_message = "Mute rule duration out of range: ${join(", ", [
      for key, rule in var.mute_rules : "${key} (${rule.duration})"
      if !try(
        (
          tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[0], "0")) * 1440
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[1], "0")) * 60
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[2], "0"))
        ) >= 1
        &&
        (
          tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[0], "0")) * 1440
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[1], "0")) * 60
          + tonumber(coalesce(regex("^P(?:([0-9]+)D)?(?:T(?:([0-9]+)H)?(?:([0-9]+)M)?)?$", rule.duration)[2], "0"))
        ) <= 21600,
        true
      )
    ])}. Allowed: from 1 minute to 15 days (21600 minutes)."
  }

  validation {
    condition = alltrue([
      for rule in values(var.mute_rules) : alltrue([
        for date in [rule.start_date, rule.expire_date] : date == null ? true : (
          can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:00(Z|[+-][0-9]{2}:[0-9]{2})$", date)) && can(formatdate("YYYY", date))
        )
      ])
    ])
    error_message = "Invalid mute rule dates: ${join(", ", flatten([
      for key, rule in var.mute_rules : [
        for date in [rule.start_date, rule.expire_date] : "${key} (${date})"
        if date == null ? false : !(can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:00(Z|[+-][0-9]{2}:[0-9]{2})$", date)) && can(formatdate("YYYY", date)))
      ]
    ]))}. Allowed: RFC 3339 with seconds 00, for example 2026-01-01T00:00:00Z."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.expression == null ? true : (startswith(rule.expression, "at(") ? rule.start_date == null && rule.expire_date == null : true)])
    error_message = "Mute rules with an at() expression set start_date or expire_date: ${join(", ", [for key, rule in var.mute_rules : "${key} (expression = ${rule.expression}, start_date = ${coalesce(rule.start_date, "null")}, expire_date = ${coalesce(rule.expire_date, "null")})" if rule.expression == null ? false : startswith(rule.expression, "at(") && !(rule.start_date == null && rule.expire_date == null)])}. Allowed: no start_date or expire_date with at()."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.start_date == null || rule.expire_date == null ? true : try(timecmp(rule.expire_date, rule.start_date) > 0, true)])
    error_message = "Mute rules whose expire_date is not after start_date: ${join(", ", [for key, rule in var.mute_rules : "${key} (start_date = ${rule.start_date}, expire_date = ${rule.expire_date})" if rule.start_date == null || rule.expire_date == null ? false : !try(timecmp(rule.expire_date, rule.start_date) > 0, true)])}. Allowed: expire_date later than start_date."
  }

  validation {
    condition     = alltrue([for rule in values(var.mute_rules) : rule.timezone == null ? true : length(trimspace(rule.timezone)) > 0 && length(rule.timezone) <= 50])
    error_message = "Invalid mute rule timezone: ${join(", ", [for key, rule in var.mute_rules : "${key} (\"${rule.timezone}\", ${length(rule.timezone)} characters)" if rule.timezone == null ? false : !(length(trimspace(rule.timezone)) > 0 && length(rule.timezone) <= 50)])}. Allowed: null (UTC) or a time zone name of 1 to 50 characters, for example Europe/Berlin."
  }
}
