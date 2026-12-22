resource "aws_appconfig_deployment_strategy" "this" {
  for_each = var.strategies

  name                           = "${local.rendered_name}-${each.key}"
  description                    = each.value.description
  deployment_duration_in_minutes = each.value.deployment_duration_in_minutes
  growth_factor                  = each.value.growth_factor
  growth_type                    = each.value.growth_type
  final_bake_time_in_minutes     = each.value.final_bake_time_in_minutes
  replicate_to                   = each.value.replicate_to
  tags                           = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })
}
