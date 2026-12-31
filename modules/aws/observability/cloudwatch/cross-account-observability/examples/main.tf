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

provider "aws" {
  alias  = "orders"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "payments"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::777788889999:role/terraform"
  }
}

provider "aws" {
  alias  = "security"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::222233334444:role/terraform"
  }
}

module "monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"
  tags        = { Team = "platform" }

  sink = {
    allowed_sources = [
      "o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/",
      "777788889999",
    ]
    share = ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"]
  }
}

module "security_monitoring" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.security }

  application = "security"
  environment = "prod"
  name        = "monitoring"

  sink = {
    allowed_sources = ["o-a1b2c3d4e5"]
    share           = ["logs"]
  }
}

module "orders" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.orders }

  application = "orders"
  environment = "prod"
  name        = "monitoring"
  tags        = { Team = "orders" }

  links = {
    platform = {
      sink_arn         = module.monitoring.sink_arn
      share            = ["metrics", "logs", "traces", "application_signals"]
      account_label    = "$AccountName"
      log_group_filter = "LogGroupName LIKE '/orders/%' OR LogGroupName LIKE '/aws/lambda/orders-%'"
      metric_filter    = "Namespace NOT IN ('AWS/Usage', 'AWS/Billing')"
    }

    security = {
      sink_arn         = module.security_monitoring.sink_arn
      share            = ["logs"]
      log_group_filter = "LogGroupName LIKE '/orders/audit%'"
    }
  }
}

module "payments" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.payments }

  application = "payments"
  environment = "prod"
  name        = "monitoring"

  links = {
    platform = {
      sink_arn      = module.monitoring.sink_arn
      account_label = "payments"
    }
  }
}

module "dashboard" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/dashboard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "accounts"

  dashboards = {
    queues = {
      widgets = [
        {
          title = "Messages waiting in every account"
          metrics = [
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "orders-prod-api" }, account_id = "444455556666", label = "Orders", stat = "Maximum" },
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "payments-prod-api" }, account_id = "777788889999", label = "Payments", stat = "Maximum" },
          ]
        },
      ]
    }
  }
}

module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "platform"
  environment   = "prod"
  name          = "accounts"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:platform-prod-alerts"

  alarms = {
    orders_function_errors = {
      description         = "The function of the orders account fails. Look at its logs in the monitoring account."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"

      metric_queries = {
        errors = {
          account_id  = "444455556666"
          namespace   = "AWS/Lambda"
          metric_name = "Errors"
          dimensions  = { FunctionName = "orders-prod-api" }
          stat        = "Sum"
          period      = 300
          return_data = true
        }
      }
    }
  }
}

output "sink_arn" {
  description = "Sink for more accounts of the organization."
  value       = module.monitoring.sink_arn
}

output "link_arns" {
  description = "Links of the orders account."
  value       = module.orders.link_arns
}

module "log_archive" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.security }

  application = "security"
  environment = "prod"
  name        = "archive"

  log_receivers = {
    apps = {
      target_arn       = "arn:aws:firehose:us-east-1:222233334444:deliverystream/security-prod-logs"
      account_ids      = ["777788889999"]
      organization_ids = ["o-a1b2c3d4e5", "o-f6g7h8i9j0"]
    }
  }

  receiver_role = { permissions_boundary_arn = "arn:aws:iam::222233334444:policy/security-boundary" }

  central_logs = {
    functions = {
      from           = ["o-a1b2c3d4e5"]
      from_regions   = ["us-east-1", "eu-west-1"]
      log_groups     = "LogGroupName LIKE '/aws/lambda%'"
      log_group_name = "/central/$${source.accountId}/$${source.region}/$${source.logGroup}"
      kms_key_arn    = "arn:aws:kms:us-east-1:222233334444:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }
}
