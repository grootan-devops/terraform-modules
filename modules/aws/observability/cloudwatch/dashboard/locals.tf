locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  metrics = {
    for key, dashboard in var.dashboards : key => [for widget in dashboard.widgets : [
      for metric in widget.metrics : concat(
        metric.expression == null ? [metric.namespace, metric.name] : [],
        flatten([for name, value in metric.dimensions : [name, value]]),
        [
          {
            for field, value in {
              expression = metric.expression
              id         = metric.id
              label      = metric.label
              stat       = metric.stat
              period     = metric.period
              yAxis      = metric.axis == "right" ? "right" : null
              visible    = metric.visible ? null : false
              region     = metric.region
              accountId  = metric.account_id
            } : field => value if value != null
          }
        ],
      )
    ]]
  }

  widgets = {
    for key, dashboard in var.dashboards : key => [for index, widget in dashboard.widgets : {
      type   = widget.text != null ? "text" : widget.log_query != null ? "log" : length(widget.alarm_arns) > 0 ? "alarm" : "metric"
      width  = widget.width
      height = widget.height
      properties = {
        for field, value in {
          markdown    = widget.text
          title       = widget.title
          alarms      = length(widget.alarm_arns) > 0 ? widget.alarm_arns : null
          region      = length(widget.metrics) > 0 || widget.log_query != null ? coalesce(widget.region, data.aws_region.current.region) : null
          view        = length(widget.metrics) > 0 ? coalesce(widget.view, "timeSeries") : widget.log_query != null ? coalesce(widget.view, "table") : null
          query       = widget.log_query == null ? null : join(" | ", concat([for group in widget.log_groups : "SOURCE '${group}'"], [widget.log_query]))
          metrics     = length(widget.metrics) > 0 ? local.metrics[key][index] : null
          stat        = length(widget.metrics) > 0 ? widget.stat : null
          period      = length(widget.metrics) > 0 ? widget.period : null
          stacked     = length(widget.metrics) > 0 ? widget.stacked : null
          yAxis       = widget.y_min == null && widget.y_max == null ? null : { left = { for field, value in { min = widget.y_min, max = widget.y_max } : field => value if value != null } }
          annotations = length(widget.lines) == 0 ? null : { horizontal = [for line in widget.lines : { for field, value in { value = line.value, label = line.label } : field => value if value != null }] }
        } : field => value if value != null
      }
    }]
  }

  bodies = {
    for key, dashboard in var.dashboards : key => dashboard.body_json != null ? dashboard.body_json : jsonencode(merge(
      { widgets = local.widgets[key] },
      dashboard.start == null ? {} : { start = dashboard.start },
    ))
  }

  insight_rule_definitions = {
    for key, rule in var.insight_rules : key => jsonencode(merge(
      {
        Schema      = { Name = "CloudWatchLogRule", Version = 1 }
        LogFormat   = rule.log_format
        AggregateOn = rule.sum_of == null ? "Count" : "Sum"
        Contribution = merge(
          {
            Keys = rule.keys
            Filters = [
              for filter in rule.filters : {
                for field, value in {
                  Match       = filter.field
                  In          = filter.in
                  NotIn       = filter.not_in
                  StartsWith  = filter.starts_with
                  GreaterThan = filter.greater_than
                  LessThan    = filter.less_than
                  EqualTo     = filter.equal_to
                  NotEqualTo  = filter.not_equal_to
                  IsPresent   = filter.is_present
                } : field => value if value != null
              }
            ]
          },
          rule.sum_of == null ? {} : { ValueOf = rule.sum_of },
        )
      },
      length(rule.log_groups) > 0 ? { LogGroupNames = sort(rule.log_groups) } : {},
      length(rule.log_group_arns) > 0 ? { LogGroupARNs = sort(rule.log_group_arns) } : {},
      length(rule.clf_fields) > 0 ? { Fields = rule.clf_fields } : {},
    ))
  }

  managed_insight_rules = merge([
    for key, rule in var.managed_insight_rules : {
      for template in rule.templates : "${key}/${template}" => { resource_arn = rule.resource_arn, template = template, enabled = rule.enabled, key = key }
    }
  ]...)
}
