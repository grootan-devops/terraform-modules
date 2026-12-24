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
  alias  = "ireland"
  region = "eu-west-1"
}

variable "crm_connection_arn" {
  description = "EventBridge connection with the login of the CRM. Make it by hand first, as the README shows."
  type        = string
  default     = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111"
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  organization_id = "o-a1b2c3d4e5"
  arn_prefix      = { for service in ["ecs", "lambda", "logs", "states"] : service => "arn:aws:${service}:us-east-1:${local.account_id}" }

  key_policy_statements = {
    for name, region in { virginia = "us-east-1", ireland = "eu-west-1" } : name => {
      events-checks-key = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:DescribeKey"]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
      }

      events-encrypts-bus = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:events:event-bus:arn", values = ["arn:aws:events:${region}:${local.account_id}:event-bus/shop-prod-orders"] }]
      }

      events-encrypts-new-bus = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = ["arn:aws:events:${region}:${local.account_id}:event-busv2/shop-prod-company/*"] }]
      }

      events-sends-to-queues = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:sqs:arn", values = ["arn:aws:sqs:${region}:${local.account_id}:shop-prod-*"] }]
      }

      events-sends-to-topics = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:${region}:${local.account_id}:shop-prod-*"] }]
      }

      events-encrypts-logs = {
        principals = { Service = ["events.amazonaws.com", "delivery.logs.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${region}:${local.account_id}:*"] }]
      }

      log-groups = {
        principals = { Service = ["logs.${region}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${region}:${local.account_id}:log-group:/aws/*/shop-prod-*"] }]
      }
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "events"
  key_policy_statements = local.key_policy_statements["virginia"]

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application           = "shop"
  environment           = "prod"
  name                  = "events"
  key_policy_statements = local.key_policy_statements["ireland"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:${local.account_id}:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "failed_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "failed-events"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }

  producers = {
    rules = "arn:aws:events:us-east-1:${local.account_id}:rule/*"
    bus   = "arn:aws:events:us-east-1:${local.account_id}:event-bus/shop-prod-orders"
  }
}

module "shipping_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shipping"
  kms_key_arn = module.kms.arn
  producers   = { paid = module.orders.arns["paid"] }
}

module "event_log" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "account-events"
  log_group_name = "/aws/events/shop-prod-account"
  kms_key_arn    = module.kms.arn

  producers = {
    events   = { service = "events.amazonaws.com", source_arns = ["arn:aws:events:us-east-1:${local.account_id}:rule/shop-prod-account-*"] }
    delivery = { service = "delivery.logs.amazonaws.com", source_arns = ["arn:aws:events:us-east-1:${local.account_id}:rule/shop-prod-account-*"] }
  }
}

module "company_bus" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "company"
  kms_key_arn = module.kms.arn
}

