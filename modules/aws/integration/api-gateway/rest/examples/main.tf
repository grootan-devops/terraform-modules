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
  account_id      = "111122223333"
  shop_account    = "444455556666"
  region          = "us-east-1"
  alarm_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-orders-alarms"
  certificate_arn = "arn:aws:acm:${local.region}:${local.account_id}:certificate/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  log_group_arns = [
    "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/api-gateway/shop-prod-orders/rest-access*",
    "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/api-gateway/shop-prod-orders/rest-execution",
  ]
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-api"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = local.log_group_arns }]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.alarm_topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "returns_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "returns"
  kms_key_arn = module.kms.arn
}

module "orders_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/rest?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  description = "Orders of the shop"
  tags        = { Team = "orders" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  functions = {
    orders = { arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders:live" }
    chat   = { arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-chat:live" }
    check  = { arn = "arn:aws:lambda:${local.region}:${local.shop_account}:function:shared-check", create_permission = false }
  }

  authorizers = {
    users    = { jwt = { issuers = [{ issuer = "https://identity.example.com/", audiences = ["api://orders"], claims = { department = "sales" } }], algorithms = ["RS256"] } }
    staff    = { cognito = { user_pool_arns = ["arn:aws:cognito-idp:${local.region}:${local.account_id}:userpool/${local.region}_AbCdEfGhI"] } }
    partners = { lambda = { function = "check", sources = ["header.X-Partner-Token"], cache_seconds = 60 } }
  }

  models = {
    Order = jsonencode({
      type       = "object"
      required   = ["item", "count"]
      properties = { item = { type = "string" }, count = { type = "integer", minimum = 1 } }
    })
  }

  vpc_links = {
    main = { subnet_ids = ["subnet-0a1b2c3d4e5f60718", "subnet-0a1b2c3d4e5f60719"], security_group_ids = ["sg-0a1b2c3d4e5f60718"] }
  }

  routes = {
    "GET /health" = { authorizer = "none", mock = { body = jsonencode({ ok = true }) } }

    "GET /orders" = {
      authorizer           = "users"
      scopes               = ["orders:read"]
      function             = "orders"
      operation_name       = "ListOrders"
      description          = "Lists the orders of a customer."
      parameters           = { "querystring.customer" = true, "querystring.page" = false }
      cache_key_parameters = ["querystring.customer", "querystring.page"]
      cache_seconds        = 60
    }

    "POST /orders" = {
      authorizer      = "users"
      scopes          = ["orders:write"]
      function        = "orders"
      body_model      = "Order"
      timeout_seconds = 10
      throttling      = { rate = 20, burst = 40 }
    }

    "POST /chat"               = { authorizer = "staff", function = "chat", stream = true, timeout_seconds = 300 }
    "GET /partner/orders/{id}" = { authorizer = "partners", api_key_required = true, function = "orders" }
    "GET /internal/orders"     = { authorizer = "iam", function = "orders" }
    "ANY /catalog/{proxy+}"    = { authorizer = "none", http = { url = "https://catalog.example.com/{proxy}", headers = { X-From = "'orders-api'" } } }

    "GET /stock/{id}" = {
      authorizer = "users"
      http = {
        url               = "https://stock.example.com:443/items/{id}"
        vpc_link          = "main"
        load_balancer_arn = "arn:aws:elasticloadbalancing:${local.region}:${local.account_id}:loadbalancer/app/stock/0123456789abcdef"
      }
    }

    "POST /returns" = { authorizer = "users", sqs = { queue_arn = module.returns_queue.arn, kms_key_arn = module.kms.arn } }
    "POST /reports" = { authorizer = "staff", step_functions = { state_machine_arn = "arn:aws:states:${local.region}:${local.account_id}:stateMachine:shop-prod-reports" } }
    "POST /reviews" = { authorizer = "users", event_bus = { arn = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop-prod", source = "shop.orders", detail_type = "ReviewWritten" } }

    "GET /invoices/{id}" = {
      authorizer = "staff"
      aws_service = {
        service          = "dynamodb"
        action           = "GetItem"
        actions          = ["dynamodb:GetItem"]
        resources        = ["arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-invoices"]
        headers          = { Content-Type = "'application/x-amz-json-1.0'" }
        request_template = jsonencode({ TableName = "shop-prod-invoices", Key = { id = { S = "$util.escapeJavaScript($input.params('id'))" } } })
        responses        = { "2\\d{2}" = { status = 200, template = "$input.json('$.Item')" } }
      }
    }
  }

  cors = {
    allow_origins     = ["https://shop.example.com"]
    allow_headers     = ["Authorization", "Content-Type"]
    allow_credentials = true
    max_age_seconds   = 3600
  }

  gateway_responses = {
    THROTTLED = { status = 429, headers = { Retry-After = "'5'" }, template = jsonencode({ message = "Too many requests" }) }
  }

  endpoint = {
    type            = "REGIONAL"
    ip_address_type = "dualstack"
    security_policy = "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09"
    strict          = true
  }

  access = {
    principals       = [local.shop_account]
    organization_ids = ["o-a1b2c3d4e5"]
    ip_ranges        = ["203.0.113.0/24", "2001:db8::/32"]
  }

  domain = {
    name                  = "api.example.com"
    certificate_arn       = local.certificate_arn
    base_path             = "orders"
    keep_default_endpoint = false
    rules                 = { v2 = { priority = 10, base_path = "orders/v2", headers = { x-version = "2*" } } }
  }

  stage_name      = "live"
  stage_variables = { color = "blue" }
  throttling      = { rate = 200, burst = 400 }
  cache           = { size = "0.5" }

  api_key_source = "HEADER"

  usage_plans = {
    partners = {
      description = "Limits for each partner"
      rate        = 5
      burst       = 10
      quota       = { limit = 10000, period = "MONTH" }
      api_key_ids = { acme = "a1b2c3d4e5" }
    }
  }

  binary_media_types       = ["application/pdf"]
  compress_above_bytes     = 1024
  documentation            = { version = "2026-12-24", description = "First version" }
  backend_certificate      = { create = true }
  web_acl                  = { arn = "arn:aws:wafv2:${local.region}:${local.account_id}:regional/webacl/shop-prod/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f" }
  xray_tracing             = true
  detailed_metrics         = true
  managed_policy_arns      = []
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/platform-boundary"

  access_logs    = { create = true, retention_in_days = 30 }
  execution_logs = { create = true, retention_in_days = 3, level = "ERROR", full_messages = false }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { server_errors = 0.01, few_requests = 5 }
    disabled      = ["integration_latency"]
  }
}

module "prices_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/rest?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "prices"
  openapi = yamlencode({
    openapi = "3.0.1"
    info    = { title = "prices", version = "1.0" }
    paths = {
      "/prices" = {
        get = {
          responses = { "200" = { description = "Prices" } }
          x-amazon-apigateway-integration = {
            type       = "http_proxy"
            httpMethod = "GET"
            uri        = "https://prices.example.com"
          }
        }
      }
    }
  })

  endpoint = { type = "PRIVATE", vpc_endpoints = { shop = "vpce-0a1b2c3d4e5f60718" } }
  access   = { vpc_endpoint_ids = ["vpce-0a1b2c3d4e5f60719"] }
  domain   = { name = "prices.internal.example.com", certificate_arn = local.certificate_arn }
}

module "parcels_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/rest?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parcels"
  description = "Parcels of the shop, with a new version for one request in ten"
  encryption  = "aws_key"
  role        = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-parcels-api" }

  routes = {
    "POST /parcels" = { authorizer = "iam", sqs = { queue_arn = "arn:aws:sqs:${local.region}:${local.account_id}:shop-prod-parcels" } }
  }

  endpoint = { type = "REGIONAL" }

  canary = {
    percent_traffic = 10
    stable_version  = "0123456789abcdef0123456789abcdef01234567"
    variables       = { color = "green" }
  }
}

output "domain_target" {
  description = "Name for the alias record of api.example.com."
  value       = module.orders_api.domain_target
}

output "domain_zone_id" {
  description = "Hosted zone ID for the same record."
  value       = module.orders_api.domain_zone_id
}

output "version" {
  description = "Note it before a canary."
  value       = module.orders_api.version
}
