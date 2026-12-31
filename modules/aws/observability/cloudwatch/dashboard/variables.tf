variable "application" {
  description = "First part of the dashboard and rule names <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Third part of the dashboard and rule names <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 253
    error_message = "The rendered name <application>-<environment>-<name> must be at most 253 characters, which leaves room for a key: a dashboard name has at most 255. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags for the insight rules; the provider cannot tag dashboards. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "dashboards" {
  description = "Dashboards by key. Each has widgets, or body_json with the whole dashboard as JSON, such as a copy from View/edit source in the console; and start, the time range when it opens, such as -PT3H or -P7D. Each entry of widgets is one of: text (Markdown), metrics, log_groups with log_query, or alarm_arns. The grid is 24 wide. See the README for the fields."
  type = map(object({
    widgets = optional(list(object({
      title  = optional(string, null)
      width  = optional(number, 12)
      height = optional(number, 6)
      region = optional(string, null)
      view   = optional(string, null)

      text = optional(string, null)

      metrics = optional(list(object({
        namespace  = optional(string, null)
        name       = optional(string, null)
        dimensions = optional(map(string), {})
        expression = optional(string, null)
        id         = optional(string, null)
        label      = optional(string, null)
        stat       = optional(string, null)
        period     = optional(number, null)
        axis       = optional(string, "left")
        visible    = optional(bool, true)
        region     = optional(string, null)
        account_id = optional(string, null)
      })), [])
      stat    = optional(string, "Average")
      period  = optional(number, 300)
      stacked = optional(bool, false)
      y_min   = optional(number, null)
      y_max   = optional(number, null)
      lines = optional(list(object({
        value = number
        label = optional(string, null)
      })), [])

      log_groups = optional(list(string), [])
      log_query  = optional(string, null)

      alarm_arns = optional(list(string), [])
    })), [])
    body_json = optional(string, null)
    start     = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.dashboards) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "dashboards keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.dashboards) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for dashboard in values(var.dashboards) : dashboard != null])
    error_message = "dashboards entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, dashboard in var.dashboards : key if dashboard == null])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.dashboards) : length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 <= 255])
    error_message = "dashboards names <application>-<environment>-<name>-<key> must be at most 255 characters. Too long: ${join(", ", [for key in keys(var.dashboards) : key if length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 > 255])}."
  }

  validation {
    condition     = alltrue([for key, dashboard in var.dashboards : dashboard == null || try((length(dashboard.widgets) > 0) != (dashboard.body_json != null), false)])
    error_message = "dashboards[*] need exactly one of widgets and body_json. Invalid keys: ${join(", ", [for key, dashboard in var.dashboards : key if !(dashboard == null || try((length(dashboard.widgets) > 0) != (dashboard.body_json != null), false))])}."
  }

  validation {
    condition     = alltrue([for key, dashboard in var.dashboards : dashboard == null || try(length(dashboard.widgets) <= 500, false)])
    error_message = "dashboards[*].widgets allows at most 500 entries. Invalid keys: ${join(", ", [for key, dashboard in var.dashboards : key if !(dashboard == null || try(length(dashboard.widgets) <= 500, false))])}."
  }

  validation {
    condition     = alltrue([for key, dashboard in var.dashboards : dashboard == null || try(dashboard.body_json == null || can(tolist(jsondecode(dashboard.body_json).widgets)) || can(length(jsondecode(dashboard.body_json).widgets)), false)])
    error_message = "dashboards[*].body_json must be a JSON object with a widgets list. Use jsonencode or a copy from the console. Invalid keys: ${join(", ", [for key, dashboard in var.dashboards : key if !(dashboard == null || try(dashboard.body_json == null || can(tolist(jsondecode(dashboard.body_json).widgets)) || can(length(jsondecode(dashboard.body_json).widgets)), false))])}."
  }

  validation {
    condition     = alltrue([for key, dashboard in var.dashboards : dashboard == null || try(dashboard.start == null || can(regex("^-P(T[1-9][0-9]*[MH]|[1-9][0-9]*[DWM])$", dashboard.start)), false)])
    error_message = "dashboards[*].start must look like -PT30M, -PT3H, -P7D, -P2W or -P1M. Invalid keys: ${join(", ", [for key, dashboard in var.dashboards : key if !(dashboard == null || try(dashboard.start == null || can(regex("^-P(T[1-9][0-9]*[MH]|[1-9][0-9]*[DWM])$", dashboard.start)), false))])}."
  }

  validation {
    condition     = alltrue([for key, dashboard in var.dashboards : dashboard == null || try(dashboard.start == null || dashboard.body_json == null, false)])
    error_message = "dashboards[*].start works only with widgets. Put it in body_json instead. Invalid keys: ${join(", ", [for key, dashboard in var.dashboards : key if !(dashboard == null || try(dashboard.start == null || dashboard.body_json == null, false))])}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(length([for used in [widget.text != null, length(widget.metrics) > 0, widget.log_query != null, length(widget.alarm_arns) > 0] : used if used]) == 1, false)]]))
    error_message = "Each entry of dashboards[*].widgets needs exactly one of text, metrics, log_query and alarm_arns. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(length([for used in [widget.text != null, length(widget.metrics) > 0, widget.log_query != null, length(widget.alarm_arns) > 0] : used if used]) == 1, false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(widget.width >= 1 && widget.width <= 24 && floor(widget.width) == widget.width && widget.height >= 1 && widget.height <= 1000 && floor(widget.height) == widget.height, false)]]))
    error_message = "dashboards[*].widgets[*].width must be a whole number from 1 to 24, and height from 1 to 1,000. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(widget.width >= 1 && widget.width <= 24 && floor(widget.width) == widget.width && widget.height >= 1 && widget.height <= 1000 && floor(widget.height) == widget.height, false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(widget.title == null || widget.text == null, false)]]))
    error_message = "dashboards[*].widgets[*].title does not work with text. Write a heading in the text instead. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(widget.title == null || widget.text == null, false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try((widget.log_query != null) == (length(widget.log_groups) > 0) && alltrue([for group in widget.log_groups : can(regex("^[A-Za-z0-9_/.#-]{1,512}$", group))]), false)]]))
    error_message = "dashboards[*].widgets[*].log_query and log_groups need each other, and log_groups must be names of log groups. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try((widget.log_query != null) == (length(widget.log_groups) > 0) && alltrue([for group in widget.log_groups : can(regex("^[A-Za-z0-9_/.#-]{1,512}$", group))]), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(widget.view == null || (length(widget.metrics) > 0 && contains(["timeSeries", "singleValue", "gauge", "bar", "pie", "table"], widget.view)) || (widget.log_query != null && contains(["timeSeries", "bar", "pie", "table"], widget.view)), false)]]))
    error_message = "dashboards[*].widgets[*].view must be timeSeries, singleValue, gauge, bar, pie or table for metrics, and timeSeries, bar, pie or table for log_query. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(widget.view == null || (length(widget.metrics) > 0 && contains(["timeSeries", "singleValue", "gauge", "bar", "pie", "table"], widget.view)) || (widget.log_query != null && contains(["timeSeries", "bar", "pie", "table"], widget.view)), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(widget.view != "gauge" || (widget.y_min != null && widget.y_max != null), false)]]))
    error_message = "dashboards[*].widgets[*].view = gauge needs y_min and y_max. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(widget.view != "gauge" || (widget.y_min != null && widget.y_max != null), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(widget.y_min == null || widget.y_max == null || try(widget.y_min < widget.y_max, false), false)]]))
    error_message = "dashboards[*].widgets[*].y_min must be below y_max. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(widget.y_min == null || widget.y_max == null || try(widget.y_min < widget.y_max, false), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(length(widget.metrics) > 0 || (widget.y_min == null && widget.y_max == null && !widget.stacked && length(widget.lines) == 0 && widget.stat == "Average" && widget.period == 300), false)]]))
    error_message = "dashboards[*].widgets[*].stat, period, stacked, y_min, y_max and lines work only with metrics. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(length(widget.metrics) > 0 || (widget.y_min == null && widget.y_max == null && !widget.stacked && length(widget.lines) == 0 && widget.stat == "Average" && widget.period == 300), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(widget.period >= 60 && widget.period % 60 == 0 && length(widget.stat) > 0 && alltrue([for metric in widget.metrics : metric.period == null || try(metric.period >= 60 && metric.period % 60 == 0, false)]), false)]]))
    error_message = "dashboards[*].widgets[*].period must be a multiple of 60 seconds, and stat must not be empty. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(widget.period >= 60 && widget.period % 60 == 0 && length(widget.stat) > 0 && alltrue([for metric in widget.metrics : metric.period == null || try(metric.period >= 60 && metric.period % 60 == 0, false)]), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(length(widget.metrics) <= 500 && alltrue([for metric in widget.metrics : (metric.expression == null && length(metric.namespace) > 0 && length(metric.name) > 0) || (metric.expression != null && metric.namespace == null && metric.name == null && length(metric.dimensions) == 0 && metric.stat == null)]), false)]]))
    error_message = "dashboards[*].widgets[*].metrics allows at most 500 entries, each with namespace and name, or with expression and without namespace, name, dimensions and stat. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(length(widget.metrics) <= 500 && alltrue([for metric in widget.metrics : (metric.expression == null && length(metric.namespace) > 0 && length(metric.name) > 0) || (metric.expression != null && metric.namespace == null && metric.name == null && length(metric.dimensions) == 0 && metric.stat == null)]), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(alltrue([for metric in widget.metrics : metric.id == null || can(regex("^[a-z][A-Za-z0-9_]*$", metric.id))]) && length(distinct([for metric in widget.metrics : metric.id if metric.id != null])) == length([for metric in widget.metrics : metric.id if metric.id != null]), false)]]))
    error_message = "dashboards[*].widgets[*].metrics[*].id must start with a lowercase letter, have only letters, digits and _, and be used once in a widget. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(alltrue([for metric in widget.metrics : metric.id == null || can(regex("^[a-z][A-Za-z0-9_]*$", metric.id))]) && length(distinct([for metric in widget.metrics : metric.id if metric.id != null])) == length([for metric in widget.metrics : metric.id if metric.id != null]), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(alltrue([for metric in widget.metrics : contains(["left", "right"], metric.axis) && (metric.account_id == null || can(regex("^[0-9]{12}$", metric.account_id)))]), false)]]))
    error_message = "dashboards[*].widgets[*].metrics[*].axis must be left or right, and account_id 12 digits. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(alltrue([for metric in widget.metrics : contains(["left", "right"], metric.axis) && (metric.account_id == null || can(regex("^[0-9]{12}$", metric.account_id)))]), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(length(widget.alarm_arns) <= 100 && alltrue([for arn in widget.alarm_arns : can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]), false)]]))
    error_message = "dashboards[*].widgets[*].alarm_arns must be at most 100 ARNs of alarms, such as alarm_arns of the alarm module. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(length(widget.alarm_arns) <= 100 && alltrue([for arn in widget.alarm_arns : can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]), false)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for dashboard in values(var.dashboards) : [for widget in try(dashboard.widgets, []) : try(alltrue([for region in concat([widget.region], widget.metrics[*].region) : region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]) && (widget.region == null || length(widget.metrics) > 0 || widget.log_query != null), false)]]))
    error_message = "dashboards[*].widgets[*].region must be a Region name such as eu-west-1, and works only with metrics and log_query. Wrong entries, counted from 0: ${join(", ", flatten([for key, dashboard in var.dashboards : [for index, widget in try(dashboard.widgets, []) : "${key}[${index}]" if !try(alltrue([for region in concat([widget.region], widget.metrics[*].region) : region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]) && (widget.region == null || length(widget.metrics) > 0 || widget.log_query != null), false)]]))}."
  }
}

variable "insight_rules" {
  description = "Rules that rank who or what is most active in your logs. Per key: log_groups; keys, the 1 to 4 fields to rank by; sum_of, a number to add up instead of counting log lines; filters; enabled. See the README for the fields."
  type = map(object({
    log_groups     = optional(set(string), [])
    log_group_arns = optional(set(string), [])
    keys           = list(string)
    sum_of         = optional(string, null)
    filters = optional(list(object({
      field        = string
      in           = optional(list(string), null)
      not_in       = optional(list(string), null)
      starts_with  = optional(list(string), null)
      greater_than = optional(number, null)
      less_than    = optional(number, null)
      equal_to     = optional(number, null)
      not_equal_to = optional(number, null)
      is_present   = optional(bool, null)
    })), [])
    log_format = optional(string, "JSON")
    clf_fields = optional(map(string), {})
    enabled    = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.insight_rules) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "insight_rules keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.insight_rules) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.insight_rules) : rule != null])
    error_message = "insight_rules entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, rule in var.insight_rules : key if rule == null])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.insight_rules) : length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 <= 128])
    error_message = "insight_rules names <application>-<environment>-<name>-<key> must be at most 128 characters. Too long: ${join(", ", [for key in keys(var.insight_rules) : key if length(var.application) + length(var.environment) + length(var.name) + length(key) + 3 > 128])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try((length(rule.log_groups) > 0) != (length(rule.log_group_arns) > 0), false)])
    error_message = "insight_rules[*] need exactly one of log_groups and log_group_arns. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try((length(rule.log_groups) > 0) != (length(rule.log_group_arns) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(alltrue([for group in rule.log_groups : can(regex("^[A-Za-z0-9_/.#-]{1,512}[*]?$", group))]), false)])
    error_message = "insight_rules[*].log_groups must be names of log groups. A * is allowed only at the end, after at least one character. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(alltrue([for group in rule.log_groups : can(regex("^[A-Za-z0-9_/.#-]{1,512}[*]?$", group))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(alltrue([for arn in rule.log_group_arns : can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:([0-9]{12}|[*]):log-group[:/][A-Za-z0-9_/.#-]+[*]?$", arn))]), false)])
    error_message = "insight_rules[*].log_group_arns must be ARNs of log groups. A * is allowed as the whole account ID and at the end. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(alltrue([for arn in rule.log_group_arns : can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:([0-9]{12}|[*]):log-group[:/][A-Za-z0-9_/.#-]+[*]?$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(contains(["JSON", "CLF"], rule.log_format), false)])
    error_message = "insight_rules[*].log_format must be JSON or CLF. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(contains(["JSON", "CLF"], rule.log_format), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(rule.log_format == "CLF" || length(rule.clf_fields) == 0, false)])
    error_message = "insight_rules[*].clf_fields works only with log_format CLF. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(rule.log_format == "CLF" || length(rule.clf_fields) == 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(alltrue([for position, name in rule.clf_fields : can(regex("^[1-9][0-9]*$", position)) && can(regex("^[A-Za-z][A-Za-z0-9]*$", name))]), false)])
    error_message = "insight_rules[*].clf_fields must map a position, counted from 1, to a name of letters and digits. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(alltrue([for position, name in rule.clf_fields : can(regex("^[1-9][0-9]*$", position)) && can(regex("^[A-Za-z][A-Za-z0-9]*$", name))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(length(rule.keys) >= 1 && length(rule.keys) <= 4 && length(distinct(rule.keys)) == length(rule.keys), false)])
    error_message = "insight_rules[*].keys needs 1 to 4 different fields. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(length(rule.keys) >= 1 && length(rule.keys) <= 4 && length(distinct(rule.keys)) == length(rule.keys), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(alltrue([for field in concat(rule.keys, rule.sum_of == null ? [] : [rule.sum_of], rule.filters[*].field) : (rule.log_format == "JSON" ? can(regex("^\\$(\\.[A-Za-z][A-Za-z0-9_@-]*(\\[[0-9]+\\])*)+$", field)) : can(regex("^[1-9][0-9]*$", field)) || contains(values(rule.clf_fields), field))]), false)])
    error_message = "insight_rules[*].keys, sum_of and filters[*].field must look like $.requestParameters.instanceId for JSON, and be a position or a name of clf_fields for CLF. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(alltrue([for field in concat(rule.keys, rule.sum_of == null ? [] : [rule.sum_of], rule.filters[*].field) : (rule.log_format == "JSON" ? can(regex("^\\$(\\.[A-Za-z][A-Za-z0-9_@-]*(\\[[0-9]+\\])*)+$", field)) : can(regex("^[1-9][0-9]*$", field)) || contains(values(rule.clf_fields), field))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(length(rule.filters) <= 4 && alltrue([for filter in rule.filters : length([for used in [filter.in != null, filter.not_in != null, filter.starts_with != null, filter.greater_than != null, filter.less_than != null, filter.equal_to != null, filter.not_equal_to != null, filter.is_present != null] : used if used]) == 1]), false)])
    error_message = "insight_rules[*].filters allows at most 4 entries, each with field and exactly one of in, not_in, starts_with, greater_than, less_than, equal_to, not_equal_to and is_present. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(length(rule.filters) <= 4 && alltrue([for filter in rule.filters : length([for used in [filter.in != null, filter.not_in != null, filter.starts_with != null, filter.greater_than != null, filter.less_than != null, filter.equal_to != null, filter.not_equal_to != null, filter.is_present != null] : used if used]) == 1]), false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.insight_rules : rule == null || try(alltrue([for filter in rule.filters : alltrue([for values in [filter.in, filter.not_in, filter.starts_with] : values == null || try(length(values) >= 1 && length(values) <= 10, false)])]), false)])
    error_message = "insight_rules[*].filters[*].in, not_in and starts_with need 1 to 10 values. Invalid keys: ${join(", ", [for key, rule in var.insight_rules : key if !(rule == null || try(alltrue([for filter in rule.filters : alltrue([for values in [filter.in, filter.not_in, filter.starts_with] : values == null || try(length(values) >= 1 && length(values) <= 10, false)])]), false))])}."
  }
}

variable "managed_insight_rules" {
  description = "Ready-made rules of AWS for one resource, today for VPC endpoint services. Per key: resource_arn, templates and enabled."
  type = map(object({
    resource_arn = string
    templates    = set(string)
    enabled      = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.managed_insight_rules) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "managed_insight_rules keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.managed_insight_rules) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.managed_insight_rules) : rule != null])
    error_message = "managed_insight_rules entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, rule in var.managed_insight_rules : key if rule == null])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.managed_insight_rules : rule == null || try(can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{12}:.+$", rule.resource_arn)) && length(rule.resource_arn) <= 1024, false)])
    error_message = "managed_insight_rules[*].resource_arn must be the ARN of a resource, at most 1,024 characters. Invalid keys: ${join(", ", [for key, rule in var.managed_insight_rules : key if !(rule == null || try(can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{12}:.+$", rule.resource_arn)) && length(rule.resource_arn) <= 1024, false))])}."
  }

  validation {
    condition     = alltrue([for key, rule in var.managed_insight_rules : rule == null || try(length(rule.templates) > 0 && alltrue([for template in rule.templates : can(regex("^[0-9A-Za-z][-._0-9A-Za-z]{0,126}[0-9A-Za-z]$", template))]), false)])
    error_message = "managed_insight_rules[*].templates needs at least one template name, such as VpcEndpointService-BytesByEndpointId-v1. Invalid keys: ${join(", ", [for key, rule in var.managed_insight_rules : key if !(rule == null || try(length(rule.templates) > 0 && alltrue([for template in rule.templates : can(regex("^[0-9A-Za-z][-._0-9A-Za-z]{0,126}[0-9A-Za-z]$", template))]), false))])}."
  }

  validation {
    condition     = length([for pair, labels in transpose({ for key, rule in var.managed_insight_rules : key => [for template in try(rule.templates, []) : "${rule.resource_arn} ${template}"] }) : pair if length(labels) > 1]) == 0
    error_message = "managed_insight_rules has the same template twice for one resource. AWS keeps only one. Repeated: ${join(", ", [for pair, labels in transpose({ for key, rule in var.managed_insight_rules : key => [for template in try(rule.templates, []) : "${rule.resource_arn} ${template}"] }) : pair if length(labels) > 1])}."
  }
}
