module "flow_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.flow_logs.cloudwatch.enabled ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-flow-logs"
  tags              = var.tags
  log_group_name    = local.flow_log_group_name
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.flow_logs.cloudwatch.retention_in_days
}

module "flow_log_role" {
  source = "../../security/iam/role"
  count  = local.create_flow_log_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-vpc-flow-logs-${terraform_data.region.output}"
  description              = "Lets VPC flow logs write to one log group."
  tags                     = var.tags
  trusted_services         = ["vpc-flow-logs.amazonaws.com"]
  managed_policy_arns      = var.flow_logs.cloudwatch.managed_policy_arns
  permissions_boundary_arn = var.flow_logs.cloudwatch.permissions_boundary_arn

  trust_conditions = local.flow_log_role_trust

  inline_policies = {
    write-logs = { statements = local.flow_log_role_statements }
  }
}

module "flow_log_firehose_role" {
  source = "../../security/iam/role"
  count  = local.create_firehose_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-vpc-flow-logs-firehose-${terraform_data.region.output}"
  description              = "Lets VPC flow logs send to a Firehose stream in another account."
  tags                     = var.tags
  trusted_services         = ["delivery.logs.amazonaws.com"]
  managed_policy_arns      = var.flow_logs.firehose.cross_account.managed_policy_arns
  permissions_boundary_arn = var.flow_logs.firehose.cross_account.permissions_boundary_arn

  inline_policies = {
    deliver-logs = { statements = local.firehose_role_statements }
  }
}

resource "aws_flow_log" "this" {
  for_each = local.flow_log_destinations

  vpc_id                     = aws_vpc.this.id
  traffic_type               = var.flow_logs.traffic_type
  max_aggregation_interval   = var.flow_logs.max_aggregation_interval
  log_format                 = var.flow_logs.log_format
  log_destination_type       = local.flow_log_destination_types[each.key]
  log_destination            = local.flow_log_destination_arns[each.key]
  iam_role_arn               = local.flow_log_role_arns[each.key]
  deliver_cross_account_role = each.key == "firehose" ? try(var.flow_logs.firehose.cross_account.role_arn, null) : null
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "destination_options" {
    for_each = each.key == "s3" ? [var.flow_logs.s3] : []

    content {
      file_format                = destination_options.value.file_format
      hive_compatible_partitions = destination_options.value.hive_compatible_partitions
      per_hour_partition         = destination_options.value.per_hour_partition
    }
  }

  depends_on = [module.flow_log_role, module.flow_log_firehose_role]
}

resource "aws_flow_log" "nat" {
  for_each = local.log_regional_nat_gateway ? local.flow_log_destinations : toset([])

  regional_nat_gateway_id    = aws_nat_gateway.this[0].id
  traffic_type               = var.flow_logs.traffic_type
  max_aggregation_interval   = var.flow_logs.max_aggregation_interval
  log_format                 = var.flow_logs.log_format
  log_destination_type       = local.flow_log_destination_types[each.key]
  log_destination            = local.flow_log_destination_arns[each.key]
  iam_role_arn               = local.flow_log_role_arns[each.key]
  deliver_cross_account_role = each.key == "firehose" ? try(var.flow_logs.firehose.cross_account.role_arn, null) : null
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-nat-${each.key}" })

  dynamic "destination_options" {
    for_each = each.key == "s3" ? [var.flow_logs.s3] : []

    content {
      file_format                = destination_options.value.file_format
      hive_compatible_partitions = destination_options.value.hive_compatible_partitions
      per_hour_partition         = destination_options.value.per_hour_partition
    }
  }

  depends_on = [module.flow_log_role, module.flow_log_firehose_role]
}
