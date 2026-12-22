resource "aws_synthetics_canary" "this" {
  name                 = local.canary_name
  artifact_s3_location = var.artifact_s3_location
  execution_role_arn   = module.execution_role.arn
  runtime_version      = var.runtime_version
  start_canary         = var.start_canary

  handler    = var.code.handler
  s3_bucket  = var.code.s3_bucket
  s3_key     = var.code.s3_key
  s3_version = var.code.s3_version

  success_retention_period = var.success_retention_days
  failure_retention_period = var.failure_retention_days

  artifact_config {
    s3_encryption {
      encryption_mode = "SSE-KMS"
      kms_key_arn     = data.aws_kms_key.this.arn
    }
  }

  schedule {
    expression = var.schedule_expression
  }

  run_config {
    timeout_in_seconds    = var.timeout_in_seconds
    memory_in_mb          = var.memory_in_mb
    active_tracing        = var.active_tracing
    environment_variables = var.environment_variables
  }

  tags = local.tags
}
