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

  application             = "gateway-sbx"
  environment             = "dev"
  name                    = "tools"
  deletion_window_in_days = 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${data.aws_region.current.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"] }]
    }

    log-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"] }]
    }
  }
}

resource "aws_secretsmanager_secret" "this" {
  for_each = toset(["api", "client"])

  name_prefix             = "gateway-sbx-${each.key}-"
  kms_key_id              = module.kms.arn
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "this" {
  for_each = aws_secretsmanager_secret.this

  secret_id                = each.value.id
  secret_string_wo         = jsonencode({ api_key = "example", client_secret = "example" })
  secret_string_wo_version = 1
}

resource "aws_iam_role" "caller" {
  name = "gateway-sbx-caller"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = data.aws_caller_identity.current.account_id }
      Action    = "sts:AssumeRole"
    }]
  })
}

output "kms_key_arn" {
  description = "Key of the test."
  value       = module.kms.arn
}

output "secret_arns" {
  description = "Secrets with a value that opens nothing, when they have it."
  value       = { for label, secret in aws_secretsmanager_secret.this : label => secret.arn }
  depends_on  = [aws_secretsmanager_secret_version.this]
}

output "caller_role_arn" {
  description = "Role that stands for the one of another account."
  value       = aws_iam_role.caller.arn
}
