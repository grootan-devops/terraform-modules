variables {
  application = "orders"
  environment = "dev"
  name        = "api"
  dashboards  = { main = { widgets = [{ text = "# Orders" }] } }
}

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region = "eu-west-1"
    }
  }

  mock_resource "aws_cloudwatch_dashboard" {
    defaults = {
      dashboard_arn = "arn:aws:cloudwatch::111122223333:dashboard/orders-dev-api"
    }
  }

  mock_resource "aws_cloudwatch_contributor_insight_rule" {
    defaults = {
      resource_arn = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock"
    }
  }

  mock_resource "aws_cloudwatch_contributor_managed_insight_rule" {
    defaults = {
      arn       = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock-managed"
      rule_name = "AWS-managed"
    }
  }
}

run "text_widget" {
  command = plan

  assert {
    condition     = aws_cloudwatch_dashboard.this["main"].dashboard_name == "orders-dev-api-main"
    error_message = "The name must be rendered."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body)) == jsonencode({ widgets = [{ type = "text", width = 12, height = 6, properties = { markdown = "# Orders" } }] })
    error_message = "A text widget has only markdown, and start is not set."
  }
}

run "metrics_defaults" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "AWS/SQS", name = "NumberOfMessagesSent" }] }]
    } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0]) == jsonencode({ type = "metric", width = 12, height = 6, properties = { metrics = [["AWS/SQS", "NumberOfMessagesSent", {}]], region = "eu-west-1", view = "timeSeries", stat = "Average", period = 300, stacked = false } })
    error_message = "A metric widget must use the Region of the provider and the defaults."
  }
}

run "metrics_all_fields" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{
        title = "Load", width = 24, height = 3, region = "us-east-1", view = "gauge", stat = "p99", period = 60, stacked = true, y_min = 0, y_max = 100
        lines = [{ value = 80, label = "Limit" }, { value = 90 }]
        metrics = [
          { namespace = "AWS/ECS", name = "CPUUtilization", dimensions = { ServiceName = "api", ClusterName = "main" }, id = "m1", label = "CPU", stat = "Maximum", period = 120, axis = "right", visible = false, region = "eu-central-1", account_id = "444455556666" },
          { expression = "m1 * 2", id = "e1", label = "Twice" },
        ]
      }]
    } }
  }

  assert {
    condition = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].properties) == jsonencode({
      title       = "Load", region = "us-east-1", view = "gauge", stat = "p99", period = 60, stacked = true
      yAxis       = { left = { min = 0, max = 100 } }
      annotations = { horizontal = [{ value = 80, label = "Limit" }, { value = 90 }] }
      metrics = [
        ["AWS/ECS", "CPUUtilization", "ClusterName", "main", "ServiceName", "api", { id = "m1", label = "CPU", stat = "Maximum", period = 120, yAxis = "right", visible = false, region = "eu-central-1", accountId = "444455556666" }],
        [{ expression = "m1 * 2", id = "e1", label = "Twice" }],
      ]
    })
    error_message = "Every field of a metric widget must reach the body."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].width == 24 && jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].height == 3
    error_message = "The size must reach the body."
  }
}

run "log_query" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ title = "Errors", log_groups = ["/orders/a", "/orders/b"], log_query = "fields @message | limit 20" }, { log_groups = ["a"], log_query = "stats count()", view = "bar", region = "us-east-1" }]
    } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0]) == jsonencode({ type = "log", width = 12, height = 6, properties = { title = "Errors", region = "eu-west-1", view = "table", query = "SOURCE '/orders/a' | SOURCE '/orders/b' | fields @message | limit 20" } })
    error_message = "The query must start with one SOURCE for each log group."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[1].properties.view == "bar" && jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[1].properties.region == "us-east-1"
    error_message = "view and region must reach a log widget."
  }
}

run "alarm_arns" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ title = "Alarms", alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"] }]
    } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0]) == jsonencode({ type = "alarm", width = 12, height = 6, properties = { title = "Alarms", alarms = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"] } })
    error_message = "An alarm widget has only a title and alarms."
  }
}

run "order_and_start" {
  command = plan

  variables {
    dashboards = { main = {
      start   = "-PT3H"
      widgets = [{ text = "a" }, { metrics = [{ namespace = "A", name = "B" }] }, { text = "c" }]
    } }
  }

  assert {
    condition     = join(",", jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[*].type) == "text,metric,text"
    error_message = "Widgets must keep their order."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).start == "-PT3H"
    error_message = "start must reach the body."
  }
}

