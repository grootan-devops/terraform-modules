resource "aws_sesv2_configuration_set" "this" {
  configuration_set_name = local.rendered_name
  tags                   = local.tags

  delivery_options {
    tls_policy           = var.require_tls ? "REQUIRE" : "OPTIONAL"
    max_delivery_seconds = var.max_delivery_seconds
    sending_pool_name    = local.sending_pool_name
  }

  reputation_options {
    reputation_metrics_enabled = var.reputation_metrics || var.alarms.create
  }

  sending_options {
    sending_enabled = var.sending_enabled
  }

  dynamic "suppression_options" {
    for_each = var.suppressed_reasons == null ? [] : [sort(var.suppressed_reasons)]

    content {
      suppressed_reasons = suppression_options.value
    }
  }

  dynamic "tracking_options" {
    for_each = var.tracking == null ? [] : [var.tracking]

    content {
      custom_redirect_domain = tracking_options.value.domain
      https_policy           = local.https_policies[tracking_options.value.https]
    }
  }

  dynamic "vdm_options" {
    for_each = var.deliverability_manager == null ? [] : [var.deliverability_manager]

    content {
      dynamic "dashboard_options" {
        for_each = vdm_options.value.engagement_metrics == null ? [] : [vdm_options.value.engagement_metrics]

        content {
          engagement_metrics = dashboard_options.value ? "ENABLED" : "DISABLED"
        }
      }

      dynamic "guardian_options" {
        for_each = vdm_options.value.optimized_shared_delivery == null ? [] : [vdm_options.value.optimized_shared_delivery]

        content {
          optimized_shared_delivery = guardian_options.value ? "ENABLED" : "DISABLED"
        }
      }
    }
  }
}

resource "aws_sesv2_dedicated_ip_pool" "this" {
  count = local.new_pool ? 1 : 0

  pool_name    = local.rendered_name
  scaling_mode = upper(var.dedicated_ips.type)
  tags         = local.tags
}

resource "aws_sesv2_dedicated_ip_assignment" "this" {
  for_each = local.new_pool ? var.dedicated_ips.addresses : {}

  ip                    = each.value
  destination_pool_name = aws_sesv2_dedicated_ip_pool.this[0].pool_name
}
