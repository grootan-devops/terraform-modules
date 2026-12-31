resource "aws_appconfig_extension" "this" {
  for_each = local.own_extensions

  name        = local.extension_names[each.key]
  description = each.value.description
  tags        = merge(local.tags, { Name = local.extension_names[each.key] })

  dynamic "action_point" {
    for_each = each.value.functions

    content {
      point = action_point.key

      action {
        name     = "${each.key}-${lower(replace(action_point.key, "_", "-"))}"
        uri      = action_point.value
        role_arn = local.role_arns.extension
      }
    }
  }

  dynamic "action_point" {
    for_each = each.value.notify

    content {
      point = action_point.key

      action {
        name = "${each.key}-${lower(replace(action_point.key, "_", "-"))}"
        uri  = action_point.value
      }
    }
  }

  dynamic "parameter" {
    for_each = each.value.parameters

    content {
      name     = parameter.key
      required = false
    }
  }

  depends_on = [module.extension_role]
}

resource "aws_appconfig_extension_association" "this" {
  for_each = local.attachments

  extension_arn = contains(keys(local.own_extensions), each.value.label) ? aws_appconfig_extension.this[each.value.label].arn : var.extensions[each.value.label].arn
  resource_arn  = local.attachment_arns[each.value.target]
  parameters    = each.value.parameters
}
