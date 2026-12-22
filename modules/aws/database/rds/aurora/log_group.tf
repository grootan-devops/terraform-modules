module "log_group" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.log_group_names

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${each.key}"
  tags              = var.tags
  log_group_name    = each.value
  kms_key_arn       = data.aws_kms_key.this.arn
  retention_in_days = var.logging.retention_in_days
  log_group_class   = "STANDARD"
}
