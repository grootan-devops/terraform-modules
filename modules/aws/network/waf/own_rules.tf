resource "aws_wafv2_ip_set" "this" {
  for_each = local.ip_lists

  name               = "${local.rendered_name}-${each.key}"
  scope              = local.scope
  ip_address_version = upper(each.value.version)
  addresses          = each.value.ranges
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_wafv2_rule_group" "own" {
  count = local.has_own_rules ? 1 : 0

  name       = "${local.rendered_name}-own-${var.own_rules_capacity}"
  scope      = local.scope
  capacity   = var.own_rules_capacity
  rules_json = local.own_rules_json
  tags       = merge(local.tags, { Name = "${local.rendered_name}-own" })

  dynamic "custom_response_body" {
    for_each = var.block_page[*]

    content {
      key          = "block-page"
      content_type = custom_response_body.value.content_type
      content      = custom_response_body.value.body
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.rendered_name}-own"
    sampled_requests_enabled   = true
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_wafv2_web_acl_rule" "own" {
  count = local.has_own_rules ? 1 : 0

  name        = "own-rules"
  priority    = 50
  web_acl_arn = aws_wafv2_web_acl.this.arn

  override_action {
    none {}
  }

  statement {
    rule_group_reference_statement {
      arn = aws_wafv2_rule_group.own[0].arn
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "own-rules"
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_web_acl_rule" "rule_group" {
  for_each = var.rule_groups

  name        = "group-${each.key}"
  priority    = each.value.priority
  web_acl_arn = aws_wafv2_web_acl.this.arn

  override_action {
    dynamic "none" {
      for_each = each.value.count_only ? [] : [true]
      content {}
    }

    dynamic "count" {
      for_each = each.value.count_only ? [true] : []
      content {}
    }
  }

  statement {
    rule_group_reference_statement {
      arn = each.value.arn

      dynamic "rule_action_override" {
        for_each = each.value.actions

        content {
          name = rule_action_override.key

          action_to_use {
            dynamic "allow" {
              for_each = rule_action_override.value == "allow" ? [true] : []
              content {}
            }

            dynamic "block" {
              for_each = rule_action_override.value == "block" ? [true] : []
              content {}
            }

            dynamic "captcha" {
              for_each = rule_action_override.value == "captcha" ? [true] : []
              content {}
            }

            dynamic "challenge" {
              for_each = rule_action_override.value == "challenge" ? [true] : []
              content {}
            }

            dynamic "count" {
              for_each = rule_action_override.value == "count" ? [true] : []
              content {}
            }
          }
        }
      }
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "group-${each.key}"
    sampled_requests_enabled   = true
  }
}
