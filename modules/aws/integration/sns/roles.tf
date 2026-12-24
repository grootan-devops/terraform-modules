module "firehose_role" {
  source = "../../security/iam/role"
  count  = local.create_firehose_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-sns-firehose-${terraform_data.location.output.region}"
  description              = "Lets SNS put messages of ${local.topic_name} into Firehose."
  tags                     = var.tags
  trusted_services         = ["sns.amazonaws.com"]
  managed_policy_arns      = var.firehose_role.managed_policy_arns
  permissions_boundary_arn = var.firehose_role.permissions_boundary_arn

  inline_policies = {
    put-records = { statements = local.firehose_statements }
  }
}

module "delivery_log_role" {
  source = "../../security/iam/role"
  count  = var.delivery_logs.create && var.delivery_logs.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-sns-delivery-logs-${terraform_data.location.output.region}"
  description              = "Lets SNS write the delivery logs of ${local.topic_name}."
  tags                     = var.tags
  trusted_services         = ["sns.amazonaws.com"]
  managed_policy_arns      = var.delivery_logs.managed_policy_arns
  permissions_boundary_arn = var.delivery_logs.permissions_boundary_arn

  inline_policies = {
    write-logs = { statements = local.delivery_log_statements }
  }
}