module "account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "account"
  tags        = { Team = "platform" }

  rules = {
    task-stopped = {
      description = "A task of the shop stopped with an error."
      pattern = jsonencode({
        source        = ["aws.ecs"]
        "detail-type" = ["ECS Task State Change"]
        detail = {
          clusterArn = ["${local.arn_prefix["ecs"]}:cluster/shop-prod"]
          lastStatus = ["STOPPED"]
          stopCode   = ["EssentialContainerExited", "TaskFailedToStart"]
        }
      })

      targets = {
        alert = {
          type = "sns"
          arn  = module.alerts.arn

          input_transformer = {
            paths    = { task = "$.detail.taskArn", reason = "$.detail.stoppedReason" }
            template = "\"The task <task> stopped: <reason>\""
          }

          dead_letter_queue = { arn = module.failed_events.arn }
        }

        log = { type = "log-group", arn = module.event_log.arn }
      }
    }

    new-image = {
      description = "Checks a new image, and then brings it to the web servers."
      pattern = jsonencode({
        source        = ["aws.ecr"]
        "detail-type" = ["ECR Image Action"]
        detail        = { "action-type" = ["PUSH"], result = ["SUCCESS"], "repository-name" = ["shop"] }
      })

      targets = {
        check = {
          type           = "ecs"
          arn            = "${local.arn_prefix["ecs"]}:cluster/shop-prod"
          pass_role_arns = ["arn:aws:iam::${local.account_id}:role/shop-prod-check-execution", "arn:aws:iam::${local.account_id}:role/shop-prod-check-task"]

          ecs = {
            task_definition_arn = "${local.arn_prefix["ecs"]}:task-definition/shop-prod-check"
            task_count          = 1
            launch_type         = "FARGATE"
            platform_version    = "LATEST"
            propagate_tags      = true
            managed_tags        = true
            tags                = { Team = "platform" }

            network = {
              subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
              security_group_ids = ["sg-0123456789abcdef0"]
            }
          }
        }

        web-servers = {
          type        = "run-command"
          arn         = "arn:aws:ssm:us-east-1:${local.account_id}:document/shop-prod-update"
          run_command = { instance_tags = { Role = ["web"] } }
        }

        scan = {
          type = "batch"
          arn  = "arn:aws:batch:us-east-1:${local.account_id}:job-queue/shop-prod"
          batch = {
            job_definition_arn = "arn:aws:batch:us-east-1:${local.account_id}:job-definition/shop-prod-scan"
            job_name           = "scan"
            attempts           = 2
          }
        }
      }
    }

    database-events = {
      description = "Brings the events of RDS to the new Custom Event Bus of the company."
      pattern     = jsonencode({ source = ["aws.rds"] })

      targets = {
        company = {
          type              = "event-bus"
          arn               = module.company_bus.arn
          kms_key_arn       = module.kms.arn
          dead_letter_queue = { arn = module.failed_events.arn }
        }
      }
    }

    bucket-reads = {
      description      = "Off until an audit needs it."
      enabled          = false
      read_only_events = true
      pattern = jsonencode({
        source        = ["aws.s3"]
        "detail-type" = ["AWS API Call via CloudTrail"]
        detail        = { eventName = [{ prefix = "Get" }] }
      })
    }
  }

  managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/shop-boundary"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["bucket-reads_failed_invocations"]
    thresholds    = { new-image_invocations = 100 }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  classic_bus = {
    description       = "Events of the orders app."
    dead_letter_queue = { arn = module.failed_events.arn }
  }

  publishers = {
    Billing = { arn = "arn:aws:iam::${local.partner_account}:role/billing", sources = ["partner.billing"] }
    Company = { organization_id = local.organization_id, sources = ["shop.stock"] }
  }

  archives = {
    paid = {
      description    = "Paid orders, to send them again after a problem."
      pattern        = jsonencode({ source = ["shop.orders"], "detail-type" = ["Paid"] })
      retention_days = 30
    }
  }

  global_endpoint = {
    description       = "Orders go to Ireland when Virginia has a problem."
    secondary_bus_arn = module.orders_ireland.bus_arn
    health_check_arn  = "arn:aws:route53:::healthcheck/11111111-1111-4111-8111-111111111111"
    replication       = true

    permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/shop-boundary"
  }

  api_destinations = {
    crm = {
      description      = "Tells the CRM about paid orders."
      connection_arn   = var.crm_connection_arn
      url              = "https://crm.example.com/customers/*/orders"
      method           = "POST"
      calls_per_second = 10
    }
  }

  rules = {
    paid = {
      description = "Starts the work for a paid order."
      pattern     = jsonencode({ source = ["shop.orders"], "detail-type" = ["Paid"] })

      targets = {
        shipping = {
          type              = "sqs"
          arn               = module.shipping_queue.arn
          input_path        = "$.detail"
          retry             = { max_age_seconds = 3600, max_attempts = 10 }
          dead_letter_queue = { arn = module.failed_events.arn }
        }

        invoice = {
          type              = "step-functions"
          arn               = "${local.arn_prefix["states"]}:stateMachine:shop-prod-invoice"
          dead_letter_queue = { arn = module.failed_events.arn }
        }

        crm = {
          type              = "api-destination"
          api_destination   = "crm"
          http              = { path_values = ["$.detail.customer"], headers = { X-Source = "shop" } }
          dead_letter_queue = { arn = module.failed_events.arn }
        }

        mail = { type = "lambda", arn = "${local.arn_prefix["lambda"]}:function:shop-prod-mail:live" }
      }
    }
  }

  bus_logs = {
    create            = true
    level             = "INFO"
    include_detail    = false
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
  }
}

module "orders_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms_ireland.arn
  classic_bus = { description = "Takes over when Virginia has a problem." }

  rules = {
    paid = {
      pattern = jsonencode({ source = ["shop.orders"], "detail-type" = ["Paid"] })
      targets = { mail = { type = "lambda", arn = "arn:aws:lambda:eu-west-1:${local.account_id}:function:shop-prod-mail:live" } }
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  bus_name    = module.orders.bus_name

  rules = {
    all-orders = {
      description = "A second team uses the same bus for its reports."
      pattern     = jsonencode({ source = ["shop.orders"] })

      targets = {
        partner-stream = {
          type        = "kinesis"
          arn         = "arn:aws:kinesis:us-east-1:${local.partner_account}:stream/orders"
          kms_key_arn = "arn:aws:kms:us-east-1:${local.partner_account}:key/11111111-1111-4111-8111-111111111111"
          kinesis     = { partition_key_path = "$.detail.customer" }
        }
      }
    }
  }

  role = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-reports-events" }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { send-events = { json = module.orders.publisher_policy_json } }
}
