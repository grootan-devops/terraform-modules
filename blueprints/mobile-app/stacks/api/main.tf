data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  api_domain = "api.${var.domain_name}"

  # Every field of Query and Mutation in schema.graphql. A field that is missing here always answers null.
  fields = ["Query.myOrders", "Query.allOrders", "Mutation.placeOrder", "Mutation.setOrderStatus"]

  # Both functions run in the network of the database and nowhere else.
  network  = { subnet_ids = var.subnet_ids, security_group_ids = [var.functions_security_group_id] }
  deployer = length(var.pipeline_role_arns) == 0 ? null : { principal_arns = var.pipeline_role_arns }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "api"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    for name in ["api", "migrate"] : name => {
      service            = "lambda.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:lambda:FunctionArn" = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-${name}" }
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
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/appsync/apis/*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:aws-waf-logs-*",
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
  description = "Answers the fields of the GraphQL API."
  kms_key_arn = module.key.arn

  runtime     = var.function.runtime
  memory_size = var.function.memory_size
  timeout     = 25
  network     = local.network

  environment_variables = { DATABASE_HOST = var.database.host, DATABASE_NAME = "postgres", DATABASE_USER = "api" }
  inline_policies       = { connect = var.database.connect_policy_json }
  reserved_concurrency  = var.function.max_copies
  deployer              = local.deployer

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# The only one that may connect as admin. Your pipeline starts it before it releases the code of the API.
module "migrate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "migrate"
  description = "Changes the tables, and makes the database user of the API."
  kms_key_arn = module.key.arn

  runtime     = var.function.runtime
  memory_size = 512
  timeout     = 900
  network     = local.network

  environment_variables = {
    DATABASE_HOST = var.database.host
    DATABASE_NAME = "postgres"
    DATABASE_USER = "admin"
    API_USER      = "api"
    API_ROLE_ARN  = module.function.role_arn
  }
  inline_policies = { connect-as-admin = var.database.admin_connect_policy_json }
  deployer        = local.deployer

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# AppSync takes only certificates of us-east-1.
module "certificate" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = var.application
  environment = var.environment
  name        = "api"
  domain_name = local.api_domain
  zone_id     = var.hosted_zone.id
}

module "api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "api"
  kms_key_arn = module.key.arn

  schema               = file("${path.module}/schema.graphql")
  public_access        = true
  query_depth_limit    = 8
  resolver_count_limit = 100
  authentication       = [{ type = "cognito", user_pool_id = var.login.user_pool_id, client_ids = values(var.login.client_ids) }]

  data_sources = { function = { lambda = { function_arn = module.function.alias_arn } } }
  resolvers    = { for field in local.fields : field => { data_source = "function" } }

  domain       = { name = local.api_domain, certificate_arn = module.certificate.arn }
  api_logs     = { create = true, retention_in_days = var.log_retention_in_days }
  xray_tracing = var.tracing
  alarms       = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# In front of the API and of the login. The second one is where somebody would try passwords.
module "firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application      = var.application
  environment      = var.environment
  name             = "api"
  association_arns = { api = module.api.arn, login = var.login.user_pool_arn }
  rate_limits      = { all = { limit = 2000 } }
  kms_key_arn      = module.key.arn
  logs             = { create = true, retention_in_days = var.log_retention_in_days }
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
      description = "The GraphQL API"
      name        = trimsuffix(local.api_domain, ".${var.hosted_zone.name}")
      type        = type
      alias       = { name = module.api.domain_target, zone_id = module.api.domain_zone_id }
    }
  }
}
