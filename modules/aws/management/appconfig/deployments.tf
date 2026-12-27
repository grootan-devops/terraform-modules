resource "aws_appconfig_deployment_strategy" "this" {
  for_each = var.strategies

  name                           = "${local.rendered_name}-${each.key}"
  description                    = each.value.description
  deployment_duration_in_minutes = each.value.duration_minutes
  growth_type                    = each.value.growth_type
  growth_factor                  = each.value.growth_percent
  final_bake_time_in_minutes     = each.value.bake_minutes
  replicate_to                   = "NONE"
  tags                           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_appconfig_deployment" "this" {
  for_each = local.deployments_by_terraform

  application_id           = aws_appconfig_application.this.id
  environment_id           = aws_appconfig_environment.this[each.value.environment].environment_id
  configuration_profile_id = aws_appconfig_configuration_profile.this[each.value.profile].configuration_profile_id
  configuration_version    = each.value.hosted ? tostring(aws_appconfig_hosted_configuration_version.this[each.value.profile].version_number) : each.value.version
  deployment_strategy_id   = startswith(each.value.strategy, "AppConfig.") ? each.value.strategy : aws_appconfig_deployment_strategy.this[each.value.strategy].id
  kms_key_identifier       = var.kms_key_arn
  tags                     = merge(local.tags, { Name = substr("${local.rendered_name}-${replace(each.key, "/", "-")}", 0, 256) })

  depends_on = [aws_appconfig_extension_association.events, aws_appconfig_extension_association.this]
}

resource "aws_appconfig_deployment" "first" {
  for_each = local.deployments_by_hand

  application_id           = aws_appconfig_application.this.id
  environment_id           = aws_appconfig_environment.this[each.value.environment].environment_id
  configuration_profile_id = aws_appconfig_configuration_profile.this[each.value.profile].configuration_profile_id
  configuration_version    = tostring(aws_appconfig_hosted_configuration_version.first[each.value.profile].version_number)
  deployment_strategy_id   = startswith(each.value.strategy, "AppConfig.") ? each.value.strategy : aws_appconfig_deployment_strategy.this[each.value.strategy].id
  kms_key_identifier       = var.kms_key_arn
  tags                     = merge(local.tags, { Name = substr("${local.rendered_name}-${replace(each.key, "/", "-")}", 0, 256) })

  lifecycle {
    ignore_changes = [configuration_version, deployment_strategy_id, kms_key_identifier]
  }

  depends_on = [aws_appconfig_extension_association.events, aws_appconfig_extension_association.this]
}
