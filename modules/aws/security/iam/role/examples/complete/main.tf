terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "queue_arn" {
  description = "ARN of the SQS queue the worker reads from."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "ARN of the permissions boundary policy the account requires on workload roles."
  type        = string
}

variable "schedule_group_arn" {
  description = "ARN of the EventBridge Scheduler schedule group allowed to assume the role."
  type        = string
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "consume" {
  statement {
    sid       = "ConsumeQueue"
    actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ChangeMessageVisibility"]
    resources = [var.queue_arn]
  }
}

module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "worker"
  description = "Orders worker: consumes the orders queue."

  trusted_services = ["lambda.amazonaws.com", "scheduler.amazonaws.com"]
  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = [var.schedule_group_arn]
    }
  }

  inline_policies = {
    consume = data.aws_iam_policy_document.consume.json
  }

  managed_policy_arns = {
    lambda_basic_execution = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
  }

  permissions_boundary_arn = var.permissions_boundary_arn
  path                     = "/service-role/"
  max_session_duration     = 3600

  tags = {
    Team = "payments"
  }
}

output "role_arn" {
  description = "ARN of the role, to hand to the service that assumes it."
  value       = module.role.arn
}

output "role_name" {
  description = "Name of the role as created (truncated with a hash above 64 characters)."
  value       = module.role.name
}
