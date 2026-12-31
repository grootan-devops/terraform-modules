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
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-live-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live"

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
  name        = "live-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-live-events-*"
  }

  policy_statements = {
    Events = {
      actions            = ["sns:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:${local.region}:${local.account_id}:rule/shop-prod-live-events-*"] }]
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
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/events?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live"
  tags        = { Team = "shop" }

  authentication = [
    { type = "iam" },
    {
      type         = "cognito"
      user_pool_id = module.cognito.id
      client_ids   = [module.cognito.client_ids["web"]]
    },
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

  connect_with   = ["iam", "cognito", "oidc", "lambda"]
  publish_with   = ["iam"]
  subscribe_with = ["iam", "cognito"]

  data_sources = {
    messages = {
      description = "Table with all chat messages."
      dynamodb    = { table_arn = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/chat", kms_key_arn = module.kms.arn }
    }

    bus = { eventbridge = { event_bus_arn = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop" } }

    score = {
      lambda              = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:score" }
      managed_policy_arns = ["arn:aws:iam::${local.account_id}:policy/score-key"]
    }
  }

  channels = {
    chat = {
      code           = file("${path.module}/handlers/chat.js")
      on_publish     = { data_source = "messages" }
      publish_with   = ["cognito"]
      subscribe_with = ["cognito"]
    }

    inbox = {
      code           = file("${path.module}/handlers/inbox.js")
      subscribe_with = ["cognito"]
    }

    orders = {
      code       = file("${path.module}/handlers/orders.js")
      on_publish = { data_source = "bus" }
    }

    scores = {
      on_publish   = { data_source = "score", direct = true, wait = true }
      on_subscribe = { data_source = "score", direct = true, wait = false }
    }

    partners = {
      subscribe_with = ["oidc", "lambda"]
    }
  }

  domain = {
    name            = "live.example.com"
    certificate_arn = "arn:aws:acm:us-east-1:${local.account_id}:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  web_acl                  = { arn = "arn:aws:wafv2:${local.region}:${local.account_id}:regional/webacl/shop/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  api_logs = {
    create            = true
    level             = "ERROR"
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["connection_errors"]
    thresholds    = { latency = 1000, client_errors = 500 }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.topic.arn
      events        = ["deleted", "settings_changed", "channels_changed", "keys_changed"]
      enabled       = true
    }
  }
}

module "publisher_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "live-publisher"
  trusted_services   = ["lambda.amazonaws.com"]
  trusted_principals = { warehouse = { arns = ["arn:aws:iam::444455556666:role/warehouse"] } }
  inline_policies    = { publish = { json = module.events.publish_policy_json } }
}

module "screen_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "live-screen"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { subscribe = { json = module.events.subscribe_policy_json } }
}

output "http_host" {
  description = "Host for publishing."
  value       = module.events.http_host
}

output "realtime_host" {
  description = "Host for the WebSocket."
  value       = module.events.realtime_host
}

output "domain_target" {
  description = "Target of the DNS record."
  value       = module.events.domain_target
}

output "domain_zone_id" {
  description = "Zone of the DNS record."
  value       = module.events.domain_zone_id
}
