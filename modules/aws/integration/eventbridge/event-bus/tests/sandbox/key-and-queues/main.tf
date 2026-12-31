terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

module "kms" {
  source = "../../../../../../security/kms"

  application             = "bus-sbx"
  environment             = "dev"
  name                    = "events"
  deletion_window_in_days = 7

  key_policy_statements = {
    events = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [data.aws_caller_identity.current.account_id] }]
    }

    logs = {
      principals = { Service = ["logs.${data.aws_region.current.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"] }]
    }
  }
}

resource "aws_sqs_queue" "this" {
  for_each = toset(["events", "failed"])

  name              = "bus-sbx-${each.key}"
  kms_master_key_id = module.kms.arn
}

resource "aws_sqs_queue_policy" "failed" {
  queue_url = aws_sqs_queue.this["failed"].url

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.this["failed"].arn
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
    }]
  })
}

output "account_id" {
  description = "Account of the sandbox."
  value       = data.aws_caller_identity.current.account_id
}

output "kms_key_arn" {
  description = "Key that EventBridge and CloudWatch Logs may use."
  value       = module.kms.arn
}

output "queue_arn" {
  description = "Queue for events."
  value       = aws_sqs_queue.this["events"].arn
}

output "queue_url" {
  description = "URL of the queue for events."
  value       = aws_sqs_queue.this["events"].url
}

output "failed_queue_arn" {
  description = "Queue for failed events, when its policy is in place."
  value       = aws_sqs_queue.this["failed"].arn
  depends_on  = [aws_sqs_queue_policy.failed]
}
