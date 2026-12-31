resource "terraform_data" "region" {
  count = length(var.log_alarms) > 0 ? 1 : 0

  input = data.aws_region.current[0].region

  lifecycle {
    ignore_changes = [input]
  }
}

module "log_query_role" {
  source = "../../../security/iam/role"
  count  = length(var.log_alarms) > 0 && var.log_alarm_roles.query_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-log-alarm-query-${terraform_data.region[0].output}"
  description              = "Lets CloudWatch Logs run the searches of the log alarms of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["logs.amazonaws.com"]
  managed_policy_arns      = var.log_alarm_roles.query_policy_arns
  permissions_boundary_arn = var.log_alarm_roles.permissions_boundary_arn

  inline_policies = {
    search-logs = { json = jsonencode({ Version = "2012-10-17", Statement = local.log_query_statements }) }
  }
}

module "log_lines_role" {
  source = "../../../security/iam/role"
  count  = local.log_lines_on && var.log_alarm_roles.log_lines_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-log-alarm-lines-${terraform_data.region[0].output}"
  description              = "Lets CloudWatch put log lines into the messages of the log alarms of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["cloudwatch.amazonaws.com"]
  managed_policy_arns      = var.log_alarm_roles.log_lines_policy_arns
  permissions_boundary_arn = var.log_alarm_roles.permissions_boundary_arn

  inline_policies = {
    read-log-lines = { json = jsonencode({ Version = "2012-10-17", Statement = local.log_lines_statements }) }
  }
}
