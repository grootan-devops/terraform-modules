module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = local.log_group_names

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${each.key}-access-logs"
  tags              = var.tags
  log_group_name    = each.value
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.access_logs.cloudwatch.retention_in_days

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }
}

resource "aws_vpclattice_access_log_subscription" "service_network" {
  for_each = local.service_network_log_subscriptions

  resource_identifier      = aws_vpclattice_service_network.this[0].id
  destination_arn          = each.value.destination == "cloudwatch" ? module.log_group["service_network"].arn : local.log_destination_arns[each.value.destination]
  service_network_log_type = each.value.type
  tags                     = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  depends_on = [module.log_group]
}

resource "aws_vpclattice_access_log_subscription" "service" {
  for_each = local.service_log_subscriptions

  resource_identifier = aws_vpclattice_service.this[each.value.service].id
  destination_arn     = each.value.destination == "cloudwatch" ? module.log_group[each.value.service].arn : local.log_destination_arns[each.value.destination]
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  depends_on = [module.log_group]
}

resource "aws_vpclattice_access_log_subscription" "resource" {
  for_each = local.resource_log_subscriptions

  resource_identifier = aws_vpclattice_resource_configuration.this[each.value.resource].id
  destination_arn     = each.value.destination == "cloudwatch" ? module.log_group["resource_gateways"].arn : local.log_destination_arns[each.value.destination]
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  depends_on = [module.log_group]
}
