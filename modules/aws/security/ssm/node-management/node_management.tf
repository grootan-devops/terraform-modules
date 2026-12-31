resource "aws_ssm_document" "this" {
  for_each = var.documents

  name            = "${local.rendered_name}-${each.key}"
  document_type   = each.value.type
  document_format = each.value.type == "ChangeCalendar" ? "TEXT" : can(jsondecode(each.value.content)) ? "JSON" : "YAML"
  content         = each.value.content
  target_type     = each.value.target_type
  version_name    = each.value.version_name
  permissions     = each.value.public ? { type = "Share", account_ids = "All" } : null
  tags            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_ssm_association" "this" {
  for_each = var.associations

  association_name                 = "${local.rendered_name}-${each.key}"
  name                             = local.document_names[coalesce(each.value.document, each.value.runbook)]
  document_version                 = each.value.document_version
  schedule_expression              = each.value.schedule
  apply_only_at_cron_interval      = !each.value.run_now
  automation_target_parameter_name = each.value.target_parameter
  calendar_names                   = each.value.calendars == null ? null : [for ref in each.value.calendars : local.calendar_arns[ref]]
  compliance_severity              = each.value.severity
  sync_compliance                  = "AUTO"
  max_concurrency                  = length(local.association_targets[each.key]) == 0 ? null : each.value.max_concurrency
  max_errors                       = length(local.association_targets[each.key]) == 0 ? null : each.value.max_errors
  tags                             = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  parameters = merge(
    each.value.runbook == null || !local.automation_role_in_use ? {} : { AutomationAssumeRole = local.automation_role_arn },
    each.value.parameters,
  )

  dynamic "targets" {
    for_each = local.association_targets[each.key]

    content {
      key    = targets.value.key
      values = targets.value.values
    }
  }

  dynamic "output_location" {
    for_each = each.value.output[*]

    content {
      s3_bucket_name = output_location.value.bucket_name
      s3_key_prefix  = output_location.value.prefix
      s3_region      = output_location.value.region
    }
  }

  depends_on = [module.automation_role]
}

resource "aws_ssm_resource_data_sync" "this" {
  for_each = var.data_syncs

  name = "${local.rendered_name}-${each.key}"

  s3_destination {
    bucket_name = each.value.bucket_name
    region      = coalesce(each.value.region, local.region)
    prefix      = each.value.prefix
    kms_key_arn = each.value.kms_key_arn
    sync_format = "JsonSerDe"

    dynamic "destination_data_sharing" {
      for_each = each.value.share_with_organization ? ["Organization"] : []

      content {
        destination_data_sharing_type = destination_data_sharing.value
      }
    }
  }
}
