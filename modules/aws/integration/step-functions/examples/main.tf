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
  region = local.region
}

variable "old_version" {
  description = "Number of the version that is live now, while a new one gets 10 percent of the orders. null sends all orders to the newest version."
  type        = number
  default     = null
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-order-flow-alerts"
  function_prefix = "arn:aws:lambda:${local.region}:${local.account_id}:function"
  table_arn       = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-orders"
  payment_api     = "arn:aws:events:${local.region}:${local.account_id}:connection/payment-api/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  partner_role    = "arn:aws:iam::${local.partner_account}:role/book-shipping"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "order-flow"

  key_policy_statements = {
    log-groups = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/step-functions/shop-prod-*"]
      }]
    }
  }

  service_principals = {
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:aws:logs:${local.region}:${local.account_id}:*" }
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "order-flow-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "invoices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "invoices"
  kms_key_arn = module.kms.arn
}

module "validate_order" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "validate-order"
  type             = "EXPRESS"
  encryption       = "customer_key"
  kms_key_arn      = module.kms.arn
  publish_versions = true

  definition = jsonencode({
    StartAt = "Validate"

    States = {
      Validate = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        Parameters = { FunctionName = "${local.function_prefix}:validate-order", "Payload.$" = "$" }
        Retry      = [{ ErrorEquals = ["Lambda.TooManyRequestsException", "Lambda.ServiceException"], MaxAttempts = 3, BackoffRate = 2 }]
        End        = true
      }
    }
  })

  access = {
    functions = ["${local.function_prefix}:validate-order"]
  }

  execution_logs = { create = true, level = "ERROR" }
}

