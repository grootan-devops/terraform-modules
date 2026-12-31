resource "aws_config_config_rule" "catalog" {
  for_each = local.catalog_rules

  name             = "${local.rendered_name}-${each.key}"
  description      = each.value.description
  input_parameters = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null
  tags             = merge(local.tags, { Name = "${local.rendered_name}-${each.key}", Service = each.value.service })

  source {
    owner             = "AWS"
    source_identifier = each.value.identifier
  }

  lifecycle {
    precondition {
      condition     = length(local.catalog_rules) + length(var.rules) <= 1000
      error_message = "AWS allows 1,000 rules for each account and Region. resources and rules have ${length(local.catalog_rules) + length(var.rules)}. Leave some out."
    }

    precondition {
      condition     = !contains(keys(var.rules), each.key)
      error_message = "The rule ${each.key} is in resources and in rules. Give yours another name."
    }
  }

  depends_on = [aws_config_configuration_recorder.this]
}

resource "aws_lambda_permission" "config" {
  for_each = { for key, rule in var.rules : key => rule.lambda_function_arn if rule.managed_rule == null && rule.policy == null }

  statement_id   = "${local.rendered_name}-config-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", each.value), 0, 7))
  qualifier      = try(split(":", each.value)[7], null)
  principal      = "config.amazonaws.com"
  source_account = local.account_id
}

# Every account of the organization calls the function, so no source account can be named.
resource "aws_lambda_permission" "organization" {
  for_each = { for key, rule in var.organization_rules : key => rule.lambda_function_arn if rule.managed_rule == null && rule.policy == null }

  statement_id  = "${local.rendered_name}-config-organization-${each.key}"
  action        = "lambda:InvokeFunction"
  function_name = join(":", slice(split(":", each.value), 0, 7))
  qualifier     = try(split(":", each.value)[7], null)
  principal     = "config.amazonaws.com"
}

resource "aws_config_config_rule" "own" {
  for_each = var.rules

  name                        = "${local.rendered_name}-${each.key}"
  description                 = each.value.description
  input_parameters            = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null
  maximum_execution_frequency = each.value.managed_rule != null && each.value.every_hours != null ? local.frequencies[tostring(each.value.every_hours)] : null
  tags                        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  source {
    owner             = each.value.managed_rule != null ? "AWS" : each.value.policy != null ? "CUSTOM_POLICY" : "CUSTOM_LAMBDA"
    source_identifier = each.value.managed_rule != null ? each.value.managed_rule : each.value.lambda_function_arn

    dynamic "source_detail" {
      for_each = each.value.managed_rule == null && each.value.on_change ? ["ConfigurationItemChangeNotification", "OversizedConfigurationItemChangeNotification"] : []

      content {
        message_type = source_detail.value
      }
    }

    dynamic "source_detail" {
      for_each = each.value.lambda_function_arn != null ? each.value.every_hours[*] : []

      content {
        message_type                = "ScheduledNotification"
        maximum_execution_frequency = local.frequencies[tostring(source_detail.value)]
      }
    }

    dynamic "custom_policy_details" {
      for_each = each.value.policy[*]

      content {
        policy_runtime            = "guard-2.x.x"
        policy_text               = custom_policy_details.value
        enable_debug_log_delivery = each.value.debug_logs
      }
    }
  }

  dynamic "evaluation_mode" {
    for_each = each.value.before_deploy ? ["DETECTIVE", "PROACTIVE"] : ["DETECTIVE"]

    content {
      mode = evaluation_mode.value
    }
  }

  dynamic "scope" {
    for_each = length(each.value.resource_types) > 0 || each.value.tag_key != null ? [each.value] : []

    content {
      compliance_resource_types = length(scope.value.resource_types) > 0 ? scope.value.resource_types : null
      compliance_resource_id    = scope.value.resource_id
      tag_key                   = scope.value.tag_key
      tag_value                 = scope.value.tag_value
    }
  }

  depends_on = [aws_config_configuration_recorder.this, aws_lambda_permission.config]
}

resource "aws_config_remediation_configuration" "this" {
  for_each = var.remediations

  config_rule_name           = try(local.rule_names[each.key], "missing")
  resource_type              = each.value.resource_type
  target_type                = "SSM_DOCUMENT"
  target_id                  = each.value.document
  target_version             = each.value.document_version
  automatic                  = each.value.automatic
  maximum_automatic_attempts = each.value.automatic ? each.value.attempts : null
  retry_attempt_seconds      = each.value.automatic ? each.value.retry_seconds : null

  dynamic "parameter" {
    for_each = merge(
      { for role in each.value.role_arn[*] : "AutomationAssumeRole" => { resource = null, value = role, values = null } },
      { for name in each.value.resource_parameter[*] : name => { resource = "RESOURCE_ID", value = null, values = null } },
      { for name, value in each.value.parameters : name => { resource = null, value = value, values = null } },
      { for name, values in each.value.list_parameters : name => { resource = null, value = length(values) == 1 ? values[0] : null, values = length(values) == 1 ? null : values } },
    )

    content {
      name           = parameter.key
      resource_value = parameter.value.resource
      static_value   = parameter.value.value
      static_values  = parameter.value.values
    }
  }

  execution_controls {
    ssm_controls {
      concurrent_execution_rate_percentage = each.value.parallel_percent
      error_percentage                     = each.value.error_percent
    }
  }

  lifecycle {
    precondition {
      condition     = contains(concat(keys(local.catalog_rules), keys(var.rules)), each.key)
      error_message = "remediations has ${each.key}, but this rule is not on. Turn on its service in resources, give the rule its values, or add it to rules."
    }

    precondition {
      condition     = length("${local.rendered_name}-${each.key}") <= 64
      error_message = "The rule ${local.rendered_name}-${each.key} has ${length("${local.rendered_name}-${each.key}")} characters, and the provider takes at most 64 for a repair. Add this check to rules with managed_rule and a short key, and to disabled_rules of its service. Or use a shorter application or name, which makes all rules again."
    }
  }
}

resource "aws_config_conformance_pack" "this" {
  for_each = var.conformance_packs

  name                   = "${local.rendered_name}-${each.key}"
  template_body          = each.value.template
  template_s3_uri        = each.value.template_s3_uri
  delivery_s3_bucket     = each.value.bucket_name
  delivery_s3_key_prefix = each.value.bucket_prefix

  dynamic "input_parameter" {
    for_each = each.value.parameters

    content {
      parameter_name  = input_parameter.key
      parameter_value = input_parameter.value
    }
  }

  depends_on = [aws_config_configuration_recorder.this]
}
