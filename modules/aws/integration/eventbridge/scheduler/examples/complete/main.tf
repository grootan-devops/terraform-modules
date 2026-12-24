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

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "schedules"

  service_principals = {
    scheduler = {
      service         = "scheduler.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }

    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "schedule-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:${local.account_id}:alarm:*" }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "jobs"
  kms_key_arn = module.kms.arn
}

module "failed_runs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "failed-runs"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }
}

module "housekeeping" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "housekeeping"
  tags        = { Team = "platform" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  schedules = {
    sync-stock = {
      description             = "Asks the warehouse for its stock."
      expression              = "rate(15 minutes)"
      start_date              = "2027-01-01T00:00:00Z"
      flexible_window_minutes = 5
      retry                   = { max_age_seconds = 900, max_attempts = 3 }
      dead_letter_queue       = { arn = module.failed_runs.arn, kms_key_arn = module.kms.arn }

      target = {
        type        = "sqs"
        arn         = module.jobs.arn
        kms_key_arn = module.kms.arn
        input       = jsonencode({ job = "sync-stock", planned = "<aws.scheduler.scheduled-time>" })
      }
    }

    daily-report = {
      description       = "Sales of the day before, at 6 in Berlin, in summer and winter."
      expression        = "cron(0 6 ? * MON-FRI *)"
      timezone          = "Europe/Berlin"
      dead_letter_queue = { arn = module.failed_runs.arn, kms_key_arn = module.kms.arn }

      target = {
        type  = "step-functions"
        arn   = "arn:aws:states:us-east-1:${local.account_id}:stateMachine:shop-prod-report"
        input = jsonencode({ kind = "day" })
      }
    }

    clean-up = {
      description = "Deletes old carts."
      expression  = "cron(30 2 * * ? *)"

      target = {
        type           = "ecs"
        arn            = "arn:aws:ecs:us-east-1:${local.account_id}:cluster/shop-prod"
        pass_role_arns = ["arn:aws:iam::${local.account_id}:role/shop-prod-clean-up-execution", "arn:aws:iam::${local.account_id}:role/shop-prod-clean-up-task"]
        input          = jsonencode({ containerOverrides = [{ name = "app", command = ["bin/clean-up", "--carts"] }] })

        ecs = {
          task_definition_arn = "arn:aws:ecs:us-east-1:${local.account_id}:task-definition/shop-prod-clean-up"
          task_count          = 1
          launch_type         = "FARGATE"
          platform_version    = "LATEST"
          propagate_tags      = true

          network = {
            subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
            security_group_ids = ["sg-0123456789abcdef0"]
          }
        }
      }
    }

    stop-test-database = {
      description = "Saves cost at night. Any AWS API call works like this."
      expression  = "cron(0 20 * * ? *)"

      target = {
        type  = "universal"
        input = jsonencode({ DbInstanceIdentifier = "shop-test" })

        universal = {
          service       = "rds"
          action        = "stopDBInstance"
          iam_actions   = ["rds:StopDBInstance"]
          iam_resources = ["arn:aws:rds:us-east-1:${local.account_id}:db:shop-test"]
        }
      }
    }

    day-started = {
      description = "An event for every rule that wants it."
      expression  = "cron(0 0 * * ? *)"

      target = {
        type  = "event-bus"
        arn   = "arn:aws:events:us-east-1:${local.account_id}:event-bus/default"
        event = { source = "shop.clock", detail_type = "Day started" }
        input = "{}"
      }
    }

    campaign = {
      description             = "One time only."
      expression              = "at(2027-11-26T00:00:00)"
      timezone                = "America/New_York"
      enabled                 = true
      delete_after_completion = false
      target                  = { type = "lambda", arn = "arn:aws:lambda:us-east-1:${local.account_id}:function:shop-prod-campaign:live", input = jsonencode({ start = true }) }
    }
  }

  managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/shop-boundary"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["throttled_invocations"]
    thresholds    = { target_errors = 5 }
  }
}

module "partner_reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reports"
  encryption  = "aws_key"
  role        = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-partner-reports" }

  schedules = {
    monthly = {
      expression = "cron(0 4 1 * ? *)"
      target     = { type = "event-bus", arn = "arn:aws:events:us-east-1:${local.partner_account}:event-bus/reports", event = { source = "shop.reports", detail_type = "Month closed" }, input = "{}" }
    }
  }
}
