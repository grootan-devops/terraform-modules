resource "terraform_data" "optional_settings" {
  input = {
    sender_id     = var.default_sender_id != null
    usage_report  = var.usage_report_bucket_name != null
    delivery_logs = var.delivery_logs.create
  }
}

resource "aws_sns_sms_preferences" "this" {
  monthly_spend_limit                   = var.monthly_spend_limit
  default_sms_type                      = var.default_sms_type
  default_sender_id                     = var.default_sender_id
  usage_report_s3_bucket                = var.usage_report_bucket_name
  delivery_status_iam_role_arn          = var.delivery_logs.create ? local.delivery_log_role_arn : null
  delivery_status_success_sampling_rate = var.delivery_logs.create ? tostring(var.delivery_logs.success_sample_rate) : null

  lifecycle {
    replace_triggered_by = [terraform_data.optional_settings]

    postcondition {
      condition     = var.default_sender_id != null || try(length(self.default_sender_id), 0) == 0
      error_message = "AWS still has the sender ID \"${coalesce(self.default_sender_id, "none")}\", which this module did not set, and the provider cannot remove it. ${local.clear_hint}"
    }

    postcondition {
      condition     = var.usage_report_bucket_name != null || try(length(self.usage_report_s3_bucket), 0) == 0
      error_message = "AWS still sends the daily report to the bucket \"${coalesce(self.usage_report_s3_bucket, "none")}\", which this module did not set, and the provider cannot remove it. ${local.clear_hint}"
    }

    postcondition {
      condition     = var.delivery_logs.create || try(length(self.delivery_status_iam_role_arn), 0) == 0 && try(length(self.delivery_status_success_sampling_rate), 0) == 0
      error_message = "AWS still has a role or a sample rate for delivery logs, which this module did not set, and the provider cannot remove them. ${local.clear_hint}"
    }
  }

  depends_on = [module.delivery_log_groups, module.delivery_log_role]
}
