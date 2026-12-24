resource "aws_wafv2_web_acl" "this" {
  name          = local.rendered_name
  description   = "Web ACL ${local.rendered_name}"
  scope         = local.scope
  token_domains = length(var.token_domains) == 0 ? null : var.token_domains
  tags          = local.tags

  default_action {
    dynamic "allow" {
      for_each = var.default_action == "allow" ? [true] : []
      content {}
    }

    dynamic "block" {
      for_each = var.default_action == "block" ? [true] : []
      content {}
    }
  }

  dynamic "association_config" {
    for_each = var.body_limit_kb == 16 ? [] : ["KB_${var.body_limit_kb}"]

    content {
      request_body {
        dynamic "cloudfront" {
          for_each = var.scope == "cloudfront" ? [association_config.value] : []

          content {
            default_size_inspection_limit = cloudfront.value
          }
        }

        dynamic "api_gateway" {
          for_each = var.scope == "regional" ? [association_config.value] : []

          content {
            default_size_inspection_limit = api_gateway.value
          }
        }

        dynamic "cognito_user_pool" {
          for_each = var.scope == "regional" ? [association_config.value] : []

          content {
            default_size_inspection_limit = cognito_user_pool.value
          }
        }
      }
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = local.rendered_name
    sampled_requests_enabled   = true
  }

  lifecycle {
    ignore_changes = [rule]

    precondition {
      condition     = local.capacity <= 5000
      error_message = "The rules need ${local.capacity} capacity units, and AWS allows 5000. Remove a set of managed_rules or lower own_rules_capacity."
    }
  }

  depends_on = [data.aws_region.current]
}

resource "aws_wafv2_web_acl_association" "this" {
  for_each = var.association_arns

  resource_arn = each.value
  web_acl_arn  = aws_wafv2_web_acl.this.arn

  depends_on = [
    aws_wafv2_web_acl_rule.managed,
    aws_wafv2_web_acl_rule.own,
    aws_wafv2_web_acl_rule.rule_group,
  ]
}

resource "aws_wafv2_api_key" "this" {
  count = length(var.captcha_key_domains) == 0 ? 0 : 1

  scope         = local.scope
  token_domains = var.captcha_key_domains
}
