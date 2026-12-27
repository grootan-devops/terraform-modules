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

      content {
        dynamic "custom_response" {
          for_each = local.default_block_page

          content {
            response_code            = custom_response.value.status
            custom_response_body_key = "block-page"

            dynamic "response_header" {
              for_each = custom_response.value.headers

              content {
                name  = response_header.key
                value = response_header.value
              }
            }
          }
        }
      }
    }
  }

  dynamic "custom_response_body" {
    for_each = local.default_block_page

    content {
      key          = "block-page"
      content_type = custom_response_body.value.content_type
      content      = custom_response_body.value.body
    }
  }

  dynamic "captcha_config" {
    for_each = var.token_valid_seconds.captcha[*]

    content {
      immunity_time_property {
        immunity_time = captcha_config.value
      }
    }
  }

  dynamic "challenge_config" {
    for_each = var.token_valid_seconds.challenge[*]

    content {
      immunity_time_property {
        immunity_time = challenge_config.value
      }
    }
  }

  dynamic "data_protection_config" {
    for_each = length(var.hidden_data) == 0 ? [] : [var.hidden_data]

    content {
      dynamic "data_protection" {
        for_each = data_protection_config.value

        content {
          action = data_protection.value.hash ? "HASH" : "SUBSTITUTION"

          field {
            field_type = { header = "SINGLE_HEADER", cookie = "SINGLE_COOKIE", query_argument = "SINGLE_QUERY_ARGUMENT", query = "QUERY_STRING", body = "BODY" }[data_protection.value.field]
            field_keys = length(data_protection.value.keys) == 0 ? null : data_protection.value.keys
          }
        }
      }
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

        dynamic "verified_access_instance" {
          for_each = var.scope == "regional" ? [association_config.value] : []

          content {
            default_size_inspection_limit = verified_access_instance.value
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
