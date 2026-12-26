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
  alias  = "catalog"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id        = "111122223333"
  region            = "us-east-1"
  topic_arn         = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-api-alerts"
  state_machine_arn = "arn:aws:states:${local.region}:${local.account_id}:stateMachine:returns"
  model_id          = "amazon.nova-lite-v1:0"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/appsync/apis/*"]
      }]
    }
  }

  service_principals = {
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

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-orders-graphql-*"
  }

  policy_statements = {
    Events = {
      actions            = ["sns:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:${local.region}:${local.account_id}:rule/shop-prod-orders-graphql-*"] }]
    }
  }
}

module "cognito" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login"

  clients = {
    web = { callback_urls = ["https://shop.example.com/callback"] }
  }

  groups = { managers = {} }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  tags        = { Team = "orders" }

  schema               = file("${path.module}/schema.graphql")
  public_access        = true
  introspection        = false
  query_depth_limit    = 8
  resolver_count_limit = 200

  authentication = [
    {
      type             = "cognito"
      user_pool_id     = module.cognito.id
      client_ids       = [module.cognito.client_ids["web"]]
      allow_by_default = true
    },
    { type = "iam" },
    {
      type        = "oidc"
      issuer      = "https://partner.example.com"
      client_ids  = ["shop"]
      auth_ttl_ms = 3600000
      iat_ttl_ms  = 3600000
    },
    {
      type              = "lambda"
      function_arn      = "arn:aws:lambda:${local.region}:${local.account_id}:function:check-token"
      cache_seconds     = 60
      token_pattern     = "^shop-[A-Za-z0-9]+$"
      create_permission = true
    },
  ]

  data_sources = {
    orders = {
      description = "Table with all orders."
      dynamodb    = { table_arn = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/orders", kms_key_arn = module.kms.arn }
    }

    stock = {
      lambda              = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:check-stock" }
      managed_policy_arns = ["arn:aws:iam::${local.account_id}:policy/stock-key"]
    }

    bus = { eventbridge = { event_bus_arn = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop" } }

    search = {
      opensearch = {
        domain_arn = "arn:aws:es:${local.region}:${local.account_id}:domain/orders"
        endpoint   = "https://search-orders-abc123.${local.region}.es.amazonaws.com"
      }
    }

    reports = {
      aurora = {
        cluster_arn        = "arn:aws:rds:${local.region}:${local.account_id}:cluster:reports"
        secret_arn         = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:reports-AbCdEf"
        secret_kms_key_arn = module.kms.arn
        database           = "reports"
        schema             = "public"
      }
    }

    returns = {
      http = {
        endpoint = "https://states.${local.region}.amazonaws.com"
        sign = {
          service       = "states"
          region        = local.region
          actions       = ["states:StartExecution"]
          resource_arns = [local.state_machine_arn]
        }
      }
    }

    model = {
      bedrock = {
        model_arns     = ["arn:aws:bedrock:${local.region}::foundation-model/${local.model_id}"]
        guardrail_arns = ["arn:aws:bedrock:${local.region}:${local.account_id}:guardrail/abc123def456"]
      }
    }

    code = { none = true }
  }

  functions = {
    check_stock = {
      data_source    = "stock"
      description    = "Is the product there?"
      max_batch_size = 10
    }

    save_order = {
      data_source = "orders"
      code        = file("${path.module}/resolvers/save_order.js")
    }

    announce_order = {
      data_source = "bus"
      code        = file("${path.module}/resolvers/announce_order.js")
    }
  }

  resolvers = {
    "Query.getOrder" = {
      data_source = "orders"
      code        = file("${path.module}/resolvers/get_order.js")
      cache       = { ttl_seconds = 60, keys = ["$context.arguments.id", "$context.identity"] }
    }

    "Query.searchOrders" = {
      data_source = "search"
      code        = file("${path.module}/resolvers/search_orders.js")
    }

    "Query.report" = {
      data_source = "reports"
      code        = file("${path.module}/resolvers/report.js")
    }

    "Query.summary" = {
      data_source = "model"
      code        = templatefile("${path.module}/resolvers/summary.js.tftpl", { model_id = local.model_id })
    }

    "Mutation.placeOrder" = { functions = ["check_stock", "save_order", "announce_order"] }

    "Mutation.startReturn" = {
      data_source = "returns"
      code        = templatefile("${path.module}/resolvers/start_return.js.tftpl", { state_machine_arn = local.state_machine_arn })
    }

    "Mutation.notify" = {
      data_source = "code"
      code        = file("${path.module}/resolvers/notify.js")
    }

    "Subscription.onNotify" = {
      data_source = "code"
      code        = file("${path.module}/resolvers/on_notify.js")
    }
  }

  cache = {
    type        = "SMALL"
    behavior    = "PER_RESOLVER_CACHING"
    ttl_seconds = 300
  }

  domain = {
    name            = "orders.example.com"
    certificate_arn = "arn:aws:acm:us-east-1:${local.account_id}:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  web_acl                  = { arn = "arn:aws:wafv2:${local.region}:${local.account_id}:regional/webacl/shop/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  api_logs = {
    create            = true
    level             = "ERROR"
    full_messages     = false
    retention_in_days = 3
  }

  xray_tracing     = true
  enhanced_metrics = ["resolvers", "data_sources", "operations"]

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["connection_errors"]
    thresholds    = { latency = 2000, client_errors = 500 }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.topic.arn
      events        = ["deleted", "settings_changed", "schema_changed", "resolvers_changed", "keys_changed"]
      enabled       = true
    }
  }
}

module "worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "shipping"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { call-orders = { json = module.orders.invoke_policy_json } }
}

module "catalog" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"
  providers = { aws = aws.catalog }

  application = "shop"
  environment = "prod"
  name        = "catalog"
  schema      = file("${path.module}/catalog.graphql")

  data_sources = {
    products = {
      dynamodb = { table_arn = "arn:aws:dynamodb:${local.region}:444455556666:table/products", read_only = true, kms_key_arn = "arn:aws:kms:${local.region}:444455556666:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
    }
  }

  resolvers = {
    "Query.getProduct" = {
      data_source = "products"
      code        = file("${path.module}/resolvers/get_product.js")
    }
  }
}

module "catalog_share" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.catalog }

  application = "shop"
  environment = "prod"
  name        = "catalog"

  shares = {
    api = {
      resource_arns = [module.catalog.ready_arn]
      share_with    = [local.account_id]
      permissions   = ["AWSRAMPermissionAppSyncSourceApiOperationAccess"]
    }
  }
}

module "shop" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "all"
  public_access = true

  authentication = [
    { type = "cognito", user_pool_id = module.cognito.id },
    { type = "iam" },
    { type = "oidc", issuer = "https://partner.example.com", client_ids = ["shop"] },
    { type = "lambda", function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:check-token" },
  ]

  merged_api = {
    sources = {
      orders  = { api_arn = module.orders.ready_arn, description = "Orders of the shop." }
      catalog = { api_arn = module.catalog.ready_arn, auto_merge = false }
    }
  }

  depends_on = [module.catalog_share]
}

output "url" {
  description = "Address for queries and changes."
  value       = module.shop.url
}

output "realtime_url" {
  description = "Address for subscriptions."
  value       = module.shop.realtime_url
}

output "domain_target" {
  description = "Target of the DNS record."
  value       = module.orders.domain_target
}

output "domain_zone_id" {
  description = "Zone of the DNS record."
  value       = module.orders.domain_zone_id
}
