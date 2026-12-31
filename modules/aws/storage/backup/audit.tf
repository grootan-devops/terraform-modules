resource "aws_backup_framework" "this" {
  count = var.audit == null ? 0 : 1

  name        = local.underscored
  description = "Rules for the backups of ${local.rendered_name}"
  tags        = local.tags

  dynamic "control" {
    for_each = local.audit_controls

    content {
      name = control.key

      dynamic "input_parameter" {
        for_each = control.value

        content {
          name  = input_parameter.key
          value = input_parameter.value
        }
      }

      dynamic "scope" {
        for_each = contains(local.audit_scoped_controls, control.key) ? local.audit_scope : []

        content {
          tags                      = length(scope.value.tags) == 0 ? null : scope.value.tags
          compliance_resource_types = length(scope.value.types) == 0 ? null : scope.value.types
        }
      }
    }
  }
}

resource "aws_backup_report_plan" "this" {
  for_each = var.reports == null ? toset([]) : var.reports.about

  name        = "${local.underscored}_${each.key}"
  description = "Daily report about ${each.key} of ${local.rendered_name}"
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  report_delivery_channel {
    s3_bucket_name = var.reports.bucket_name
    s3_key_prefix  = var.reports.prefix
    formats        = var.reports.formats
  }

  report_setting {
    report_template      = local.report_templates[each.key]
    framework_arns       = each.key == "compliance" ? [aws_backup_framework.this[0].arn] : null
    number_of_frameworks = each.key == "compliance" ? 1 : null
    accounts             = each.key == "compliance" || length(var.reports.accounts) == 0 ? null : var.reports.accounts
    organization_units   = each.key == "compliance" || length(var.reports.organization_units) == 0 ? null : var.reports.organization_units
    regions              = each.key == "compliance" || length(var.reports.regions) == 0 ? null : var.reports.regions
  }
}
