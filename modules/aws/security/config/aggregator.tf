resource "aws_config_configuration_aggregator" "this" {
  count = var.aggregator == null ? 0 : 1

  name = local.rendered_name
  tags = local.tags

  dynamic "account_aggregation_source" {
    for_each = var.aggregator.organization ? [] : [var.aggregator]

    content {
      account_ids = account_aggregation_source.value.account_ids
      all_regions = length(account_aggregation_source.value.regions) == 0 ? true : null
      regions     = length(account_aggregation_source.value.regions) > 0 ? account_aggregation_source.value.regions : null
    }
  }

  dynamic "organization_aggregation_source" {
    for_each = var.aggregator.organization ? [var.aggregator] : []

    content {
      role_arn    = module.aggregator_role[0].arn
      all_regions = length(organization_aggregation_source.value.regions) == 0 ? true : null
      regions     = length(organization_aggregation_source.value.regions) > 0 ? organization_aggregation_source.value.regions : null
    }
  }

  depends_on = [module.aggregator_role]
}

resource "aws_config_aggregate_authorization" "this" {
  for_each = var.allow_aggregation_by

  account_id            = each.value.account_id
  authorized_aws_region = each.value.region
  tags                  = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_config_connector" "azure" {
  for_each = var.azure_connectors

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  connector_configuration {
    azure {
      client_identifier = each.value.client_id
      tenant_identifier = each.value.tenant_id
    }
  }
}
