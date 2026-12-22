terraform {
  required_version = ">= 1.9.0"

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

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  application = "shop"
  environment = "dev"
  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.region
  account_id  = data.aws_caller_identity.current.account_id

  # Built from the naming formula so the key policy does not depend on the function (no cycle).
  function_arn  = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.application}-${local.environment}-projector"
  log_group_arn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.application}-${local.environment}-projector"

  # The function reads the table's stream. The label is static, so the mapping's for_each key is
  # known while the stream ARN is not.
  event_sources = {
    orders = { arn = module.table.stream_arn }
  }
}

# One key for the table and the function. The Lambda statements (package and log group) follow the
# compute/lambda README; the table needs none for the function role (stream readers need no key
# action, spec O6).
module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = local.application
  environment = local.environment
  name        = "orders"

  service_principals = {
    lambdapackage = {
      service            = "lambda.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:lambda:FunctionArn" = local.function_arn }
    }
    logs = {
      service = "logs.${local.region}.amazonaws.com"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:DescribeKey",
      ]
      encryption_context = { "aws:logs:arn" = local.log_group_arn }
    }
  }
}

# The function's role writes back to the table (writer_role_arns) and its stream feeds the function
# (event_sources): role_arn in, stream_arn out.
module "table" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = "orders"
  kms_key_arn = module.kms.arn

  key = {
    hash = { name = "pk", type = "S" }
  }

  stream = {
    enabled = true
  }

  writer_role_arns = {
    projector = module.lambda.role_arn
  }
}

module "lambda" {
  source = "../../../../../compute/lambda"

  application = local.application
  environment = local.environment
  name        = "projector"
  kms_key_arn = module.kms.arn

  package = {
    s3_bucket = "shop-artifacts"
    s3_key    = "projector.zip"
    runtime   = "python3.13"
    handler   = "app.handler"
  }

  event_sources = local.event_sources
}

output "table" {
  description = "Table module outputs the composition checks."
  value = {
    name       = module.table.name
    arn        = module.table.arn
    stream_arn = module.table.stream_arn
  }
}

output "lambda" {
  description = "Lambda module outputs the composition checks."
  value = {
    role_arn                  = module.lambda.role_arn
    event_source_mapping_arns = module.lambda.event_source_mapping_arns
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}
