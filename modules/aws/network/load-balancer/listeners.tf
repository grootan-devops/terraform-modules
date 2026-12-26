resource "aws_lb_listener" "this" {
  for_each = { for key, listener in var.listeners : key => listener if !listener.ecs_release }

  load_balancer_arn        = aws_lb.this[0].arn
  port                     = each.value.port
  protocol                 = local.listener_protocols[each.key]
  certificate_arn          = local.listener_encrypted[each.key] ? (each.value.certificate_arn == null ? var.certificate_arn : each.value.certificate_arn) : null
  ssl_policy               = local.listener_encrypted[each.key] ? each.value.tls_policy : null
  alpn_policy              = each.value.alpn_policy
  tcp_idle_timeout_seconds = each.value.tcp_idle_seconds
  tags                     = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  routing_http_response_server_enabled                                = var.type == "application" ? !each.value.response_headers.hide_server : null
  routing_http_response_strict_transport_security_header_value        = local.response_headers[each.key].strict_transport_security
  routing_http_response_content_security_policy_header_value          = local.response_headers[each.key].content_security_policy
  routing_http_response_x_frame_options_header_value                  = local.response_headers[each.key].x_frame_options
  routing_http_response_x_content_type_options_header_value           = local.response_headers[each.key].x_content_type_options
  routing_http_response_access_control_allow_origin_header_value      = local.response_headers[each.key].allow_origin
  routing_http_response_access_control_allow_methods_header_value     = local.response_headers[each.key].allow_methods
  routing_http_response_access_control_allow_headers_header_value     = local.response_headers[each.key].allow_headers
  routing_http_response_access_control_allow_credentials_header_value = local.response_headers[each.key].allow_credentials
  routing_http_response_access_control_expose_headers_header_value    = local.response_headers[each.key].expose_headers
  routing_http_response_access_control_max_age_header_value           = local.response_headers[each.key].max_age

  routing_http_request_x_amzn_mtls_clientcert_header_name               = lookup(each.value.request_header_names, "client_certificate", null)
  routing_http_request_x_amzn_mtls_clientcert_issuer_header_name        = lookup(each.value.request_header_names, "client_certificate_issuer", null)
  routing_http_request_x_amzn_mtls_clientcert_leaf_header_name          = lookup(each.value.request_header_names, "client_certificate_leaf", null)
  routing_http_request_x_amzn_mtls_clientcert_serial_number_header_name = lookup(each.value.request_header_names, "client_certificate_serial_number", null)
  routing_http_request_x_amzn_mtls_clientcert_subject_header_name       = lookup(each.value.request_header_names, "client_certificate_subject", null)
  routing_http_request_x_amzn_mtls_clientcert_validity_header_name      = lookup(each.value.request_header_names, "client_certificate_validity", null)
  routing_http_request_x_amzn_tls_version_header_name                   = lookup(each.value.request_header_names, "tls_version", null)
  routing_http_request_x_amzn_tls_cipher_suite_header_name              = lookup(each.value.request_header_names, "tls_cipher_suite", null)

  dynamic "default_action" {
    for_each = local.action_steps[each.key]

    content {
      order            = default_action.key + 1
      type             = default_action.value.type
      target_group_arn = default_action.value.type == "forward" && length(default_action.value.forward) == 1 ? default_action.value.forward[0].arn : null

      dynamic "forward" {
        for_each = default_action.value.type == "forward" && length(default_action.value.forward) > 1 ? [default_action.value] : []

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

      dynamic "redirect" {
        for_each = default_action.value.redirect[*]

        content {
          host        = redirect.value.host
          path        = redirect.value.path
          port        = redirect.value.port
          protocol    = redirect.value.protocol
          query       = redirect.value.query
          status_code = redirect.value.permanent ? "HTTP_301" : "HTTP_302"
        }
      }

      dynamic "fixed_response" {
        for_each = default_action.value.response[*]

        content {
          status_code  = tostring(fixed_response.value.status)
          content_type = fixed_response.value.content_type
          message_body = fixed_response.value.body
        }
      }

      dynamic "authenticate_cognito" {
        for_each = default_action.value.login[*]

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
        for_each = default_action.value.jwt[*]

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

  # Sent as off too: without the block the provider keeps what AWS has, and clients would need a certificate for ever.
  dynamic "mutual_authentication" {
    for_each = var.type == "application" && local.listener_encrypted[each.key] && each.value.client_certificates == null ? ["off"] : []

    content {
      mode = "off"
    }
  }

  dynamic "mutual_authentication" {
    for_each = each.value.client_certificates[*]

    content {
      mode                             = mutual_authentication.value.only_pass_on ? "passthrough" : "verify"
      trust_store_arn                  = mutual_authentication.value.trust_store == null ? mutual_authentication.value.trust_store_arn : aws_lb_trust_store.this[mutual_authentication.value.trust_store].arn
      ignore_client_certificate_expiry = mutual_authentication.value.only_pass_on ? null : mutual_authentication.value.ignore_expiry
      advertise_trust_store_ca_names   = mutual_authentication.value.only_pass_on ? null : mutual_authentication.value.advertise_authorities ? "on" : "off"
    }
  }
}

resource "aws_lb_listener" "redirect_http" {
  count = local.redirects_http ? 1 : 0

  load_balancer_arn = aws_lb.this[0].arn
  port              = 80
  protocol          = "HTTP"
  tags              = merge(local.tags, { Name = "${local.rendered_name}-redirect-http" })

  default_action {
    type = "redirect"

    redirect {
      protocol    = "HTTPS"
      port        = tostring(local.https_ports[0])
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener_certificate" "this" {
  for_each = local.listener_certificates

  listener_arn    = local.listener_arns[each.value.listener]
  certificate_arn = each.value.certificate_arn
}

resource "aws_lb_listener_rule" "this" {
  for_each = { for key, rule in local.rules : key => rule if !rule.ecs_release }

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

      dynamic "redirect" {
        for_each = action.value.redirect[*]

        content {
          host        = redirect.value.host
          path        = redirect.value.path
          port        = redirect.value.port
          protocol    = redirect.value.protocol
          query       = redirect.value.query
          status_code = redirect.value.permanent ? "HTTP_301" : "HTTP_302"
        }
      }

      dynamic "fixed_response" {
        for_each = action.value.response[*]

        content {
          status_code  = tostring(fixed_response.value.status)
          content_type = fixed_response.value.content_type
          message_body = fixed_response.value.body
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
}