run "one_side_of_axis" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], y_min = 0 }]
    } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].properties.yAxis) == jsonencode({ left = { min = 0 } })
    error_message = "Only y_min is set."
  }
}

run "body_json" {
  command = plan

  variables {
    dashboards = { main = {
      widgets   = []
      body_json = "{\"periodOverride\":\"inherit\",\"widgets\":[]}"
    } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body)) == jsonencode({ periodOverride = "inherit", widgets = [] })
    error_message = "body_json must be used unchanged."
  }
}

run "nulls" {
  command = plan

  variables {
    dashboards = { main = {
      widgets   = [{ title = null, region = null, view = null, metrics = [{ namespace = "A", name = "B", dimensions = null, label = null, stat = null, axis = null, visible = null }], log_groups = null, alarm_arns = null, lines = null, width = null, stat = null, period = null }]
      start     = null
      body_json = null
    } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].properties.metrics) == jsonencode([["A", "B", {}]])
    error_message = "null must behave as not set."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].width == 12
    error_message = "A null width means the default."
  }
}

run "china" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ alarm_arns = ["arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:a"] }]
    } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].type == "alarm"
    error_message = "ARNs of other partitions must work."
  }
}

run "limits" {
  command = plan

  variables {
    name = join("", [for n in range(239) : "a"])
    dashboards = { main = {
      widgets = concat([{ text = "a", width = 1, height = 1 }, { text = "a", width = 24, height = 1000 }], [for n in range(498) : { text = "a" }])
    } }
  }

  assert {
    condition     = length(aws_cloudwatch_dashboard.this["main"].dashboard_name) == 255 && length(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets) == 500
    error_message = "The highest accepted values must work."
  }
}

run "limits_in_widget" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [for n in range(500) : { namespace = "A", name = "m${n}" }] }, { alarm_arns = [for n in range(100) : "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a${n}"] }]
    } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[0].properties.metrics) == 500 && length(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets[1].properties.alarms) == 100
    error_message = "The highest accepted values must work."
  }
}

run "on" {
  state_key = "onoff"
  command   = apply

  variables {
    dashboards = { main = {
      widgets = [{ text = "a" }, { text = "b" }]
      start   = "-P7D"
    } }
  }

  assert {
    condition     = output.dashboard_arns["main"] == "arn:aws:cloudwatch::111122223333:dashboard/orders-dev-api" && output.dashboard_names["main"] == "orders-dev-api-main"
    error_message = "Both outputs must be set."
  }
}

run "off" {
  state_key = "onoff"
  command   = apply

  assert {
    condition     = length(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).widgets) == 1 && !can(jsondecode(aws_cloudwatch_dashboard.this["main"].dashboard_body).start)
    error_message = "What is removed must leave the body."
  }
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_dot" {
  command = plan

  variables {
    name = "a.b"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = join("", [for n in range(243) : "a"])
  }

  expect_failures = [var.name]
}

