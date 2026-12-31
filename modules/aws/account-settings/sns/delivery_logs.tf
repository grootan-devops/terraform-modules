module "delivery_log_role" {
  source = "../../security/iam/role"
  count  = var.delivery_logs.create && var.delivery_logs.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-sns-sms-logs-${terraform_data.location.output.region}"
  description              = "Lets SNS write the delivery logs of SMS."
  tags                     = var.tags
  trusted_services         = ["sns.amazonaws.com"]
  managed_policy_arns      = var.delivery_logs.managed_policy_arns
  permissions_boundary_arn = var.delivery_logs.permissions_boundary_arn

  inline_policies = {
    write-logs = { statements = local.delivery_log_statements }
  }
}

module "delivery_log_groups" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = local.log_group_names

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-sns-sms-${each.key}"
  tags              = var.tags
  log_group_name    = each.value
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.delivery_logs.retention_in_days

  depends_on = [data.aws_kms_key.this]
}
