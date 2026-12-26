terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "monitoring"

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }

  subscriptions = {
    chat = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-chat" }
  }
}

module "api_log" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "api"
  log_group_name    = "/orders/prod/api"
  kms_key_arn       = module.kms.arn
  retention_in_days = 90

  metric_filters = {
    errors = {
      pattern          = "{ $.level = \"ERROR\" }"
      metric_name      = "ErrorCount"
      metric_namespace = "Orders/Api"
      metric_value     = "1"
      default_value    = 0
      unit             = "Count"
    }
  }
}

module "web_log" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "web"
  log_group_name    = "/orders/prod/web"
  kms_key_arn       = module.kms.arn
  retention_in_days = 90
}

module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "api"
  sns_topic_arn = module.alerts.arn

  alarms = {
    log_errors = {
      description         = "The API logs errors. Open the dashboard orders-prod-api-logs."
      namespace           = "Orders/Api"
      metric_name         = "ErrorCount"
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      treat_missing_data  = "notBreaching"
    }

    one_customer_fails = {
      description         = "One customer has more than 100 failed requests in 5 minutes. Look at the rule failed_requests."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 100
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
      metric_queries = {
        top = {
          expression  = "INSIGHT_RULE_METRIC('${module.dashboard.insight_rule_names["failed_requests"]}', 'MaxContributorValue')"
          period      = 300
          return_data = true
        }
      }
    }
  }
}

