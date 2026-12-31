resource "aws_sfn_state_machine" "this" {
  name       = local.rendered_name
  type       = var.type
  definition = var.definition
  role_arn   = local.role_arn
  publish    = local.publish
  tags       = local.tags

  encryption_configuration {
    type                              = local.encryption_type
    kms_key_id                        = var.kms_key_arn
    kms_data_key_reuse_period_seconds = local.kms_data_key_reuse_period_seconds
  }

  logging_configuration {
    level                  = var.execution_logs.create ? var.execution_logs.level : "OFF"
    include_execution_data = var.execution_logs.create && var.execution_logs.include_data
    log_destination        = var.execution_logs.create ? "${module.log_group[0].arn}:*" : null
  }

  tracing_configuration {
    enabled = var.tracing_enabled
  }

  depends_on = [aws_sfn_activity.this, data.aws_kms_key.this, module.log_group, module.role]
}
