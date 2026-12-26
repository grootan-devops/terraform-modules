data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    code = {
      service            = "lambda.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:lambda:FunctionArn" = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-api" }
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
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/api-gateway/${local.base_name}-*",
        ]
      }]
    }
  }
}

module "function" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "api"
  description = "Answers the requests of the API."
  kms_key_arn = module.key.arn

  runtime     = var.function.runtime
  memory_size = var.function.memory_size
  timeout     = 25

  environment_variables = merge(var.environment_variables, { TABLE_NAME = var.table.name })
  inline_policies       = { read-table = var.table.reader_policy_json, write-table = var.table.writer_policy_json }
  reserved_concurrency  = var.function.max_copies
  deployer              = length(var.pipeline_role_arns) == 0 ? null : { principal_arns = var.pipeline_role_arns }

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "api"
  domain_name = var.domain_name
  zone_id     = var.hosted_zone.id
}

module "api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "api"
  kms_key_arn = module.key.arn

  authorizers = { users = { jwt = { issuer = var.login.issuer_url, audiences = [var.login.client_id] } } }

  routes = merge(
    { for route in var.routes : route => { lambda = { arn = module.function.alias_arn }, authorizer = "users" } },
    { for route in var.public_routes : route => { lambda = { arn = module.function.alias_arn }, authorizer = "none" } },
  )

  cors             = length(var.website_origins) == 0 ? null : { allow_origins = var.website_origins, allow_methods = ["GET", "POST", "PUT", "PATCH", "DELETE"] }
  domain           = { name = var.domain_name, certificate_arn = module.certificate.arn }
  throttling       = var.throttling
  detailed_metrics = var.tracing
  access_logs      = { create = true, retention_in_days = var.log_retention_in_days }
  alarms           = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "api"
  type          = "public"
  domain_name   = var.hosted_zone.name
  existing_zone = { id = var.hosted_zone.id }

  records = {
    for type in ["A", "AAAA"] : "api-${lower(type)}" => {
      description = "The API"
      name        = trimsuffix(var.domain_name, ".${var.hosted_zone.name}")
      type        = type
      alias       = { name = module.api.domain_target, zone_id = module.api.domain_zone_id }
    }
  }
}