module "dashboard" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/dashboard?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"

  tags = {
    CostCenter = "1234"
  }

  dashboards = {
    overview = {
      start = "-PT6H"

      widgets = [
        {
          text   = "# Orders API\nErrors? Read the [runbook](https://wiki.example.com/orders)."
          width  = 24
          height = 2
        },
        {
          title      = "Alarms"
          alarm_arns = values(module.alarms.alarm_arns)
          width      = 24
          height     = 3
        },
        {
          title  = "Errors in percent"
          stat   = "Sum"
          period = 60
          y_min  = 0
          lines  = [{ value = 5, label = "Limit" }]
          metrics = [
            { id = "errors", namespace = "AWS/ApplicationELB", name = "HTTPCode_Target_5XX_Count", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" }, visible = false },
            { id = "requests", namespace = "AWS/ApplicationELB", name = "RequestCount", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" }, visible = false },
            { expression = "100 * errors / requests", label = "Errors" },
          ]
        },
        {
          title = "Response time and requests"
          metrics = [
            { namespace = "AWS/ApplicationELB", name = "TargetResponseTime", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" }, stat = "p50", label = "Half of the requests" },
            { namespace = "AWS/ApplicationELB", name = "TargetResponseTime", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" }, stat = "p99", label = "99 percent" },
            { namespace = "AWS/ApplicationELB", name = "RequestCount", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" }, stat = "Sum", period = 60, label = "Requests", axis = "right" },
          ]
        },
        {
          title   = "Orders today"
          view    = "singleValue"
          stat    = "Sum"
          period  = 86400
          width   = 6
          metrics = [{ namespace = "Orders", name = "OrdersPlaced" }]
        },
        {
          title   = "CPU now"
          view    = "gauge"
          y_min   = 0
          y_max   = 100
          width   = 6
          metrics = [{ namespace = "AWS/ECS", name = "CPUUtilization", dimensions = { ClusterName = "orders-prod", ServiceName = "api" } }]
        },
        {
          title   = "Answers by kind"
          view    = "timeSeries"
          stat    = "Sum"
          stacked = true
          metrics = [
            { namespace = "AWS/ApplicationELB", name = "HTTPCode_Target_2XX_Count", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" } },
            { namespace = "AWS/ApplicationELB", name = "HTTPCode_Target_4XX_Count", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" } },
            { namespace = "AWS/ApplicationELB", name = "HTTPCode_Target_5XX_Count", dimensions = { LoadBalancer = "app/orders-prod/0123456789abcdef" } },
          ]
        },
        {
          title  = "Queues in three places"
          view   = "table"
          stat   = "Maximum"
          region = "us-east-1"
          metrics = [
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "orders-prod-api" }, label = "Here" },
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "orders-prod-api" }, region = "us-west-2", label = "Second Region" },
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "partner-prod-import" }, account_id = "444455556666", label = "Partner account" },
          ]
        },
      ]
    }

    logs = {
      start = "-PT3H"

      widgets = [
        {
          title   = "Errors in the log"
          view    = "bar"
          stat    = "Sum"
          metrics = [{ namespace = "Orders/Api", name = "ErrorCount" }]
        },
        {
          title   = "Failed requests of the worst customer"
          metrics = [{ expression = "INSIGHT_RULE_METRIC('${module.dashboard.insight_rule_names["failed_requests"]}', 'MaxContributorValue')", label = "Failed requests" }]
        },
        {
          title      = "Log lines by level"
          view       = "pie"
          log_groups = [module.api_log.name]
          log_query  = "stats count(*) by level"
        },
        {
          title      = "Log lines over time"
          view       = "timeSeries"
          log_groups = [module.api_log.name, module.web_log.name]
          log_query  = "stats count(*) by bin(5m)"
        },
        {
          title      = "Last errors"
          width      = 24
          log_groups = [module.api_log.name]
          log_query  = "fields @timestamp, @message | filter level = 'ERROR' | sort @timestamp desc | limit 20"
        },
      ]
    }

    functions = {
      body_json = jsonencode({
        variables = [
          { type = "property", property = "FunctionName", inputType = "select", id = "function", label = "Function", visible = true, search = "{AWS/Lambda,FunctionName} MetricName=\"Errors\"", populateFrom = "FunctionName" },
        ]
        widgets = [
          {
            type       = "metric"
            x          = 0
            y          = 0
            width      = 24
            height     = 6
            properties = { title = "Errors", region = "us-east-1", stat = "Sum", period = 300, metrics = [["AWS/Lambda", "Errors", "FunctionName", "orders-prod-import"]] }
          },
        ]
      })
    }
  }

  insight_rules = {
    failed_requests = {
      log_groups = [module.api_log.name]
      keys       = ["$.customerId", "$.path"]
      filters = [
        { field = "$.status", greater_than = 499 },
        { field = "$.path", not_in = ["/health"] },
        { field = "$.customerId", is_present = true },
      ]
    }

    bytes_by_customer = {
      log_groups = ["/orders/prod/*"]
      log_format = "JSON"
      keys       = ["$.customerId"]
      sum_of     = "$.bytesSent"
      filters = [
        { field = "$.method", in = ["GET", "POST"] },
        { field = "$.path", starts_with = ["/orders", "/invoices"] },
        { field = "$.status", less_than = 400 },
        { field = "$.bytesSent", not_equal_to = 0 },
      ]
    }

    pages_not_found = {
      log_groups = [module.web_log.name]
      log_format = "CLF"
      clf_fields = { "5" = "request", "6" = "status" }
      keys       = ["request"]
      filters    = [{ field = "status", equal_to = 404 }]
    }

    partner_calls = {
      log_group_arns = ["arn:aws:logs:us-east-1:444455556666:log-group:/partner/prod/import"]
      keys           = ["$.operation"]
      enabled        = false
    }
  }

  managed_insight_rules = {
    partner_service = {
      resource_arn = "arn:aws:ec2:us-east-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0"
      templates    = ["VpcEndpointService-BytesByEndpointId-v1", "VpcEndpointService-NewConnectionsByEndpointId-v1"]
      enabled      = true
    }
  }
}

output "dashboard_names" {
  description = "Name of each dashboard, by key."
  value       = module.dashboard.dashboard_names
}

output "insight_rule_names" {
  description = "Name of each insight rule, by key."
  value       = module.dashboard.insight_rule_names
}
