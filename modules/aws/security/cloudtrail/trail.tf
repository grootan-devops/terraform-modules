resource "aws_cloudtrail" "this" {
  name                          = local.rendered_name
  s3_bucket_name                = var.bucket_name
  s3_key_prefix                 = var.bucket_prefix
  kms_key_id                    = var.kms_key_arn
  enable_logging                = var.enabled
  enable_log_file_validation    = true
  is_multi_region_trail         = var.all_regions
  include_global_service_events = var.all_regions
  is_organization_trail         = var.organization
  recursive_logging             = var.record_own_deliveries
  sns_topic_name                = var.files_topic_arn
  cloud_watch_logs_group_arn    = var.logs.create ? "${module.logs[0].arn}:*" : null
  cloud_watch_logs_role_arn     = var.logs.create ? (var.role != null ? var.role.arn : module.role[0].arn) : null
  tags                          = local.tags

  dynamic "advanced_event_selector" {
    for_each = local.event_selectors

    content {
      name = advanced_event_selector.value.name

      dynamic "field_selector" {
        for_each = advanced_event_selector.value.fields

        content {
          field           = field_selector.value.field
          equals          = field_selector.value.equals
          starts_with     = field_selector.value.starts_with
          not_starts_with = field_selector.value.not_starts_with
          ends_with       = field_selector.value.ends_with
          not_ends_with   = field_selector.value.not_ends_with
          not_equals      = field_selector.value.not_equals
        }
      }
    }
  }

  dynamic "insight_selector" {
    for_each = var.insights

    content {
      insight_type = { call_rate = "ApiCallRateInsight", error_rate = "ApiErrorRateInsight" }[insight_selector.value]
    }
  }

  depends_on = [module.role]
}

resource "aws_cloudtrail_organization_delegated_admin_account" "this" {
  count = var.delegated_admin_account_id == null ? 0 : 1

  account_id = var.delegated_admin_account_id
}
