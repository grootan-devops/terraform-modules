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

locals {
  region       = "us-east-1"
  account_id   = "111122223333"
  functions    = "arn:aws:lambda:${local.region}:${local.account_id}:function"
  certificates = "arn:aws:acm:${local.region}:${local.account_id}:certificate"
  alarm_topic  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-api-alarms"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncryptFrom", "kms:ReEncryptTo",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/api-gateway/shop-prod-*",
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/apigateway/*",
        ]
      }]
    }
  }

  service_principals = {
    alarms = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.alarm_topic }
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api-alarms"
  kms_key_arn = module.kms.arn

  policy_statements = {
    CloudWatch = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "jobs"
  kms_key_arn = module.kms.arn
}

module "cognito" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login"

  clients = {
    web = {}
  }
}

module "orders_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  description      = "Orders of the shop."
  tags             = { Team = "orders" }
  protocol         = "HTTP"
  stage_name       = "$default"
  ip_address_type  = "dualstack"
  detailed_metrics = true
  throttling       = { rate = 500, burst = 1000 }

  authorizers = {
    users = {
      jwt = {
        issuer    = module.cognito.issuer_url
        audiences = [module.cognito.client_ids["web"]]
        sources   = ["header.Authorization"]
      }
    }
  }

  routes = {
    "GET /orders" = {
      lambda     = { arn = "${local.functions}:list-orders:live" }
      authorizer = "users"
    }

    "POST /orders" = {
      lambda          = { arn = "${local.functions}:create-order:live" }
      authorizer      = "users"
      scopes          = ["aws.cognito.signin.user.admin"]
      throttling      = { rate = 20, burst = 40 }
      timeout_seconds = 10
    }

    "POST /jobs" = {
      authorizer = "iam"
      aws_service = {
        action      = "sqs:SendMessage"
        arn         = module.jobs.arn
        parameters  = { MessageBody = "$request.body" }
        kms_key_arn = module.kms.arn
      }
    }

    "ANY /stock/{proxy+}" = {
      authorizer = "users"
      private = {
        arn             = "arn:aws:elasticloadbalancing:${local.region}:${local.account_id}:listener/app/stock/50dc6c495c0c9188/0467ef3c8400ae65"
        vpc_link        = "main"
        tls_server_name = "stock.example.com"
      }
    }

    "GET /weather/{city}" = {
      url                 = "https://weather.example.com/v1/{city}"
      method              = "GET"
      authorizer          = "none"
      request_parameters  = { "append:header.x-request-id" = "$context.requestId" }
      response_parameters = { "500" = { "overwrite:statuscode" = "502" } }
    }
  }

  vpc_links = {
    main = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-0b1c2d3e4f5061728"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
  }

  cors = {
    allow_origins     = ["https://www.example.com"]
    allow_methods     = ["GET", "POST"]
    allow_headers     = ["authorization", "content-type"]
    expose_headers    = ["x-request-id"]
    allow_credentials = true
    max_age_seconds   = 600
  }

  domain = {
    name                  = "api.example.com"
    create                = true
    certificate_arn       = "${local.certificates}/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    base_path             = "orders"
    keep_default_endpoint = false
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/api-extra"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn
  access_logs = { create = true, retention_in_days = 30 }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["latency"]
    thresholds    = { server_errors = 10, client_errors = 200, requests = 100000 }
  }
}

module "worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "worker"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    call-orders-api = { json = module.orders_api.invoke_policy_json }
  }
}

module "partner_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner"

  authorizers = {
    partners = {
      lambda = {
        arn             = "${local.functions}:check-partner-key"
        sources         = ["header.X-Api-Key"]
        simple_response = true
        cache_seconds   = 60
      }
    }
  }

  routes = {
    "GET /orders/{id}" = {
      lambda     = { arn = "arn:aws:lambda:${local.region}:444455556666:function:partner-orders", create_permission = false }
      authorizer = "partners"
    }

    "GET /stock" = {
      authorizer = "partners"
      private = {
        arn        = "arn:aws:servicediscovery:${local.region}:${local.account_id}:service/srv-0a1b2c3d4e5f6071"
        vpc_link   = "orders"
        plain_http = true
      }
    }
  }

  vpc_links = {
    orders = { existing = { id = module.orders_api.vpc_link_ids["main"] } }
  }

  domain = {
    name            = "partners.example.com"
    certificate_arn = "${local.certificates}/3c4d5e6f-3c4d-4e5f-8a6b-3c4d5e6f7a8b"

    mutual_tls = {
      truststore_uri     = "s3://shop-prod-certificates/partners.pem"
      truststore_version = "3sL4kqtJlcpXroDTDmJ-rmSpXd3dIbrHY"
    }
  }
}

module "events_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"
  role        = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-events-api" }

  routes = {
    "POST /events" = {
      authorizer = "iam"
      aws_service = {
        action     = "sqs:SendMessage"
        arn        = module.jobs.arn
        parameters = { MessageBody = "$request.body" }
      }
    }
  }
}

module "chat_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application                = "shop"
  environment                = "prod"
  name                       = "chat"
  protocol                   = "WEBSOCKET"
  route_selection_expression = "$request.body.action"

  authorizers = {
    ticket = {
      lambda = {
        arn     = "${local.functions}:check-chat-ticket"
        sources = ["querystring.ticket"]
      }
    }
  }

  routes = {
    "$connect"    = { lambda = { arn = "${local.functions}:chat" }, authorizer = "ticket" }
    "$disconnect" = { lambda = { arn = "${local.functions}:chat" } }

    "$default" = {
      mock              = true
      reply             = true
      response_template = jsonencode({ error = "Unknown action." })
    }

    "send" = {
      lambda = { arn = "${local.functions}:chat" }
      reply  = true
      message_schema = jsonencode({
        "$schema"  = "http://json-schema.org/draft-04/schema#"
        type       = "object"
        required   = ["text"]
        properties = { text = { type = "string", maxLength = 1000 } }
      })
    }

    "order" = {
      aws_service = {
        action        = "states:StartExecution"
        arn           = "arn:aws:states:${local.region}:${local.account_id}:stateMachine:chat-order"
        body_template = <<-EOT
          {
            "stateMachineArn": "arn:aws:states:${local.region}:${local.account_id}:stateMachine:chat-order",
            "input": "$util.escapeJavaScript($input.json('$'))"
          }
        EOT
      }
    }
  }

  domain = {
    name            = "chat.example.com"
    certificate_arn = "${local.certificates}/2b3c4d5e-2b3c-4d5e-9f60-2b3c4d5e6f70"
  }

  kms_key_arn    = module.kms.arn
  access_logs    = { create = true }
  execution_logs = { create = true, level = "ERROR", full_messages = false }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { connections = 5000 }
  }
}

module "chat_function_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "chat-function"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    send-to-clients = { json = module.chat_api.send_policy_json }
  }
}

output "addresses" {
  description = "Address of each API, and the DNS names for the alias records in Route 53."
  value = {
    orders         = module.orders_api.url
    orders_target  = module.orders_api.domain_target
    partner        = module.partner_api.url
    partner_target = module.partner_api.domain_target
    chat           = module.chat_api.url
    chat_target    = module.chat_api.domain_target
    chat_send      = module.chat_api.send_url
  }
}
