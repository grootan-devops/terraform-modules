resource "aws_rum_app_monitor" "this" {
  for_each = var.app_monitors

  name           = "${local.rendered_name}-${each.key}"
  domain_list    = each.value.domains
  cw_log_enabled = each.value.copy_to_logs
  tags           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  app_monitor_configuration {
    identity_pool_id    = each.value.identity_pool_id
    guest_role_arn      = each.value.guest_role_arn
    session_sample_rate = each.value.session_sample_rate
    telemetries         = each.value.telemetries
    allow_cookies       = each.value.allow_cookies
    enable_xray         = each.value.tracing
    included_pages      = each.value.included_pages
    excluded_pages      = each.value.excluded_pages
    favorite_pages      = each.value.favorite_pages
  }

  custom_events {
    status = each.value.custom_events ? "ENABLED" : "DISABLED"
  }
}

resource "aws_rum_metrics_destination" "this" {
  for_each = { for key, monitor in var.app_monitors : key => monitor if monitor.extended_metrics }

  app_monitor_name = aws_rum_app_monitor.this[each.key].name
  destination      = "CloudWatch"
}
