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

variable "kms_key_arn" {
  description = "Customer managed KMS key ARN from security/kms, with the README key policy statements."
  type        = string
}

variable "user_pool_id" {
  description = "Cognito user pool ID, for example from the cognito module."
  type        = string
}

variable "orders_function_arn" {
  description = "Lambda function ARN for the orders data source (the lambda module output)."
  type        = string
}

variable "orders_table_arn" {
  description = "DynamoDB table ARN (the dynamodb module output)."
  type        = string
}

variable "certificate_arn" {
  description = "ACM certificate ARN in us-east-1 for the custom domain."
  type        = string
}

variable "sns_topic_arn" {
  description = "SNS topic ARN for alarm notifications."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary policy ARN for the roles the module creates."
  type        = string
}

module "appsync" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = var.kms_key_arn
  tags        = { CostCentre = "1234" }

  schema = { file = "${path.module}/schema.graphql" }

  authentication = [
    { type = "AMAZON_COGNITO_USER_POOLS", cognito = { user_pool_id = var.user_pool_id, default_action = "ALLOW" } },
    { type = "AWS_IAM" },
  ]

  api = {
    visibility           = "GLOBAL"
    query_depth_limit    = 10
    resolver_count_limit = 1000
  }

  logging = {
    field_log_level   = "ERROR"
    retention_in_days = 90
  }

  permissions_boundary_arn = var.permissions_boundary_arn

  data_sources = {
    orders_fn = {
      type   = "AWS_LAMBDA"
      lambda = { function_arn = var.orders_function_arn }
    }
    orders_table = {
      type     = "AMAZON_DYNAMODB"
      dynamodb = { table_arn = var.orders_table_arn, index_names = ["byCustomer"] }
    }
  }

  functions = {
    createOrder = {
      data_source = "orders_table"
      code        = file("${path.module}/create_order.js")
    }
    notify = {
      data_source = "orders_fn"
    }
  }

  resolvers = {
    "Query.getOrder" = {
      data_source       = "orders_table"
      request_template  = "{\"version\":\"2018-05-29\",\"operation\":\"GetItem\",\"key\":{\"id\":$util.dynamodb.toDynamoDBJson($ctx.args.id)}}"
      response_template = "$util.toJson($ctx.result)"
      caching           = { ttl = 60, keys = ["$context.arguments.id"] }
    }
    "Query.listOrders" = {
      data_source = "orders_fn"
    }
    "Mutation.placeOrder" = {
      kind      = "PIPELINE"
      functions = ["createOrder", "notify"]
      code      = file("${path.module}/pipeline.js")
    }
  }

  cache = {
    create           = true
    type             = "SMALL"
    caching_behavior = "PER_RESOLVER_CACHING"
    ttl              = 300
  }

  custom_domain = {
    create          = true
    domain_name     = "api.orders.example.com"
    certificate_arn = var.certificate_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.sns_topic_arn
    thresholds    = { latency = 2000 }
  }
}

output "uris" {
  value = module.appsync.uris
}

output "custom_domain" {
  value = module.appsync.custom_domain
}

output "data_source_role_arns" {
  value = module.appsync.data_source_role_arns
}
