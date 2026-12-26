data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  logs       = { create = true, retention_in_days = var.log_retention_in_days }
  alarms     = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "api"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/api-gateway/${var.application}-${var.environment}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:aws-waf-logs-*",
        ]
      }]
    }
  }
}

module "shop_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "api"
  domain_name = "api.${var.domain_name}"
  zone_id     = var.hosted_zone.id
}

module "supplier_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "suppliers"
  domain_name = "suppliers.${var.domain_name}"
  zone_id     = var.hosted_zone.id
}

module "shop_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  description = "For the phone app and the payment company."
  domain      = { name = "api.${var.domain_name}", certificate_arn = module.shop_certificate.arn }
  throttling  = { rate = var.api_limits.requests_per_second, burst = var.api_limits.at_once }

  authorizers = { customers = { jwt = { issuer = var.customers.issuer_url, audiences = [var.customers.client_id] } } }

  routes = {
    "GET /orders/{id}" = { authorizer = "customers", lambda = { arn = var.order_status_arn } }
    # The payment company has no login here. It signs each message, and the function checks the signature first.
    "POST /payments" = { authorizer = "none", lambda = { arn = var.payment_arn } }
  }

  access_logs = local.logs
  kms_key_arn = module.key.arn
  alarms      = local.alarms
}

module "supplier_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/rest?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "suppliers"
  description = "Suppliers send their price lists."
  endpoint    = { type = "REGIONAL" }
  domain      = { name = "suppliers.${var.domain_name}", certificate_arn = module.supplier_certificate.arn }

  authorizers = { suppliers = { cognito = { user_pool_arns = [var.customers.arn] } } }

  models = {
    priceList = jsonencode({
      "$schema" = "http://json-schema.org/draft-04/schema#"
      type      = "array"
      minItems  = 1
      maxItems  = 1000
      items = {
        type                 = "object"
        required             = ["id", "price"]
        additionalProperties = false
        properties           = { id = { type = "string", maxLength = 64 }, price = { type = "number", minimum = 0 } }
      }
    })
  }

  routes = {
    "POST /price-lists" = {
      authorizer       = "suppliers"
      scopes           = [var.customers.supplier_scope]
      api_key_required = true
      body_model       = "priceList"
      sqs              = { queue_arn = var.prices_queue_arn, kms_key_arn = var.prices_key_arn }
    }
  }

  usage_plans = {
    suppliers = {
      rate        = 5
      burst       = 10
      quota       = { limit = 200, period = "DAY" }
      api_key_ids = var.supplier_api_key_ids
    }
  }

  access_logs = local.logs
  kms_key_arn = module.key.arn
  alarms      = local.alarms
}

module "firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "api"

  association_arns = { suppliers = module.supplier_api.stage_arn, login = var.customers.arn, live = var.live_arn }
  rate_limits      = { all = { limit = 2000 } }
  upload_paths     = ["/price-lists", "/live/price-lists"]
  kms_key_arn      = module.key.arn
  logs             = local.logs
  alarms           = local.alarms
}

module "addresses" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "api"
  type          = "public"
  domain_name   = var.hosted_zone.name
  existing_zone = { id = var.hosted_zone.id }

  records = {
    api = {
      description = "API for the phone app and the payment company"
      name        = "api.${var.domain_name}"
      type        = "A"
      alias       = { name = module.shop_api.domain_target, zone_id = module.shop_api.domain_zone_id }
    }
    suppliers = {
      description = "API for the price lists of the suppliers"
      name        = "suppliers.${var.domain_name}"
      type        = "A"
      alias       = { name = module.supplier_api.domain_target, zone_id = module.supplier_api.domain_zone_id }
    }
  }
}