run "widgets_missing" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = []
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_with_body" {
  command = plan

  variables {
    dashboards = { main = {
      body_json = "{\"widgets\":[]}"
      widgets   = [{ text = "# Orders" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_too_many" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [for n in range(501) : { text = "a" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_null_entry" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [null]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_two_kinds" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a"] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_no_kind" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ title = "a" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_width_0" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", width = 0 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_width_25" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", width = 25 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_width_part" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", width = 1.5 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_height_0" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", height = 0 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_height_1001" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", height = 1001 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_height_part" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", height = 1.5 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_title_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", title = "a" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_region_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", region = "eu-west-1" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_stacked_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", stacked = true }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_stat_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", stat = "Sum" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_period_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", period = 60 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_lines_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", lines = [{ value = 1 }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_y_min_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", y_min = 1 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_y_max_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", y_max = 1 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_view_on_text" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", view = "table" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_query_without_groups" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ log_query = "limit 1" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_groups_without_query" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ text = "a", log_groups = ["a"] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_group_quote" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ log_query = "limit 1", log_groups = ["a'b"] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_view_gauge_on_logs" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ log_query = "limit 1", log_groups = ["a"], view = "gauge", }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_view" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], view = "line" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_gauge_without_max" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], view = "gauge", y_min = 0 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_gauge_without_min" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], view = "gauge", y_max = 1 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_y_order" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], y_min = 5, y_max = 5 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_period_30" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], period = 30 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_period_90" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], period = 90 }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_stat_empty" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], stat = "" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_region" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B" }], region = "Ireland" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_no_name" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_no_namespace" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ name = "B" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_empty_name" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_empty" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{}] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_expression_and_name" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ expression = "m1", name = "B" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_expression_and_namespace" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ expression = "m1", namespace = "B" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_expression_and_stat" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ expression = "m1", stat = "Sum" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_expression_and_dimensions" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ expression = "m1", dimensions = { a = "b" } }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_period" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", period = 61 }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_period_0" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", period = 0 }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_id" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", id = "M1" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_id_twice" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", id = "m1" }, { namespace = "A", name = "C", id = "m1" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_axis" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", axis = "top" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_account" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", account_id = "1" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metric_region" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [{ namespace = "A", name = "B", region = "x" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_metrics_too_many" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ metrics = [for n in range(501) : { namespace = "A", name = "m${n}" }] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_alarm_name" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ alarm_arns = ["my-alarm"] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "widgets_alarm_too_many" {
  command = plan

  variables {
    dashboards = { main = {
      widgets = [{ alarm_arns = [for n in range(101) : "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a${n}"] }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "body_json_not_json" {
  command = plan

  variables {
    dashboards = { main = {
      widgets   = []
      body_json = "{"
    } }
  }

  expect_failures = [var.dashboards]
}

run "body_json_no_widgets" {
  command = plan

  variables {
    dashboards = { main = {
      widgets   = []
      body_json = "{}"
    } }
  }

  expect_failures = [var.dashboards]
}

run "start_bad" {
  command = plan

  variables {
    dashboards = { main = {
      start   = "3h"
      widgets = [{ text = "# Orders" }]
    } }
  }

  expect_failures = [var.dashboards]
}

run "start_with_body" {
  command = plan

  variables {
    dashboards = { main = {
      widgets   = []
      body_json = "{\"widgets\":[]}"
      start     = "-PT3H"
    } }
  }

  expect_failures = [var.dashboards]
}

run "defaults" {
  command = plan

  variables {
    dashboards = {}
  }

  assert {
    condition     = length(aws_cloudwatch_dashboard.this) == 0 && length(aws_cloudwatch_contributor_insight_rule.this) == 0 && length(aws_cloudwatch_contributor_managed_insight_rule.this) == 0
    error_message = "The module creates nothing by default."
  }
}

run "insight_count_rule" {
  command = plan

  variables {
    insight_rules = { top_callers = { log_groups = ["/orders/b", "/orders/a*"], keys = ["$.ip", "$.path"] } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_contributor_insight_rule.this["top_callers"].rule_definition)) == jsonencode({ Schema = { Name = "CloudWatchLogRule", Version = 1 }, AggregateOn = "Count", LogFormat = "JSON", LogGroupNames = ["/orders/a*", "/orders/b"], Contribution = { Keys = ["$.ip", "$.path"], Filters = [] } })
    error_message = "A simple rule counts log lines."
  }

  assert {
    condition     = aws_cloudwatch_contributor_insight_rule.this["top_callers"].rule_name == "orders-dev-api-top_callers" && aws_cloudwatch_contributor_insight_rule.this["top_callers"].rule_state == "ENABLED"
    error_message = "Name and state must be right."
  }

  assert {
    condition     = aws_cloudwatch_contributor_insight_rule.this["top_callers"].tags["Name"] == "orders-dev-api-top_callers" && aws_cloudwatch_contributor_insight_rule.this["top_callers"].tags["Application"] == "orders" && aws_cloudwatch_contributor_insight_rule.this["top_callers"].tags["Environment"] == "dev" && aws_cloudwatch_contributor_insight_rule.this["top_callers"].tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags must be set."
  }
}

run "insight_every_filter" {
  command = plan

  variables {
    insight_rules = {
      a = { log_groups = ["g"], keys = ["$.ip"], sum_of = "$.bytes", filters = [{ field = "$.a", in = ["x", "y"] }, { field = "$.b", not_in = ["x"] }, { field = "$.c", starts_with = ["x"] }, { field = "$.d", greater_than = 1 }] }
      b = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", less_than = 0 }, { field = "$.b", equal_to = 2 }, { field = "$.c", not_equal_to = 3 }, { field = "$.d[0].e", is_present = false }] }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).AggregateOn == "Sum" && jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).Contribution.ValueOf == "$.bytes"
    error_message = "sum_of adds up a field."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).Contribution.Filters) == jsonencode([{ Match = "$.a", In = ["x", "y"] }, { Match = "$.b", NotIn = ["x"] }, { Match = "$.c", StartsWith = ["x"] }, { Match = "$.d", GreaterThan = 1 }])
    error_message = "Text filters must reach the rule."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_contributor_insight_rule.this["b"].rule_definition).Contribution.Filters) == jsonencode([{ Match = "$.a", LessThan = 0 }, { Match = "$.b", EqualTo = 2 }, { Match = "$.c", NotEqualTo = 3 }, { Match = "$.d[0].e", IsPresent = false }])
    error_message = "Number filters must reach the rule."
  }
}

run "insight_clf" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["ip", "4"], log_format = "CLF", clf_fields = { "1" = "ip", "7" = "bytes" }, sum_of = "bytes", filters = [{ field = "ip", is_present = true }] } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).LogFormat == "CLF" && jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).Fields == { "1" = "ip", "7" = "bytes" }
    error_message = "Fields must be set for CLF."
  }
}

