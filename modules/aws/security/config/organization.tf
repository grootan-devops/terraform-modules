resource "aws_config_organization_managed_rule" "this" {
  for_each = { for key, rule in var.organization_rules : key => rule if rule.managed_rule != null }

  name                        = "${local.rendered_name}-${each.key}"
  rule_identifier             = each.value.managed_rule
  description                 = each.value.description
  excluded_accounts           = length(each.value.excluded_accounts) > 0 ? each.value.excluded_accounts : null
  input_parameters            = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null
  resource_types_scope        = length(each.value.resource_types) > 0 ? each.value.resource_types : null
  resource_id_scope           = each.value.resource_id
  tag_key_scope               = each.value.tag_key
  tag_value_scope             = each.value.tag_value
  maximum_execution_frequency = each.value.every_hours == null ? null : local.frequencies[tostring(each.value.every_hours)]

  depends_on = [aws_config_configuration_recorder.this]
}

resource "aws_config_organization_custom_policy_rule" "this" {
  for_each = { for key, rule in var.organization_rules : key => rule if rule.policy != null }

  name                 = "${local.rendered_name}-${each.key}"
  policy_runtime       = "guard-2.x.x"
  policy_text          = each.value.policy
  trigger_types        = ["ConfigurationItemChangeNotification", "OversizedConfigurationItemChangeNotification"]
  description          = each.value.description
  excluded_accounts    = length(each.value.excluded_accounts) > 0 ? each.value.excluded_accounts : null
  input_parameters     = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null
  resource_types_scope = length(each.value.resource_types) > 0 ? each.value.resource_types : null
  resource_id_scope    = each.value.resource_id
  tag_key_scope        = each.value.tag_key
  tag_value_scope      = each.value.tag_value

  debug_log_delivery_accounts = length(each.value.debug_accounts) > 0 ? each.value.debug_accounts : null

  depends_on = [aws_config_configuration_recorder.this]
}

resource "aws_config_organization_custom_rule" "this" {
  for_each = { for key, rule in var.organization_rules : key => rule if rule.managed_rule == null && rule.policy == null }

  name                        = "${local.rendered_name}-${each.key}"
  lambda_function_arn         = each.value.lambda_function_arn
  trigger_types               = concat(each.value.on_change ? ["ConfigurationItemChangeNotification", "OversizedConfigurationItemChangeNotification"] : [], each.value.every_hours == null ? [] : ["ScheduledNotification"])
  description                 = each.value.description
  excluded_accounts           = length(each.value.excluded_accounts) > 0 ? each.value.excluded_accounts : null
  input_parameters            = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null
  resource_types_scope        = length(each.value.resource_types) > 0 ? each.value.resource_types : null
  resource_id_scope           = each.value.resource_id
  tag_key_scope               = each.value.tag_key
  tag_value_scope             = each.value.tag_value
  maximum_execution_frequency = each.value.every_hours == null ? null : local.frequencies[tostring(each.value.every_hours)]

  depends_on = [aws_config_configuration_recorder.this, aws_lambda_permission.organization]
}

resource "aws_config_organization_conformance_pack" "this" {
  for_each = var.organization_conformance_packs

  name                   = "${local.rendered_name}-${each.key}"
  template_body          = each.value.template
  template_s3_uri        = each.value.template_s3_uri
  delivery_s3_bucket     = each.value.bucket_name
  delivery_s3_key_prefix = each.value.bucket_prefix
  excluded_accounts      = length(each.value.excluded_accounts) > 0 ? each.value.excluded_accounts : null

  dynamic "input_parameter" {
    for_each = each.value.parameters

    content {
      parameter_name  = input_parameter.key
      parameter_value = input_parameter.value
    }
  }

  depends_on = [aws_config_configuration_recorder.this]
}
