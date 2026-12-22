resource "aws_appconfig_deployment" "this" {
  for_each = var.deployments

  application_id           = aws_appconfig_application.this.id
  environment_id           = aws_appconfig_environment.this[each.value.environment].environment_id
  configuration_profile_id = aws_appconfig_configuration_profile.this[each.value.profile].configuration_profile_id
  deployment_strategy_id   = try(aws_appconfig_deployment_strategy.this[each.value.strategy].id, each.value.strategy)
  configuration_version    = each.value.configuration_version != null ? each.value.configuration_version : try(tostring(aws_appconfig_hosted_configuration_version.this[each.value.profile].version_number), "")
  description              = each.value.description
  tags                     = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = contains(keys(var.environments), each.value.environment)
      error_message = "Deployment ${each.key} names environment ${each.value.environment}, which is not a key of environments."
    }
    precondition {
      condition     = contains(keys(var.profiles), each.value.profile)
      error_message = "Deployment ${each.key} names profile ${each.value.profile}, which is not a key of profiles."
    }
    precondition {
      condition     = startswith(each.value.strategy, "AppConfig.") || contains(keys(var.strategies), each.value.strategy)
      error_message = "Deployment ${each.key} names strategy ${each.value.strategy}. Allowed: a key of strategies, or a predefined AppConfig.* ID."
    }
    precondition {
      condition     = each.value.configuration_version != null || contains(keys(local.hosted_profiles), each.value.profile)
      error_message = "Deployment ${each.key} uses an SSM profile and needs configuration_version (the SSM parameter version to deploy)."
    }
  }
}