run "insight_log_group_arns" {
  command = plan

  variables {
    insight_rules = { a = { log_group_arns = ["arn:aws:logs:eu-west-1:444455556666:log-group:/orders/a", "arn:aws:logs:eu-west-1:*:log-group:/orders*"], keys = ["$.ip"] } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).LogGroupARNs) == 2 && !can(jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).LogGroupNames)
    error_message = "ARNs replace names."
  }
}

run "insight_disabled" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], enabled = false } }
  }

  assert {
    condition     = aws_cloudwatch_contributor_insight_rule.this["a"].rule_state == "DISABLED"
    error_message = "A disabled rule must stay but stop."
  }
}

run "insight_managed" {
  command = plan

  variables {
    managed_insight_rules = { svc = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = ["VpcEndpointService-BytesByEndpointId-v1", "VpcEndpointService-NewConnectionsByEndpointId-v1"] }, off = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef01", templates = ["T-1"], enabled = false } }
  }

  assert {
    condition     = length(aws_cloudwatch_contributor_managed_insight_rule.this) == 3 && aws_cloudwatch_contributor_managed_insight_rule.this["svc/VpcEndpointService-BytesByEndpointId-v1"].resource_arn == "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0" && aws_cloudwatch_contributor_managed_insight_rule.this["svc/VpcEndpointService-BytesByEndpointId-v1"].template_name == "VpcEndpointService-BytesByEndpointId-v1" && aws_cloudwatch_contributor_managed_insight_rule.this["svc/VpcEndpointService-BytesByEndpointId-v1"].state == "ENABLED"
    error_message = "Each template is one rule."
  }

  assert {
    condition     = aws_cloudwatch_contributor_managed_insight_rule.this["off/T-1"].state == "DISABLED" && aws_cloudwatch_contributor_managed_insight_rule.this["off/T-1"].tags["Name"] == "orders-dev-api-off" && aws_cloudwatch_contributor_managed_insight_rule.this["off/T-1"].tags["ManagedBy"] == "Terraform"
    error_message = "State and tags must reach a managed rule."
  }
}

run "tags" {
  command = plan

  variables {
    tags          = { Team = "a", ManagedBy = "x" }
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"] } }
  }

  assert {
    condition     = aws_cloudwatch_contributor_insight_rule.this["a"].tags["Team"] == "a" && aws_cloudwatch_contributor_insight_rule.this["a"].tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags must win."
  }
}

run "insight_nulls" {
  command = plan

  variables {
    tags                  = null
    managed_insight_rules = null
    insight_rules         = { a = { log_groups = ["g"], keys = ["$.ip"], log_group_arns = null, sum_of = null, filters = null, log_format = null, clf_fields = null, enabled = null } }
  }

  assert {
    condition     = aws_cloudwatch_contributor_insight_rule.this["a"].rule_state == "ENABLED" && jsondecode(aws_cloudwatch_contributor_insight_rule.this["a"].rule_definition).AggregateOn == "Count"
    error_message = "null must behave as not set."
  }
}

