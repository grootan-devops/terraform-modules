resource "aws_rum_app_monitor" "this" {
  name           = local.rendered_name
  domain         = var.domain
  cw_log_enabled = var.cw_log_enabled

  app_monitor_configuration {
    allow_cookies       = var.allow_cookies
    enable_xray         = var.enable_xray
    guest_role_arn      = var.guest_role_arn
    identity_pool_id    = local.identity_pool_id
    included_pages      = var.included_pages
    excluded_pages      = var.excluded_pages
    session_sample_rate = var.session_sample_rate
    telemetries         = var.telemetries
  }

  tags = local.tags
}
