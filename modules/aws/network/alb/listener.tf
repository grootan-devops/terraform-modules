resource "aws_lb_listener" "this" {
  for_each = var.listeners

  load_balancer_arn = aws_lb.this.arn
  port              = each.value.port
  protocol          = each.value.protocol
  certificate_arn   = each.value.protocol == "HTTPS" ? each.value.certificate_arn : null
  ssl_policy        = each.value.protocol == "HTTPS" ? coalesce(each.value.ssl_policy, local.default_ssl_policy) : null

  routing_http_response_server_enabled                                = each.value.response_headers.server_enabled
  routing_http_response_strict_transport_security_header_value        = each.value.response_headers.strict_transport_security
  routing_http_response_content_security_policy_header_value          = each.value.response_headers.content_security_policy
  routing_http_response_x_content_type_options_header_value           = each.value.response_headers.x_content_type_options
  routing_http_response_x_frame_options_header_value                  = each.value.response_headers.x_frame_options
  routing_http_response_access_control_allow_origin_header_value      = each.value.response_headers.access_control_allow_origin
  routing_http_response_access_control_allow_methods_header_value     = each.value.response_headers.access_control_allow_methods
  routing_http_response_access_control_allow_headers_header_value     = each.value.response_headers.access_control_allow_headers
  routing_http_response_access_control_allow_credentials_header_value = each.value.response_headers.access_control_allow_credentials
  routing_http_response_access_control_expose_headers_header_value    = each.value.response_headers.access_control_expose_headers
  routing_http_response_access_control_max_age_header_value           = each.value.response_headers.access_control_max_age

  routing_http_request_x_amzn_mtls_clientcert_header_name               = each.value.request_header_names.mtls_clientcert
  routing_http_request_x_amzn_mtls_clientcert_issuer_header_name        = each.value.request_header_names.mtls_clientcert_issuer
  routing_http_request_x_amzn_mtls_clientcert_leaf_header_name          = each.value.request_header_names.mtls_clientcert_leaf
  routing_http_request_x_amzn_mtls_clientcert_serial_number_header_name = each.value.request_header_names.mtls_clientcert_serial_number
  routing_http_request_x_amzn_mtls_clientcert_subject_header_name       = each.value.request_header_names.mtls_clientcert_subject
  routing_http_request_x_amzn_mtls_clientcert_validity_header_name      = each.value.request_header_names.mtls_clientcert_validity
  routing_http_request_x_amzn_tls_cipher_suite_header_name              = each.value.request_header_names.tls_cipher_suite
  routing_http_request_x_amzn_tls_version_header_name                   = each.value.request_header_names.tls_version

  dynamic "mutual_authentication" {
    for_each = each.value.mutual_authentication == null ? [] : [each.value.mutual_authentication]

    content {
      mode                             = mutual_authentication.value.mode
      trust_store_arn                  = mutual_authentication.value.trust_store_arn
      advertise_trust_store_ca_names   = mutual_authentication.value.advertise_trust_store_ca_names
      ignore_client_certificate_expiry = mutual_authentication.value.ignore_client_certificate_expiry
    }
  }

  dynamic "default_action" {
    for_each = local.action_steps[each.key]

    content {
      type  = default_action.value.type
      order = default_action.value.order

      dynamic "authenticate_cognito" {
        for_each = default_action.value.authenticate_cognito == null ? [] : [default_action.value.authenticate_cognito]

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
        for_each = default_action.value.forward == null ? [] : [default_action.value.forward]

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
        for_each = default_action.value.redirect == null ? [] : [default_action.value.redirect]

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
        for_each = default_action.value.fixed_response == null ? [] : [default_action.value.fixed_response]

        content {
          content_type = fixed_response.value.content_type
          status_code  = fixed_response.value.status_code
          message_body = fixed_response.value.message_body
        }
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = each.value.certificate_arn == null ? true : split(":", each.value.certificate_arn)[3] == data.aws_region.current.region && split(":", each.value.certificate_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "listeners.${each.key}.certificate_arn ${coalesce(each.value.certificate_arn, "null")} is not in this account and Region (${data.aws_caller_identity.current.account_id}, ${data.aws_region.current.region}). Allowed: an ACM certificate in the load balancer's account and Region."
    }
  }
}