run "insight_nulls_all" {
  command = plan

  variables {
    insight_rules = null
  }

  assert {
    condition     = length(aws_cloudwatch_contributor_insight_rule.this) == 0
    error_message = "null rules mean none."
  }
}

run "insight_on" {
  state_key = "insight_onoff"
  command   = apply

  variables {
    insight_rules         = { a = { log_groups = ["g"], keys = ["$.ip"] }, b = { log_groups = ["g"], keys = ["$.ip"] } }
    managed_insight_rules = { svc = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = ["T-1"] } }
  }

  assert {
    condition     = jsonencode(output.insight_rule_arns) == jsonencode({ a = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock", b = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock", "svc/T-1" = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock-managed" })
    error_message = "rule_arns must have every rule."
  }

  assert {
    condition     = jsonencode(output.insight_rule_names) == jsonencode({ a = "orders-dev-api-a", b = "orders-dev-api-b", "svc/T-1" = "AWS-managed" })
    error_message = "rule_names must have every rule."
  }
}

run "insight_off" {
  state_key = "insight_onoff"
  command   = apply

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"] } }
  }

  assert {
    condition     = join(",", keys(output.insight_rule_arns)) == "a" && join(",", keys(output.insight_rule_names)) == "a"
    error_message = "Removed rules must go and the other stay."
  }
}

run "insight_china" {
  command = plan

  variables {
    insight_rules         = { a = { log_group_arns = ["arn:aws-cn:logs:cn-north-1:111122223333:log-group:g"], keys = ["$.ip"] } }
    managed_insight_rules = { s = { resource_arn = "arn:aws-cn:ec2:cn-north-1:111122223333:vpc-endpoint-service/vpce-svc-0", templates = ["T-1"] } }
  }

  assert {
    condition     = length(aws_cloudwatch_contributor_insight_rule.this) == 1 && length(aws_cloudwatch_contributor_managed_insight_rule.this) == 1
    error_message = "Other partitions must work."
  }
}

run "insight_limits" {
  command = plan

  variables {
    name          = join("", [for n in range(114) : "a"])
    insight_rules = { ab = { log_groups = ["g"], keys = ["$.a", "$.b", "$.c", "$.d"], filters = [{ field = "$.a", in = [for n in range(10) : "v${n}"] }] } }
  }

  assert {
    condition     = length(aws_cloudwatch_contributor_insight_rule.this["ab"].rule_name) == 128
    error_message = "The highest accepted values must work."
  }
}

run "insight_definition_too_long" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = [for n in range(100) : format("%0100d", n)], keys = ["$.ip"] } }
  }

  expect_failures = [aws_cloudwatch_contributor_insight_rule.this]
}

