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

locals {
  application = "shop"
  environment = "dev"
  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition

  # Roles that already exist; their ARNs come from the naming formula, never from module outputs,
  # so the key policy does not depend on the table (no cycle).
  reader_role_arn = "arn:${local.partition}:iam::${local.account_id}:role/shop-dev-api"
  writer_role_arn = "arn:${local.partition}:iam::${local.account_id}:role/shop-dev-ingest"

  # KP3 and KP4 from the database/dynamodb README: kms:Decrypt for the reader and writer roles.
  # KP1 (the applying role) is not in the key policy here: the account root statement delegates to
  # IAM, and the applying role's identity policy grants kms:Encrypt, kms:Decrypt, kms:ReEncryptFrom,
  # kms:ReEncryptTo, kms:GenerateDataKey, kms:GenerateDataKeyWithoutPlaintext, kms:DescribeKey and
  # kms:CreateGrant on this key with kms:ViaService = dynamodb.*.amazonaws.com.
  decrypt_only_arns = {
    reader = local.reader_role_arn
    writer = local.writer_role_arn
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
  name        = "orders-table"

  decrypt_only_arns = local.decrypt_only_arns
}

# Producer created in the same stack: its ARN is unknown at plan. The table's kinesis.enabled switch is
# static, so the destination's count is known and the plan succeeds.
resource "aws_kinesis_stream" "changes" {
  name            = "${local.application}-${local.environment}-orders-changes"
  encryption_type = "KMS"
  kms_key_id      = module.kms.arn

  stream_mode_details {
    stream_mode = "ON_DEMAND"
  }
}

module "table" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = "orders"
  kms_key_arn = module.kms.arn

  key = {
    hash = { name = "pk", type = "S" }
  }

  reader_role_arns = { api = local.reader_role_arn }
  writer_role_arns = { ingest = local.writer_role_arn }

  kinesis = {
    enabled    = true
    stream_arn = aws_kinesis_stream.changes.arn
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "reader_role_arn" {
  description = "Reader role, in the table policy and in decrypt_only_arns."
  value       = local.reader_role_arn
}

output "writer_role_arn" {
  description = "Writer role, in the table policy and in decrypt_only_arns."
  value       = local.writer_role_arn
}

output "kinesis_stream_arn" {
  description = "Stream created in this stack and fed to the table's kinesis.stream_arn."
  value       = aws_kinesis_stream.changes.arn
}

output "table" {
  description = "Table module outputs the composition checks."
  value = {
    name        = module.table.name
    arn         = module.table.arn
    kms_key_arn = module.table.kms_key_arn
  }
}
