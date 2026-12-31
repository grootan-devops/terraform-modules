resource "aws_lb_listener" "ecs_release" {
  for_each = { for key, listener in var.listeners : key => listener if listener.ecs_release }

  load_balancer_arn        = aws_lb.this[0].arn
  port                     = each.value.port
  protocol                 = local.listener_protocols[each.key]
  certificate_arn          = local.listener_encrypted[each.key] ? (each.value.certificate_arn == null ? var.certificate_arn : each.value.certificate_arn) : null
  ssl_policy               = local.listener_encrypted[each.key] ? each.value.tls_policy : null
  alpn_policy              = each.value.alpn_policy
  tcp_idle_timeout_seconds = each.value.tcp_idle_seconds
  tags                     = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  default_action {
    order            = 1
    type             = "forward"
    target_group_arn = length(local.action_steps[each.key][0].forward) == 1 ? local.action_steps[each.key][0].forward[0].arn : null

    dynamic "forward" {
      for_each = length(local.action_steps[each.key][0].forward) > 1 ? [local.action_steps[each.key][0]] : []

      content {
        dynamic "target_group" {
          for_each = forward.value.forward

          content {
            arn    = target_group.value.arn
            weight = target_group.value.weight
          }
        }

        dynamic "stickiness" {
          for_each = forward.value.sticky_seconds[*]

          content {
            enabled  = true
            duration = stickiness.value
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [default_action]
  }
}

resource "aws_lb_listener_rule" "ecs_release" {
  for_each = { for key, rule in local.rules : key => rule if rule.ecs_release }

  listener_arn = local.listener_arns[each.value.listener]
  priority     = each.value.priority
  tags         = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  dynamic "action" {
    for_each = local.action_steps[each.key]

    content {
      order            = action.key + 1
      type             = action.value.type
      target_group_arn = action.value.type == "forward" && length(action.value.forward) == 1 ? action.value.forward[0].arn : null

      dynamic "forward" {
        for_each = action.value.type == "forward" && length(action.value.forward) > 1 ? [action.value] : []

        content {
          dynamic "target_group" {
            for_each = forward.value.forward

            content {
              arn    = target_group.value.arn
              weight = target_group.value.weight
            }
          }

          dynamic "stickiness" {
            for_each = forward.value.sticky_seconds[*]

            content {
              enabled  = true
              duration = stickiness.value
            }
          }
        }
      }

      dynamic "authenticate_cognito" {
        for_each = action.value.login[*]

        content {
          user_pool_arn                       = authenticate_cognito.value.user_pool_arn
          user_pool_client_id                 = authenticate_cognito.value.client_id
          user_pool_domain                    = authenticate_cognito.value.domain
          scope                               = authenticate_cognito.value.scope
          on_unauthenticated_request          = authenticate_cognito.value.without_login
          session_timeout                     = authenticate_cognito.value.session_seconds
          session_cookie_name                 = authenticate_cognito.value.session_cookie
          authentication_request_extra_params = authenticate_cognito.value.extra_parameters
        }
      }

      dynamic "jwt_validation" {
        for_each = action.value.jwt[*]

        content {
          issuer        = jwt_validation.value.issuer
          jwks_endpoint = jwt_validation.value.jwks_url

          dynamic "additional_claim" {
            for_each = jwt_validation.value.claims

            content {
              name   = additional_claim.key
              format = additional_claim.value.format
              values = additional_claim.value.values
            }
          }
        }
      }
    }
  }

  dynamic "condition" {
    for_each = length(each.value.hosts) + length(each.value.host_patterns) > 0 ? [each.value] : []

    content {
      host_header {
        values       = length(condition.value.hosts) > 0 ? condition.value.hosts : null
        regex_values = length(condition.value.host_patterns) > 0 ? condition.value.host_patterns : null
      }
    }
  }

  dynamic "condition" {
    for_each = length(each.value.paths) + length(each.value.path_patterns) > 0 ? [each.value] : []

    content {
      path_pattern {
        values       = length(condition.value.paths) > 0 ? condition.value.paths : null
        regex_values = length(condition.value.path_patterns) > 0 ? condition.value.path_patterns : null
      }
    }
  }

  dynamic "condition" {
    for_each = length(each.value.methods) > 0 ? [each.value.methods] : []

    content {
      http_request_method {
        values = condition.value
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.headers

    content {
      http_header {
        http_header_name = condition.key
        values           = condition.value
      }
    }
  }

  dynamic "condition" {
    for_each = length(each.value.query) > 0 ? [each.value.query] : []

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
    for_each = length(each.value.source_cidr_blocks) > 0 || each.value.ip_version != null ? [each.value] : []

    content {
      source_ip {
        values          = length(condition.value.source_cidr_blocks) > 0 ? condition.value.source_cidr_blocks : null
        ip_address_type = condition.value.ip_version
      }
    }
  }

  dynamic "transform" {
    for_each = each.value.rewrite_host[*]

    content {
      type = "host-header-rewrite"

      host_header_rewrite_config {
        rewrite {
          regex   = transform.value.pattern
          replace = transform.value.replacement
        }
      }
    }
  }

  dynamic "transform" {
    for_each = each.value.rewrite_path[*]

    content {
      type = "url-rewrite"

      url_rewrite_config {
        rewrite {
          regex   = transform.value.pattern
          replace = transform.value.replacement
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}