run "insight_definition_not_ascii" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", in = ["Zürich"] }] } }
  }

  expect_failures = [aws_cloudwatch_contributor_insight_rule.this]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for n in range(47) : "k${n}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "rules_key" {
  command = plan

  variables {
    insight_rules = { "A" = { log_groups = ["g"], keys = ["$.ip"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_null_entry" {
  command = plan

  variables {
    insight_rules = { a = null }
  }

  expect_failures = [var.insight_rules]
}

run "rules_name_too_long" {
  command = plan

  variables {
    name          = join("", [for n in range(114) : "a"])
    insight_rules = { abc = { log_groups = ["g"], keys = ["$.ip"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_no_group" {
  command = plan

  variables {
    insight_rules = { a = { keys = ["$.a"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_both_groups" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], log_group_arns = ["arn:aws:logs:eu-west-1:111122223333:log-group:g"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_star_first" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["*"], keys = ["$.a"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_star_middle" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["a*b"], keys = ["$.a"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_arn" {
  command = plan

  variables {
    insight_rules = { a = { log_group_arns = ["g"], keys = ["$.a"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_format" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["1"], log_format = "XML" } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_clf_on_json" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], clf_fields = { "1" = "ip" } } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_clf_position" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["1"], log_format = "CLF", clf_fields = { "0" = "ip" } } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_clf_name" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["1"], log_format = "CLF", clf_fields = { "1" = "i p" } } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_clf_unknown_name" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["ip"], log_format = "CLF" } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_no_keys" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = [] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_keys_5" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.a", "$.b", "$.c", "$.d", "$.e"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_keys_twice" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.a", "$.a"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_key_no_dollar" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["ip"] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_sum_no_dollar" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], sum_of = "bytes" } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_filter_no_dollar" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "a", is_present = true }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_filters_5" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [for n in range(5) : { field = "$.a${n}", is_present = true }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_filter_none" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a" }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_filter_two" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", in = ["x"], equal_to = 1 }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_in_empty" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", in = [] }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_in_11" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", in = [for n in range(11) : "v${n}"] }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_not_in_empty" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", not_in = [] }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_not_in_11" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", not_in = [for n in range(11) : "v${n}"] }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_starts_with_empty" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", starts_with = [] }] } }
  }

  expect_failures = [var.insight_rules]
}

run "rules_starts_with_11" {
  command = plan

  variables {
    insight_rules = { a = { log_groups = ["g"], keys = ["$.ip"], filters = [{ field = "$.a", starts_with = [for n in range(11) : "v${n}"] }] } }
  }

  expect_failures = [var.insight_rules]
}

run "managed_rules_key" {
  command = plan

  variables {
    managed_insight_rules = { "A" = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = ["T-1"] } }
  }

  expect_failures = [var.managed_insight_rules]
}

run "managed_rules_null_entry" {
  command = plan

  variables {
    managed_insight_rules = { a = null }
  }

  expect_failures = [var.managed_insight_rules]
}

run "managed_rules_arn" {
  command = plan

  variables {
    managed_insight_rules = { a = { resource_arn = "x", templates = ["T-1"] } }
  }

  expect_failures = [var.managed_insight_rules]
}

run "managed_rules_long_arn" {
  command = plan

  variables {
    managed_insight_rules = { a = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0${join("", [for n in range(1000) : "a"])}", templates = ["T-1"] } }
  }

  expect_failures = [var.managed_insight_rules]
}

run "managed_rules_no_template" {
  command = plan

  variables {
    managed_insight_rules = { a = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = [] } }
  }

  expect_failures = [var.managed_insight_rules]
}

run "managed_rules_template" {
  command = plan

  variables {
    managed_insight_rules = { a = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = ["a b"] } }
  }

  expect_failures = [var.managed_insight_rules]
}

run "managed_rules_twice" {
  command = plan

  variables {
    managed_insight_rules = { a = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = ["T-1"] }, b = { resource_arn = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0", templates = ["T-1"] } }
  }

  expect_failures = [var.managed_insight_rules]
}

run "many_dashboards" {
  command = plan

  variables {
    dashboards = {
      first  = { widgets = [{ text = "1" }, { metrics = [{ namespace = "A", name = "B" }] }], start = "-PT3H" }
      second = { widgets = [{ metrics = [{ namespace = "C", name = "D" }] }] }
      third  = { body_json = "{\"widgets\":[]}" }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_dashboard.this) == 3 && jsondecode(aws_cloudwatch_dashboard.this["second"].dashboard_body).widgets[0].properties.metrics[0][0] == "C" && jsondecode(aws_cloudwatch_dashboard.this["first"].dashboard_body).widgets[1].properties.metrics[0][0] == "A" && !can(jsondecode(aws_cloudwatch_dashboard.this["second"].dashboard_body).start)
    error_message = "Each dashboard must have its own widgets and start."
  }
}

run "rule_beside_dashboard" {
  command = plan

  variables {
    insight_rules = { top = { log_groups = ["g"], keys = ["$.ip"] } }
  }

  assert {
    condition     = length(aws_cloudwatch_dashboard.this) == 1 && length(aws_cloudwatch_contributor_insight_rule.this) == 1
    error_message = "Dashboards and rules must work in one call."
  }
}

run "dashboards_key" {
  command = plan

  variables {
    dashboards = { Main = { widgets = [{ text = "a" }] } }
  }

  expect_failures = [var.dashboards]
}

run "dashboards_null_entry" {
  command = plan

  variables {
    dashboards = { main = null }
  }

  expect_failures = [var.dashboards]
}

run "dashboards_name_too_long" {
  command = plan

  variables {
    name       = join("", [for n in range(240) : "a"])
    dashboards = { main = { widgets = [{ text = "a" }] } }
  }

  expect_failures = [var.dashboards]
}
