provider "aws" {}

variables {
  application = "dashboard-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_log_group" {
  state_key = "log_group"

  module {
    source = "../log-group"
  }

  variables {
    log_group_name = "/dashboard-sbx/test"
    encryption     = "aws_key"
  }
}

run "every_kind" {
  variables {
    dashboards = {
      widgets = {
        start = "-PT3H"
        widgets = [
          { text = "# Sandbox test" },
          {
            title = "Metrics"
            y_min = 0
            lines = [{ value = 80, label = "Limit" }]
            metrics = [
              { id = "m1", namespace = "AWS/EC2", name = "CPUUtilization", dimensions = { InstanceId = "i-0123456789abcdef0" }, stat = "p99", period = 60, axis = "right", visible = false },
              { id = "e1", expression = "m1 * 2", label = "Twice" },
            ]
          },
          { title = "Gauge", view = "gauge", y_min = 0, y_max = 100, metrics = [{ namespace = "AWS/EC2", name = "CPUUtilization" }] },
          { title = "Rule", metrics = [{ expression = "INSIGHT_RULE_METRIC('dashboard-sbx-dev-test-count', 'MaxContributorValue')" }] },
          { title = "Logs", log_groups = [run.setup_log_group.name], log_query = "fields @message | limit 20" },
        ]
      }

      json = {
        body_json = "{\"periodOverride\":\"inherit\",\"widgets\":[{\"type\":\"text\",\"width\":6,\"height\":3,\"properties\":{\"markdown\":\"Sandbox test\"}}]}"
      }
    }

    insight_rules = {
      count = {
        log_groups = [run.setup_log_group.name]
        keys       = ["$.ip", "$.list[0].name"]
        filters = [
          { field = "$.a", in = ["x"] },
          { field = "$.b", not_in = ["x"] },
          { field = "$.c", starts_with = ["x"] },
          { field = "$.d", is_present = true },
        ]
      }

      sum = {
        log_groups = ["/dashboard-sbx/*"]
        keys       = ["$.ip"]
        sum_of     = "$.bytes"
        filters = [
          { field = "$.a", greater_than = 1 },
          { field = "$.b", less_than = 9 },
          { field = "$.c", equal_to = 5 },
          { field = "$.d", not_equal_to = 5 },
        ]
      }

      clf = {
        log_groups = [run.setup_log_group.name]
        log_format = "CLF"
        clf_fields = { "1" = "ip" }
        keys       = ["ip"]
        enabled    = false
      }
    }
  }

  assert {
    condition     = length([for arn in values(output.dashboard_arns) : arn if can(regex("^arn:[^:]+:cloudwatch::[0-9]{12}:dashboard/dashboard-sbx-dev-test-", arn))]) == 2
    error_message = "CloudWatch must accept a text, metric, gauge, rule and log widget, and body_json."
  }

  assert {
    condition     = length([for arn in values(output.insight_rule_arns) : arn if can(regex(":insight-rule/dashboard-sbx-dev-test-", arn))]) == 3
    error_message = "CloudWatch must accept a counting, a summing and a CLF rule."
  }
}
