data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  warehouse  = var.connect_warehouse ? var.warehouse : null

  network = { subnet_ids = var.subnet_ids["app"], security_group_ids = [var.security_group_ids["functions"]] }
  database = {
    DATABASE_HOST = var.database.host
    DATABASE_PORT = tostring(var.database.port)
    DATABASE_NAME = "shop"
    DATABASE_USER = "shop"
  }
  deployer = length(var.pipeline_role_arns) == 0 ? null : { principal_arns = var.pipeline_role_arns }
  logs     = { retention_in_days = var.log_retention_in_days }
  alarms   = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "functions"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:*" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/batch/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/appsync/apis/*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/pipes/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/step-functions/${local.base_name}-*",
        ]
      }]
    }

    code = {
      principals = { Service = ["lambda.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:lambda:FunctionArn"
        values   = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-*"]
      }]
    }
  }
}

module "live" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/events?ref=<version>"

  application    = var.application
  environment    = var.environment
  name           = "live"
  authentication = [{ type = "iam" }, { type = "cognito", user_pool_id = var.customers.id, client_ids = [var.customers.client_id] }]
  publish_with   = ["iam"]
  subscribe_with = ["cognito"]

  # Each customer hears only news about the own orders: /orders/<id of the customer>.
  channels = {
    orders = {
      code = <<-JS
        import { util } from '@aws-appsync/utils';

        export function onPublish(ctx) {
          return ctx.events;
        }

        export function onSubscribe(ctx) {
          if (ctx.info.channel.path !== `/orders/$${ctx.identity.sub}`) {
            util.unauthorized();
          }
        }
      JS
    }
  }

  kms_key_arn = module.key.arn
  api_logs    = merge({ create = true }, local.logs)
  alarms      = local.alarms
}

module "invoice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "invoice"
  description = "Writes the invoice of a paid order and mails the link."
  kms_key_arn = module.key.arn
  runtime     = var.functions.runtime
  memory_size = var.functions.memory_size
  timeout     = var.function_timeout

  event_sources = {
    paid-orders = {
      type            = "sqs"
      arn             = var.invoice_queue.arn
      kms_key_arn     = var.data_key_arn
      enabled         = var.code_released
      batch_size      = 5
      max_concurrency = var.functions.max_copies
    }
  }

  environment_variables = {
    SHOP_URL               = "https://${var.domain_name}"
    INVOICES_BUCKET        = var.invoices_bucket.name
    MAIL_FROM              = var.mail.from
    MAIL_CONFIGURATION_SET = var.mail.configuration_set
    MAIL_TEMPLATE          = var.mail.invoice_template
    LIVE_HOST              = module.live.http_host
  }
  inline_policies = {
    invoices = var.invoices_bucket.writer_policy_json
    mail     = var.mail.sender_policy_json
    live     = module.live.publish_policy_json
  }

  deployer = local.deployer
  logs     = local.logs
  tracing  = var.tracing
  alarms   = local.alarms
}

module "payment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "payment"
  description = "Takes messages of the payment company, and pays back a return."
  kms_key_arn = module.key.arn
  runtime     = var.functions.runtime
  memory_size = var.functions.memory_size
  timeout     = var.function_timeout
  network     = local.network

  environment_variables = merge(local.database, {
    EVENT_BUS          = var.events.arn
    LIVE_HOST          = module.live.http_host
    PAYMENT_SECRET_ARN = var.secret_arns["payment"]
  })
  secrets = { payment = { arn = var.secret_arns["payment"], kms_key_arn = var.secrets_key_arn } }
  inline_policies = {
    database = var.database.connect_policy_json
    events   = var.events.publisher_policy_json
    live     = module.live.publish_policy_json
  }

  deployer = local.deployer
  logs     = local.logs
  tracing  = var.tracing
  alarms   = local.alarms
}

module "order_status" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "order-status"
  description = "Says where an order is, for the phone app and for the assistant."
  kms_key_arn = module.key.arn
  runtime     = var.functions.runtime
  memory_size = var.functions.memory_size
  timeout     = 20
  network     = local.network

  environment_variables = merge(local.database, { POLICY_STORE_ID = var.order_rights.id })
  inline_policies = {
    database = var.database.connect_policy_json
    rights   = var.order_rights.ask_policy_json
  }

  deployer = local.deployer
  logs     = local.logs
  tracing  = var.tracing
  alarms   = local.alarms
}

module "stock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "stock"
  description = "Asks the warehouse how many pieces are left."
  kms_key_arn = module.key.arn
  runtime     = var.functions.runtime
  memory_size = var.functions.memory_size
  timeout     = var.function_timeout
  network     = local.network

  # Without a warehouse the function gets no address, and nothing starts it.
  environment_variables = merge(
    { STOCK_TABLE = var.tables["stock"].name, LOW_BELOW = tostring(var.low_stock_below) },
    local.warehouse == null ? {} : { STOCK_URL = local.warehouse.stock_url, STOCK_SECRET_ARN = var.secret_arns["stock"] },
  )
  secrets         = local.warehouse == null ? {} : { login = { arn = var.secret_arns["stock"], kms_key_arn = var.secrets_key_arn } }
  inline_policies = { stock = var.tables["stock"].writer_policy_json }

  deployer = local.deployer
  logs     = local.logs
  tracing  = var.tracing
  alarms   = local.alarms
}

