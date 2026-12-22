module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = length(var.logging.types) > 0 ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-control-plane"
  tags        = var.tags

  log_group_name    = local.log_group_name
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = "STANDARD"
}
