module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = local.logs_to_cloudwatch ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-bedrock-model-invocations"
  tags              = var.tags
  log_group_name    = local.log_group_name
  retention_in_days = var.invocation_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
}

module "role" {
  source = "../../security/iam/role"
  count  = local.logs_to_cloudwatch && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-bedrock-account-logs-${terraform_data.region.output}"
  description              = "Lets Amazon Bedrock write the logs of model calls to ${local.log_group_name}."
  tags                     = var.tags
  trusted_services         = ["bedrock.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "bedrock.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = [local.log_role_source_arn]
    }
  }

  inline_policies = {
    write-logs = { statements = local.log_role_statements }
  }
}

resource "aws_bedrock_model_invocation_logging_configuration" "this" {
  count = var.invocation_logs.create ? 1 : 0

  logging_config {
    text_data_delivery_enabled      = contains(var.invocation_logs.types, "text")
    image_data_delivery_enabled     = contains(var.invocation_logs.types, "image")
    embedding_data_delivery_enabled = contains(var.invocation_logs.types, "embedding")
    video_data_delivery_enabled     = contains(var.invocation_logs.types, "video")

    dynamic "cloudwatch_config" {
      for_each = local.logs_to_cloudwatch ? [1] : []

      content {
        log_group_name = module.log_group[0].name
        role_arn       = var.role == null ? module.role[0].arn : var.role.arn

        dynamic "large_data_delivery_s3_config" {
          for_each = var.invocation_logs.large_data_bucket == null ? [] : [var.invocation_logs.large_data_bucket]

          content {
            bucket_name = large_data_delivery_s3_config.value.name
            key_prefix  = large_data_delivery_s3_config.value.prefix
          }
        }
      }
    }

    dynamic "s3_config" {
      for_each = var.invocation_logs.s3_bucket == null ? [] : [var.invocation_logs.s3_bucket]

      content {
        bucket_name = s3_config.value.name
        key_prefix  = s3_config.value.prefix
      }
    }
  }

  depends_on = [module.role]
}
