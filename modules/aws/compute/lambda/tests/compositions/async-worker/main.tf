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

  # Built from the naming formulas, never from module outputs, so the key policy does not depend on
  # the function, its log group or the queue (no cycle).
  function_name = "${local.application}-${local.environment}-worker"
  function_arn  = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.function_name}"
  log_group_arn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.function_name}"
  queue_arn     = "arn:${local.partition}:sqs:${local.region}:${local.account_id}:${local.application}-${local.environment}-orders"
  stream_arn    = "arn:${local.partition}:dynamodb:${local.region}:${local.account_id}:table/${local.application}-${local.environment}-orders/stream/2026-12-01T00:00:00.000"
  deployer_arn  = "arn:${local.partition}:iam::${local.account_id}:role/terraform"

  function_timeout   = 30
  visibility_timeout = 6 * local.function_timeout

  # Caller key policy statements from the compute/lambda README (K1, K2, K3, K4).
  key_service_principals = {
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
    lambdafilters = {
      service         = "lambda.${local.region}.amazonaws.com"
      actions         = ["kms:Decrypt"]
      source_arns     = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:event-source-mapping:*"]
      source_accounts = [local.account_id]
    }
  }
}

# The two directions of the queue and role wiring (R12), built once here so each module call and
# the composition test read the same values.
locals {
  lambda_event_sources = {
    orders = { arn = module.queue.arn, report_batch_item_failures = true }
    stream = { arn = local.stream_arn }
  }
  queue_event_sources = {
    worker = module.lambda.role_arn
  }
}

module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = local.application
  environment = local.environment
  name        = "worker"

  service_principals = local.key_service_principals
  grant_user_arns    = { deployer = local.deployer_arn }
  key_user_arns      = { deployer = local.deployer_arn }
}

# Dead-letter queue of the trigger queue. The source ARN comes from the formula, so the DLQ and the
# queue do not reference each other's outputs.
module "dlq" {
  source = "../../../../../integration/dlq"

  application       = local.application
  environment       = local.environment
  name              = "orders"
  kms_key_arn       = module.kms.arn
  source_queue_arns = [local.queue_arn]
}

# Trigger queue. Its policy lets the function's role consume (role_arn in, queue arn out: R12).
module "queue" {
  source = "../../../../../integration/sqs"

  application           = local.application
  environment           = local.environment
  name                  = "orders"
  kms_key_arn           = module.kms.arn
  dead_letter_queue_arn = module.dlq.arn
  max_receive_count     = 5

  queue = {
    visibility_timeout_seconds = local.visibility_timeout
  }

  event_sources = local.queue_event_sources
}

# Failure destination of the function, separate from the trigger queue and its DLQ. The dlq module
# needs a source queue; the trigger queue is named so the redrive allow policy stays narrow.
module "failures" {
  source = "../../../../../integration/dlq"

  application       = local.application
  environment       = local.environment
  name              = "worker-failures"
  kms_key_arn       = module.kms.arn
  source_queue_arns = [local.queue_arn]

  producers = {
    worker = module.lambda.role_arn
  }
}

module "lambda" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = "worker"
  kms_key_arn = module.kms.arn

  package = {
    s3_bucket = "shop-artifacts"
    s3_key    = "worker.zip"
    runtime   = "python3.13"
    handler   = "app.handler"
  }

  function = {
    timeout = local.function_timeout
  }

  event_sources = local.lambda_event_sources

  failure_destination = {
    arn = module.failures.arn
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "key_policy_function_arn" {
  description = "Function ARN the key policy names (K2), built from the naming formula."
  value       = local.function_arn
}

output "key_policy_log_group_arn" {
  description = "Log group ARN the key policy names (K3), built from the naming formula."
  value       = local.log_group_arn
}

output "trigger_queue_arn" {
  description = "Formula ARN of the trigger queue, as the DLQ allows it."
  value       = local.queue_arn
}

output "queue" {
  description = "Trigger queue outputs the composition checks."
  value = {
    arn                  = module.queue.arn
    kms_key_arn          = module.queue.kms_key_arn
    consumer_policy_json = module.queue.consumer_policy_json
  }
}

output "stream_arn" {
  description = "Formula ARN of the DynamoDB stream the function reads."
  value       = local.stream_arn
}

output "lambda_event_sources" {
  description = "event_sources passed to compute/lambda (the trigger queue and the stream)."
  value       = local.lambda_event_sources
}

output "queue_event_sources" {
  description = "event_sources passed to the trigger queue (the Lambda execution role)."
  value       = local.queue_event_sources
}

output "failures_arn" {
  description = "Failure destination queue ARN."
  value       = module.failures.arn
}

output "dlq_arn" {
  description = "Dead-letter queue ARN of the trigger queue."
  value       = module.dlq.arn
}

output "lambda" {
  description = "Lambda module outputs the composition checks."
  value = {
    arn                       = module.lambda.arn
    name                      = module.lambda.name
    role_arn                  = module.lambda.role_arn
    log_group_arn             = module.lambda.log_group_arn
    kms_key_arn               = module.lambda.kms_key_arn
    event_source_mapping_arns = module.lambda.event_source_mapping_arns
  }
}

output "visibility_timeout" {
  description = "Trigger queue visibility timeout set at the root."
  value       = local.visibility_timeout
}

output "function_timeout" {
  description = "Function timeout set at the root."
  value       = local.function_timeout
}