module "prices_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application                = var.application
  environment                = var.environment
  name                       = "prices"
  kms_key_arn                = module.key.arn
  visibility_timeout_seconds = 6 * var.function_timeout
  alarms                     = local.alarms
}

module "prices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "prices"
  description = "Writes the price list of a supplier into the products."
  kms_key_arn = module.key.arn
  runtime     = var.functions.runtime
  memory_size = var.functions.memory_size
  timeout     = var.function_timeout

  event_sources = {
    price-lists = { type = "sqs", arn = module.prices_queue.arn, enabled = var.code_released, batch_size = 1, max_concurrency = 2 }
  }

  environment_variables = { PRODUCTS_TABLE = var.tables["products"].name }
  inline_policies       = { products = var.tables["products"].writer_policy_json }

  deployer = local.deployer
  logs     = local.logs
  tracing  = var.tracing
  alarms   = local.alarms
}

module "schedules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  kms_key_arn = module.key.arn

  schedules = {
    stock = {
      description = "Ask the warehouse for the stock."
      expression  = var.stock_schedule
      timezone    = var.timezone
      enabled     = var.code_released && local.warehouse != null
      target      = { type = "lambda", arn = module.stock.alias_arn }
    }
  }

  alarms = local.alarms
}

module "purchasing" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "purchasing"
  display_name  = "Shop stock"
  kms_key_arn   = module.key.arn
  subscriptions = var.purchasing_email == null ? {} : { mail = { protocol = "email", endpoint = var.purchasing_email } }
}

module "low_stock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application            = var.application
  environment            = var.environment
  name                   = "low-stock"
  description            = "Tells purchasing once when only few pieces are left."
  kms_key_arn            = module.key.arn
  connected_kms_key_arns = { table = var.data_key_arn }

  event_source = {
    arn = var.tables["stock"].stream_arn
    filters = [jsonencode({
      eventName = ["MODIFY"]
      dynamodb  = { NewImage = { level = { S = ["low"] } }, OldImage = { level = { S = [{ anything-but = ["low"] }] } } }
    })]
    stream = { retry = { max_attempts = 5, max_age_seconds = 3600 }, split_failed_batches = true }
  }

  target    = { arn = module.purchasing.arn, template = "\"Only <$.dynamodb.NewImage.pieces.N> pieces left of <$.dynamodb.Keys.id.S>.\"" }
  pipe_logs = merge({ create = true }, local.logs)
  alarms    = local.alarms
}

module "returns_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "returns"
  kms_key_arn = module.key.arn
  alarms      = local.alarms
}

module "returns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "returns"
  kms_key_arn = module.key.arn

  definition = jsonencode({
    Comment       = "One return: wait for the parcel, then pay back."
    QueryLanguage = "JSONata"
    StartAt       = "WaitForParcel"
    States = {
      WaitForParcel = {
        Comment        = "The shop keeps the token, and sends it back when the warehouse scans the parcel."
        Type           = "Task"
        Resource       = "arn:${local.partition}:states:::sqs:sendMessage.waitForTaskToken"
        Arguments      = { QueueUrl = module.returns_queue.url, MessageBody = { order = "{% $states.input.order %}", token = "{% $states.context.Task.Token %}" } }
        Assign         = { order = "{% $states.input.order %}" }
        TimeoutSeconds = var.return_days * 86400
        Catch          = [{ ErrorEquals = ["States.Timeout"], Next = "NothingCame" }]
        Next           = "PayBack"
      }
      PayBack = {
        Type      = "Task"
        Resource  = "arn:${local.partition}:states:::lambda:invoke"
        Arguments = { FunctionName = module.payment.alias_arn, Payload = { action = "refund", order = "{% $order %}" } }
        Retry     = [{ ErrorEquals = ["States.ALL"], IntervalSeconds = 30, MaxAttempts = 5, BackoffRate = 3 }]
        End       = true
      }
      NothingCame = { Type = "Succeed" }
    }
  })

  access          = { functions = [module.payment.alias_arn], queues = [module.returns_queue.arn], kms_keys = [module.key.arn] }
  execution_logs  = merge({ create = true, level = "ERROR" }, local.logs)
  tracing_enabled = var.tracing
  alarms          = local.alarms
  alerts          = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "exports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "exports"
  kms_key_arn = module.key.arn

  compute_environments = {
    main = { subnet_ids = local.network.subnet_ids, security_group_ids = local.network.security_group_ids, max_vcpus = 4, spot = var.spot }
  }
  job_queues = { main = { compute_environments = ["main"] } }

  job_definitions = {
    tax = {
      image           = var.tax_export_image
      architecture    = "arm64"
      attempts        = 3
      timeout_seconds = 7200
      volumes         = { scratch = { path = "/tmp" } }
      environment     = merge(local.database, { EXPORT_BUCKET = var.invoices_bucket.name, EXPORT_PATH = "tax/" })
      inline_policies = {
        database = var.database.connect_policy_json
        exports  = var.invoices_bucket.writer_policy_json
      }
    }
  }

  schedules = {
    tax = { expression = var.tax_schedule, timezone = var.timezone, job_queue = "main", job_definition = "tax", enabled = var.code_released }
  }

  logs   = local.logs
  alarms = local.alarms
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}
