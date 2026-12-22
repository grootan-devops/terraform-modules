resource "aws_appconfig_application" "this" {
  name        = local.rendered_name
  description = "AppConfig application for ${var.application} in ${var.environment}"
  tags        = local.tags

  lifecycle {
    precondition {
      condition     = length(local.rendered_name) <= 64
      error_message = "The AppConfig application name ${local.rendered_name} has ${length(local.rendered_name)} characters. Allowed: at most 64. Shorten application, environment or name."
    }
  }
}

resource "aws_appconfig_environment" "this" {
  for_each = var.environments

  application_id = aws_appconfig_application.this.id
  name           = each.key
  description    = each.value.description
  tags           = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "monitor" {
    for_each = each.value.monitors

    content {
      alarm_arn      = monitor.value.alarm_arn
      alarm_role_arn = monitor.value.alarm_role_arn
    }
  }
}
