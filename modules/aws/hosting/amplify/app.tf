resource "aws_amplify_app" "this" {
  name        = local.rendered_name
  description = var.description
  platform    = "WEB"
  # Amplify gives the list back as JSON. Sent as YAML, each plan would show a change.
  custom_headers = var.custom_headers == null ? null : jsonencode(yamldecode(var.custom_headers).customHeaders)

  cache_config {
    type = var.cache_by_cookies ? "AMPLIFY_MANAGED" : "AMPLIFY_MANAGED_NO_COOKIES"
  }

  dynamic "custom_rule" {
    for_each = var.redirects

    content {
      source    = custom_rule.value.source
      target    = custom_rule.value.target
      status    = custom_rule.value.status
      condition = custom_rule.value.condition
    }
  }

  tags = local.tags
}

resource "aws_amplify_branch" "this" {
  for_each = var.branches

  app_id                  = aws_amplify_app.this.id
  branch_name             = each.key
  description             = each.value.description
  display_name            = each.value.display_name
  stage                   = each.value.stage
  enable_auto_build       = false
  enable_performance_mode = each.value.performance_mode
  enable_skew_protection  = each.value.skew_protection
  ttl                     = each.value.ttl_seconds == null ? null : tostring(each.value.ttl_seconds)
  tags                    = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