module "order_flow" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application                       = "shop"
  environment                       = "prod"
  name                              = "order-flow"
  tags                              = { Team = "orders" }
  type                              = "STANDARD"
  encryption                        = "customer_key"
  kms_key_arn                       = module.kms.arn
  kms_data_key_reuse_period_seconds = 900
  managed_policy_arns               = ["arn:aws:iam::${local.account_id}:policy/read-price-list"]
  permissions_boundary_arn          = "arn:aws:iam::${local.account_id}:policy/workload-boundary"
  tracing_enabled                   = true
  activities                        = ["check-fraud"]

  definition = jsonencode({
    Comment        = "Takes one order from payment to delivery."
    QueryLanguage  = "JSONata"
    StartAt        = "ValidateOrder"
    TimeoutSeconds = 172800

    States = {
      ValidateOrder = {
        Type      = "Task"
        Resource  = "arn:aws:states:::aws-sdk:sfn:startSyncExecution"
        Arguments = { StateMachineArn = module.validate_order.arn, Input = "{% $string($states.input) %}" }
        Assign    = { order = "{% $states.input %}", check = "{% $states.result.Status %}" }
        Next      = "IsValid"
      }

      IsValid = {
        Type    = "Choice"
        Choices = [{ Condition = "{% $check = 'SUCCEEDED' %}", Next = "CheckFraud" }]
        Default = "Failed"
      }

      CheckFraud = {
        Type             = "Task"
        Resource         = module.order_flow.activity_arns["check-fraud"]
        Arguments        = "{% $order %}"
        HeartbeatSeconds = 300
        TimeoutSeconds   = 86400
        Next             = "ChargeCard"
      }

      ChargeCard = {
        Type     = "Task"
        Resource = "arn:aws:states:::http:invoke"
        Arguments = {
          ApiEndpoint      = "https://api.example.com/payments"
          Method           = "POST"
          InvocationConfig = { ConnectionArn = local.payment_api }
          RequestBody      = { order = "{% $order.id %}", amount = "{% $order.amount %}" }
        }
        Catch = [{ ErrorEquals = ["States.ALL"], Next = "PaymentFailed" }]
        Next  = "SaveOrder"
      }

      SaveOrder = {
        Type     = "Task"
        Resource = "arn:aws:states:::dynamodb:putItem"
        Arguments = {
          TableName = "shop-prod-orders"
          Item      = { id = { S = "{% $order.id %}" }, state = { S = "paid" } }
        }
        Next = "MakeInvoice"
      }

      MakeInvoice = {
        Type     = "Task"
        Resource = "arn:aws:states:::ecs:runTask.sync"
        Arguments = {
          LaunchType           = "FARGATE"
          Cluster              = "arn:aws:ecs:${local.region}:${local.account_id}:cluster/shop-prod"
          TaskDefinition       = "arn:aws:ecs:${local.region}:${local.account_id}:task-definition/make-invoice"
          NetworkConfiguration = { AwsvpcConfiguration = { Subnets = ["subnet-0123456789abcdef0"], AssignPublicIp = "DISABLED" } }
        }
        Next = "SendInvoice"
      }

      SendInvoice = {
        Type      = "Task"
        Resource  = "arn:aws:states:::sqs:sendMessage"
        Arguments = { QueueUrl = module.invoices.url, MessageBody = { order = "{% $order.id %}" } }
        Next      = "BookShipping"
      }

      BookShipping = {
        Type        = "Task"
        Resource    = "arn:aws:states:::lambda:invoke"
        Credentials = { RoleArn = local.partner_role }
        Arguments   = { FunctionName = "arn:aws:lambda:${local.region}:${local.partner_account}:function:book-shipping", Payload = "{% $order %}" }
        Next        = "TellOthers"
      }

      TellOthers = {
        Type     = "Task"
        Resource = "arn:aws:states:::events:putEvents"
        Arguments = {
          Entries = [{ Source = "shop.orders", DetailType = "OrderPaid", EventBusName = "default", Detail = { order = "{% $order.id %}" } }]
        }
        Next = "UpdateStock"
      }

      UpdateStock = {
        Type  = "Map"
        Items = "{% $order.items %}"
        ItemProcessor = {
          ProcessorConfig = { Mode = "DISTRIBUTED", ExecutionType = "EXPRESS" }
          StartAt         = "Reserve"
          States = {
            Reserve = {
              Type      = "Task"
              Resource  = "arn:aws:states:::lambda:invoke"
              Arguments = { FunctionName = "${local.function_prefix}:reserve-item:live", Payload = "{% $states.input %}" }
              End       = true
            }
          }
        }
        MaxConcurrency = 20
        Next           = "WriteReport"
      }

      WriteReport = {
        Type      = "Task"
        Resource  = "arn:aws:states:::glue:startJobRun.sync"
        Arguments = { JobName = "order-report" }
        End       = true
      }

      PaymentFailed = {
        Type      = "Task"
        Resource  = "arn:aws:states:::sns:publish"
        Arguments = { TopicArn = module.alerts.arn, Message = "{% 'Payment failed for order ' & $order.id %}" }
        Next      = "Failed"
      }

      Failed = { Type = "Fail", Error = "OrderFailed" }
    }
  })

  access = {
    functions       = ["${local.function_prefix}:reserve-item:live"]
    state_machines  = [module.validate_order.arn]
    queues          = [module.invoices.arn]
    topics          = [module.alerts.arn]
    tables          = [local.table_arn]
    event_buses     = ["arn:aws:events:${local.region}:${local.account_id}:event-bus/default"]
    assume_roles    = [local.partner_role]
    kms_keys        = [module.kms.arn]
    distributed_map = true

    ecs_tasks = [{
      cluster_arn         = "arn:aws:ecs:${local.region}:${local.account_id}:cluster/shop-prod"
      task_definition_arn = "arn:aws:ecs:${local.region}:${local.account_id}:task-definition/make-invoice"
      role_arns           = ["arn:aws:iam::${local.account_id}:role/make-invoice", "arn:aws:iam::${local.account_id}:role/make-invoice-execution"]
    }]

    http_endpoints = {
      Payments = {
        url            = "https://api.example.com/payments"
        methods        = ["POST"]
        connection_arn = local.payment_api
      }
    }
  }

  policy_statements = {
    RunReport = {
      effect    = "Allow"
      actions   = ["glue:BatchStopJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:StartJobRun"]
      resources = ["arn:aws:glue:${local.region}:${local.account_id}:job/order-report"]
      conditions = [
        { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
      ]
    }
  }

  publish_versions = true

  aliases = {
    live = {
      description   = "What the shop starts."
      percent       = var.old_version == null ? 100 : 10
      other_version = var.old_version
    }

    first = { version = 1 }
  }

  execution_logs = {
    create            = true
    level             = "ALL"
    include_data      = false
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["throttled"]
    thresholds    = { failed = 5, slow = 3600 }
  }

  alerts = {
    problems = {
      sns_topic_arn = module.alerts.arn
      events        = ["aborted", "failed", "timed_out"]
      enabled       = true
    }
  }
}

module "cleanup_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "cleanup"
  trusted_services = ["states.amazonaws.com"]

  inline_policies = {
    delete-orders = {
      statements = {
        DeleteOrders = { actions = ["dynamodb:DeleteItem"], resources = [local.table_arn] }
      }
    }
  }
}

module "cleanup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cleanup"
  encryption  = "aws_key"
  role        = { arn = module.cleanup_role.arn }

  definition = jsonencode({
    QueryLanguage = "JSONata"
    StartAt       = "DeleteOrder"

    States = {
      DeleteOrder = {
        Type      = "Task"
        Resource  = "arn:aws:states:::dynamodb:deleteItem"
        Arguments = { TableName = "shop-prod-orders", Key = { id = { S = "{% $states.input.id %}" } } }
        End       = true
      }
    }
  })
}

module "shop_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "checkout"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    start-order-flow = { json = module.order_flow.start_policy_json }
  }
}

module "fraud_worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "fraud-worker"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    take-tasks = { json = module.order_flow.worker_policy_json }
  }
}

output "start_with" {
  description = "ARN that the shop starts."
  value       = module.order_flow.alias_arns["live"]
}
