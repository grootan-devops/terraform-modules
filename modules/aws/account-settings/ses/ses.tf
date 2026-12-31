resource "aws_sesv2_account_suppression_attributes" "this" {
  count = var.suppressed_reasons == null ? 0 : 1

  suppressed_reasons = var.suppressed_reasons
}

resource "aws_sesv2_account_vdm_attributes" "this" {
  count = var.virtual_deliverability_manager == null ? 0 : 1

  vdm_enabled = var.virtual_deliverability_manager.enabled ? "ENABLED" : "DISABLED"

  dynamic "dashboard_attributes" {
    for_each = var.virtual_deliverability_manager.enabled ? [1] : []

    content {
      engagement_metrics = var.virtual_deliverability_manager.engagement_metrics ? "ENABLED" : "DISABLED"
    }
  }

  dynamic "guardian_attributes" {
    for_each = var.virtual_deliverability_manager.enabled ? [1] : []

    content {
      optimized_shared_delivery = var.virtual_deliverability_manager.optimized_shared_delivery ? "ENABLED" : "DISABLED"
    }
  }
}
