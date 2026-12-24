resource "aws_appconfig_application" "this" {
  name        = local.rendered_name
  description = var.description
  tags        = local.tags
}

resource "aws_appconfig_environment" "this" {
  for_each = var.environments

  application_id = aws_appconfig_application.this.id
  name           = each.key
  description    = each.value.description
  tags           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "monitor" {
    for_each = each.value.rollback_alarm_arns

    content {
      alarm_arn      = monitor.value
      alarm_role_arn = local.role_arns.monitor
    }
  }

  depends_on = [module.monitor_role]
}

resource "aws_appconfig_configuration_profile" "this" {
  for_each = var.profiles

  application_id     = aws_appconfig_application.this.id
  name               = each.key
  description        = each.value.description
  type               = local.profile_types[each.value.type]
  location_uri       = local.location_uris[each.key]
  retrieval_role_arn = each.value.hosted == null ? local.role_arns.retrieval : null
  kms_key_identifier = each.value.hosted == null ? null : var.kms_key_arn
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "validator" {
    for_each = [for schema in [each.value.json_schema] : schema if schema != null]

    content {
      type    = "JSON_SCHEMA"
      content = validator.value
    }
  }

  dynamic "validator" {
    for_each = [for function in [each.value.validator_function] : function.arn if function != null]

    content {
      type    = "LAMBDA"
      content = validator.value
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.secret == null || try(split(":", each.value.secret.arn)[3] == local.region && split(":", each.value.secret.arn)[4] == local.account_id, true)
      error_message = "profiles[\"${each.key}\"].secret.arn must be a secret of account ${local.account_id} in ${local.region}: AppConfig finds a secret by its name."
    }
  }

  depends_on = [aws_lambda_permission.validator, data.aws_kms_key.this, module.retrieval_role]
}

#trivy:ignore:AWS-0067
resource "aws_lambda_permission" "validator" {
  for_each = local.validator_functions

  statement_id   = "${local.rendered_name}-${replace(each.key, ".", "-")}"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", each.value), 0, 7))
  qualifier      = try(split(":", each.value)[7], null)
  principal      = "appconfig.amazonaws.com"
  source_account = local.account_id

  lifecycle {
    precondition {
      condition     = split(":", each.value)[3] == local.region && split(":", each.value)[4] == local.account_id
      error_message = "profiles[\"${each.key}\"].validator_function.arn must be a function in account ${local.account_id} and Region ${local.region}. Got ${each.value}."
    }
  }
}
