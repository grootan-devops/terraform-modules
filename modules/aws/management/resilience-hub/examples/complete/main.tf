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
  alias  = "data"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "resilience"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/fis/orders-prod-app/failure-tests"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-resilience-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "resilience-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "stop_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "failure-tests"
  sns_topic_arn = module.alerts.arn

  alarms = {
    errors = {
      description         = "Customers see errors. A running failure test stops by itself."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "HTTPCode_Target_5XX_Count"
      dimensions          = { LoadBalancer = "app/orders-prod-api/0a1b2c3d4e5f6a7b" }
      statistic           = "Sum"
      period              = 60
      evaluation_periods  = 3
      comparison_operator = "GreaterThanThreshold"
      threshold           = 100
      treat_missing_data  = "notBreaching"
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "failure-test-reports"
  kms_key_arn = module.kms.arn

  logging = {
    create = true
    s3     = { target_bucket = "orders-prod-access-logs-0a1b2c3d" }
  }

  lifecycle_configuration = {
    rules = {
      delete-old-reports = {
        expiration = { days = 365 }
      }
    }
  }
}

module "resilience" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resilience-hub?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"
  tags        = { Team = "sre" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  policies = {
    tier1 = {
      description             = "Customers notice at once when it is down"
      availability_target     = 99.95
      minutes_between_backups = 60
      multi_az                = { approach = "ACTIVE_ACTIVE", rpo_minutes = 0, rto_minutes = 5 }
      multi_region            = { approach = "WARM_STANDBY", rpo_minutes = 15, rto_minutes = 60 }
      share_with_organization = false
    }

    tier3 = {
      minutes_between_backups = 1440
      multi_az                = { approach = "BACKUP_AND_RESTORE", rpo_minutes = 1440, rto_minutes = 480 }
    }
  }

  systems = {
    shop = {
      description               = "The web shop"
      share_with_other_accounts = true

      user_journeys = {
        path-to-purchase = { description = "From the product to the paid order", policy = "tier1" }
        order-history    = { policy = "tier3" }
      }
    }
  }

  services = {
    api = {
      description          = "Takes orders and payments"
      regions              = ["us-east-1", "us-west-2"]
      policy               = "tier1"
      systems              = { shop = ["path-to-purchase", "order-history"] }
      dependency_discovery = true
      source_kms_key_arns  = ["arn:aws:kms:us-east-1:111122223333:key/9f8e7d6c-5b4a-4c3d-8e2f-1a0b9c8d7e6f"]

      sources = {
        by-tag    = { tags = { Application = ["orders"], Environment = ["prod"] } }
        terraform = { terraform_state_url = "s3://platform-prod-terraform-state/orders/prod.tfstate" }
        design    = { design_file_url = "s3://orders-prod-docs/architecture.md" }
        stack     = { cloudformation_stack_arn = "arn:aws:cloudformation:us-east-1:111122223333:stack/orders-prod/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d" }

        cluster = {
          eks = {
            cluster_arn       = "arn:aws:eks:us-east-1:111122223333:cluster/orders-prod"
            namespaces        = ["orders"]
            match_labels      = { app = "api" }
            match_expressions = [{ key = "track", operator = "NOT_IN", values = ["canary"] }]
          }
        }
      }

      functions = {
        take-order = { description = "Stores the order and starts the payment" }
        send-mail  = { primary = false }
      }

      assertions = {
        traffic = "Normal traffic is 200 requests a second, and 2,000 during a sale."
        data    = "Losing a paid order is not acceptable."
      }

      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/orders-prod-resilience-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/orders-prod-boundary"

      other_account_roles = {
        data = {
          role_arn    = "arn:aws:iam::444455556666:role/data-prod-resilience-hub"
          external_id = "orders-prod-app-api-444455556666"
        }
      }
    }

    reports = {
      regions   = ["us-east-1"]
      policy    = "tier3"
      role_name = "orders-prod-resilience"
      sources   = { by-tag = { tags = { Application = ["reports"] } } }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["reports_multi_az"]
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["assessment", "dependency", "test"]
      enabled       = true
    }
  }

  failure_tests = {
    zone-outage = {
      description     = "One Availability Zone loses its power for 30 minutes"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      ready_made      = { type = "ZONE_OUTAGE", zone = "us-east-1a", minutes = 30, tags = { Application = "orders", Environment = "prod" } }
    }

    region-disconnect = {
      description     = "us-west-2 cannot be reached for an hour"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      ready_made      = { type = "REGION_DISCONNECT", region = "us-west-2", minutes = 60, tags = { Application = "orders", Environment = "prod" } }
    }

    payments-down = {
      description     = "The payment provider does not answer for 10 minutes"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      ready_made      = { type = "DEPENDENCY_OUTAGE", dependencies = ["api.payments.example.com"], minutes = 10, tags = { Application = "orders", Environment = "prod" } }
      schedule        = { expression = "cron(0 10 ? * TUE#1 *)", timezone = "Europe/Berlin", enabled = true }
    }

    busy-day = {
      description              = "Half of the tasks stop, then the database fails over while the pods are slow"
      stop_alarm_arns          = [module.stop_alarms.alarm_arns["errors"]]
      run_without_stop_alarm   = false
      skip_missing_targets     = false
      lambda_config_arn        = "arn:aws:s3:::orders-prod-fault-config/faults/"
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/orders-prod-test-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/orders-prod-boundary"

      actions = {
        stop-tasks = {
          id                = "aws:ecs:stop-task"
          description       = "Half of the tasks of the API stop"
          target_parameters = { cluster = "orders-prod", service = "api" }
          choose            = "PERCENT(50)"
        }

        recover = {
          id          = "aws:fis:wait"
          parameters  = { duration = "PT5M" }
          start_after = ["stop-tasks"]
        }

        failover-database = {
          id            = "aws:rds:failover-db-cluster"
          resource_arns = ["arn:aws:rds:us-east-1:111122223333:cluster:orders-prod"]
          start_after   = ["recover"]
        }

        slow-pods = {
          id                = "aws:eks:pod-network-latency"
          choose            = "ALL"
          target_parameters = { clusterIdentifier = "orders-prod", namespace = "orders", selectorType = "labelSelector", selectorValue = "app=api" }
          parameters        = { duration = "PT10M", delayMilliseconds = "500", kubernetesServiceAccount = "failure-tests" }
          start_after       = ["recover"]
        }

        fail-functions = {
          id          = "aws:lambda:invocation-error"
          tags        = { Application = "orders", Environment = "prod" }
          parameters  = { duration = "PT10M", invocationPercentage = "20", preventExecution = "true" }
          start_after = ["recover"]
        }
      }

      report = {
        bucket_name    = module.reports.name
        prefix         = "failure-tests"
        kms_key_arn    = module.kms.arn
        dashboard_arn  = "arn:aws:cloudwatch::111122223333:dashboard/orders-prod"
        minutes_before = 10
        minutes_after  = 30
      }
    }

    data-servers = {
      description     = "One server of the data account restarts"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]

      actions = {
        restart = {
          id      = "aws:ec2:reboot-instances"
          tags    = { Application = "data", Environment = "prod" }
          filters = { "State.Name" = ["running"] }
        }
      }

      other_account_roles = {
        data = { role_arn = "arn:aws:iam::444455556666:role/data-prod-failure-tests", description = "Data account" }
      }
    }

    own-role = {
      description     = "A script of your own, with your own role"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      role            = { arn = "arn:aws:iam::111122223333:role/orders-prod-failure-tests" }

      actions = {
        script = {
          id         = "aws:ssm:start-automation-execution"
          parameters = { documentArn = "arn:aws:ssm:us-east-1:111122223333:document/orders-prod-restore-backup", maxDuration = "PT1H" }
        }
      }
    }
  }

  failure_test_logs = { create = true, retention_in_days = 30 }
  safety_lever      = { stop_all = false, reason = "Failure tests are allowed" }
}

module "data_account_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.data }

  application         = "data"
  environment         = "prod"
  name                = "resilience-hub"
  trusted_services    = ["resiliencehub.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/AWSResilienceHubV2AssessmentExecutionPolicy"]

  trusted_principals = {
    orders = {
      arns        = [module.resilience.role_arns["api"]]
      external_id = "orders-prod-app-api-444455556666"
    }
  }
}

module "data_failure_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.data }

  application = "data"
  environment = "prod"
  name        = "failure-tests"

  trusted_principals = {
    orders = { arns = [module.resilience.failure_test_role_arns["data-servers"]] }
  }

  inline_policies = {
    faults = { statements = module.resilience.failure_test_statements["data-servers"] }
  }
}

output "failure_test_ids" {
  description = "Failure tests, to start them."
  value       = module.resilience.failure_test_ids
}

output "service_arns" {
  description = "Services, to start an assessment."
  value       = module.resilience.service_arns
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.resilience.alarm_arns
}
