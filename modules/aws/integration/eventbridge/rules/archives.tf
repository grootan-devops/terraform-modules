resource "aws_cloudwatch_event_archive" "this" {
  for_each = var.archives

  name               = "${local.rendered_name}-${each.key}"
  description        = coalesce(each.value.description, "Events of the bus ${local.bus_name}.")
  event_source_arn   = local.bus_arn
  event_pattern      = coalesce(each.value.pattern, jsonencode({ source = [{ exists = true }] }))
  retention_days     = each.value.retention_days
  kms_key_identifier = var.encryption == "customer_key" ? var.kms_key_arn : null

  lifecycle {
    postcondition {
      condition     = self.retention_days == each.value.retention_days
      error_message = "AWS still deletes the events of the archive ${self.name} after ${self.retention_days} days: the Terraform provider cannot change the days back to 0. Run: aws events update-archive --archive-name ${self.name} --retention-days 0. Then apply again. The archive stays, but until then AWS goes on deleting old events."
    }

    postcondition {
      condition     = var.encryption == "customer_key" || try(length(self.kms_key_identifier), 0) == 0
      error_message = "The archive ${self.name} still uses the old KMS key. Keep that key, or its events are lost. The README shows what to do, under What this module cannot set."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
