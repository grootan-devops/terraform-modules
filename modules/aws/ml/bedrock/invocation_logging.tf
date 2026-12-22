module "invocation_log_group" {
  source = "../../observability/cloudwatch/log-group"

  for_each = var.invocation_logging.create ? { this = true } : {}

  application       = var.application
  environment       = var.environment
  name              = var.name
  tags              = var.tags
  log_group_name    = local.invocation_log_group_name
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.invocation_logging.retention_in_days
}

# Account-wide setting: it applies to every model invoked in this account and Region.
resource "aws_bedrock_model_invocation_logging_configuration" "this" {
  for_each = var.invocation_logging.create ? { this = true } : {}

  logging_config {
    text_data_delivery_enabled      = var.invocation_logging.text_data
    image_data_delivery_enabled     = var.invocation_logging.image_data
    embedding_data_delivery_enabled = var.invocation_logging.embedding_data

    cloudwatch_config {
      log_group_name = module.invocation_log_group["this"].name
      role_arn       = var.invocation_logging.role_arn
    }
  }
}
