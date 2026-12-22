resource "aws_lb_listener_rule" "this" {
  for_each = local.listener_rules

  listener_arn = aws_lb_listener.this[each.value.listener_key].arn
  priority     = each.value.priority

  dynamic "action" {
    for_each = local.action_steps[each.key]

    content {
      type  = action.value.type
      order = action.value.order

      dynamic "authenticate_cognito" {
        for_each = action.value.authenticate_cognito == null ? [] : [action.value.authenticate_cognito]

        content {
          user_pool_arn                       = authenticate_cognito.value.user_pool_arn
          user_pool_client_id                 = authenticate_cognito.value.user_pool_client_id
          user_pool_domain                    = authenticate_cognito.value.user_pool_domain
          on_unauthenticated_request          = authenticate_cognito.value.on_unauthenticated_request
          scope                               = authenticate_cognito.value.scope
          session_cookie_name                 = authenticate_cognito.value.session_cookie_name
          session_timeout                     = authenticate_cognito.value.session_timeout
          authentication_request_extra_params = authenticate_cognito.value.authentication_request_extra_params
        }
      }

      dynamic "forward" {
        for_each = action.value.forward == null ? [] : [action.value.forward]

        content {
          dynamic "target_group" {
            for_each = forward.value.target_groups

            content {
              arn    = aws_lb_target_group.this[target_group.key].arn
              weight = target_group.value.weight
            }
          }

          dynamic "stickiness" {
            for_each = forward.value.stickiness_duration == null ? [] : [forward.value.stickiness_duration]

            content {
              enabled  = true
              duration = stickiness.value
            }
          }
        }
      }

      dynamic "redirect" {
        for_each = action.value.redirect == null ? [] : [action.value.redirect]

        content {
          status_code = redirect.value.status_code
          protocol    = redirect.value.protocol
          host        = redirect.value.host
          port        = redirect.value.port
          path        = redirect.value.path
          query       = redirect.value.query
        }
      }

      dynamic "fixed_response" {
        for_each = action.value.fixed_response == null ? [] : [action.value.fixed_response]

        content {
          content_type = fixed_response.value.content_type
          status_code  = fixed_response.value.status_code
          message_body = fixed_response.value.message_body
        }
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.conditions.host_header == null ? [] : [each.value.conditions.host_header]

    content {
      host_header {
        values       = length(condition.value.values) > 0 ? condition.value.values : null
        regex_values = length(condition.value.regex_values) > 0 ? condition.value.regex_values : null
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.conditions.path_pattern == null ? [] : [each.value.conditions.path_pattern]

    content {
      path_pattern {
        values       = length(condition.value.values) > 0 ? condition.value.values : null
        regex_values = length(condition.value.regex_values) > 0 ? condition.value.regex_values : null
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.conditions.http_headers

    content {
      http_header {
        http_header_name = condition.value.name
        values           = length(condition.value.values) > 0 ? condition.value.values : null
        regex_values     = length(condition.value.regex_values) > 0 ? condition.value.regex_values : null
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.conditions.http_request_method == null ? [] : [each.value.conditions.http_request_method]

    content {
      http_request_method {
        values = condition.value
      }
    }
  }

  # All query string pairs form one condition; any pair matching satisfies it.
  dynamic "condition" {
    for_each = length(each.value.conditions.query_strings) == 0 ? [] : [each.value.conditions.query_strings]

    content {
      dynamic "query_string" {
        for_each = condition.value

        content {
          key   = query_string.value.key
          value = query_string.value.value
        }
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.conditions.source_ip == null ? [] : [each.value.conditions.source_ip]

    content {
      source_ip {
        values = condition.value
      }
    }
  }

  dynamic "transform" {
    for_each = each.value.transforms.host_header_rewrite == null ? [] : [each.value.transforms.host_header_rewrite]

    content {
      type = "host-header-rewrite"

      host_header_rewrite_config {
        rewrite {
          regex   = transform.value.regex
          replace = transform.value.replace
        }
      }
    }
  }

  dynamic "transform" {
    for_each = each.value.transforms.url_rewrite == null ? [] : [each.value.transforms.url_rewrite]

    content {
      type = "url-rewrite"

      url_rewrite_config {
        rewrite {
          regex   = transform.value.regex
          replace = transform.value.replace
        }
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.value.listener_key}-${split("/", each.key)[1]}" })
}
