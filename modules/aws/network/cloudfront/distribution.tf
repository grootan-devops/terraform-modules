#trivy:ignore:AWS-0010
#trivy:ignore:AWS-0011
resource "aws_cloudfront_distribution" "this" {
  count = local.standard ? 1 : 0

  enabled                         = var.enabled
  staging                         = var.staging
  comment                         = local.comment
  aliases                         = var.domain_names
  default_root_object             = local.index_file
  http_version                    = var.http_version
  is_ipv6_enabled                 = var.ipv6
  price_class                     = { all = "PriceClass_All", most = "PriceClass_200", cheapest = "PriceClass_100" }[var.edge_locations]
  web_acl_id                      = var.web_acl_arn
  anycast_ip_list_id              = local.static_ips_id
  continuous_deployment_policy_id = var.rollout == null ? null : aws_cloudfront_continuous_deployment_policy.this[0].id
  retain_on_delete                = var.keep_on_destroy
  wait_for_deployment             = true
  tags                            = local.tags

  dynamic "origin" {
    for_each = var.origins

    content {
      origin_id                   = origin.key
      domain_name                 = origin.value.domain_name
      origin_path                 = origin.value.path
      origin_access_control_id    = contains(["s3", "lambda"], origin.value.type) ? aws_cloudfront_origin_access_control.this[origin.value.type].id : null
      connection_attempts         = origin.value.connect_attempts
      connection_timeout          = origin.value.connect_seconds
      response_completion_timeout = origin.value.complete_seconds

      dynamic "custom_header" {
        for_each = origin.value.headers

        content {
          name  = custom_header.key
          value = custom_header.value
        }
      }

      dynamic "custom_origin_config" {
        for_each = contains(["web", "lambda"], origin.value.type) ? [origin.value] : []

        content {
          http_port                = custom_origin_config.value.http_port
          https_port               = custom_origin_config.value.https_port
          origin_protocol_policy   = local.protocols[custom_origin_config.value.protocol]
          origin_ssl_protocols     = ["TLSv1.2"]
          origin_read_timeout      = custom_origin_config.value.read_seconds
          origin_keepalive_timeout = custom_origin_config.value.keepalive_seconds
          ip_address_type          = custom_origin_config.value.ip_type

          dynamic "origin_mtls_config" {
            for_each = custom_origin_config.value.client_certificate_arn[*]

            content {
              client_certificate_arn = origin_mtls_config.value
            }
          }
        }
      }

      dynamic "vpc_origin_config" {
        for_each = origin.value.type == "private" ? [local.vpc_origin_ids[origin.key]] : []

        content {
          vpc_origin_id            = vpc_origin_config.value
          origin_read_timeout      = origin.value.read_seconds
          origin_keepalive_timeout = origin.value.keepalive_seconds
          owner_account_id         = origin.value.vpc_origin_account_id
        }
      }

      dynamic "origin_shield" {
        for_each = origin.value.shield_region[*]

        content {
          enabled              = true
          origin_shield_region = origin_shield.value
        }
      }
    }
  }

  dynamic "origin_group" {
    for_each = var.origin_groups

    content {
      origin_id = origin_group.key

      failover_criteria {
        status_codes = origin_group.value.on_status
      }

      member {
        origin_id = origin_group.value.first
      }

      member {
        origin_id = origin_group.value.second
      }
    }
  }

  dynamic "default_cache_behavior" {
    for_each = [local.resolved_behaviors[0]]

    content {
      target_origin_id           = default_cache_behavior.value.target
      viewer_protocol_policy     = default_cache_behavior.value.viewer
      compress                   = default_cache_behavior.value.compress
      cache_policy_id            = default_cache_behavior.value.cache_policy_id
      origin_request_policy_id   = default_cache_behavior.value.request_policy_id
      response_headers_policy_id = default_cache_behavior.value.response_policy_id
      field_level_encryption_id  = default_cache_behavior.value.field_level_id
      realtime_log_config_arn    = default_cache_behavior.value.realtime_arn
      allowed_methods            = default_cache_behavior.value.allowed
      cached_methods             = length(default_cache_behavior.value.allowed) == 2 ? ["GET", "HEAD"] : ["GET", "HEAD", "OPTIONS"]
      trusted_key_groups         = length(default_cache_behavior.value.key_group_ids) > 0 ? default_cache_behavior.value.key_group_ids : null

      dynamic "grpc_config" {
        for_each = default_cache_behavior.value.grpc ? [true] : []

        content {
          enabled = true
        }
      }

      dynamic "function_association" {
        for_each = default_cache_behavior.value.functions

        content {
          event_type   = "viewer-${function_association.key}"
          function_arn = aws_cloudfront_function.this[function_association.value].arn
        }
      }

      dynamic "lambda_function_association" {
        for_each = default_cache_behavior.value.lambda_functions

        content {
          event_type   = lambda_function_association.key
          lambda_arn   = lambda_function_association.value.arn
          include_body = lambda_function_association.value.include_body
        }
      }
    }
  }

  dynamic "ordered_cache_behavior" {
    for_each = slice(local.resolved_behaviors, 1, length(local.resolved_behaviors))

    content {
      path_pattern               = ordered_cache_behavior.value.path
      target_origin_id           = ordered_cache_behavior.value.target
      viewer_protocol_policy     = ordered_cache_behavior.value.viewer
      compress                   = ordered_cache_behavior.value.compress
      cache_policy_id            = ordered_cache_behavior.value.cache_policy_id
      origin_request_policy_id   = ordered_cache_behavior.value.request_policy_id
      response_headers_policy_id = ordered_cache_behavior.value.response_policy_id
      field_level_encryption_id  = ordered_cache_behavior.value.field_level_id
      realtime_log_config_arn    = ordered_cache_behavior.value.realtime_arn
      allowed_methods            = ordered_cache_behavior.value.allowed
      cached_methods             = length(ordered_cache_behavior.value.allowed) == 2 ? ["GET", "HEAD"] : ["GET", "HEAD", "OPTIONS"]
      trusted_key_groups         = length(ordered_cache_behavior.value.key_group_ids) > 0 ? ordered_cache_behavior.value.key_group_ids : null

      dynamic "grpc_config" {
        for_each = ordered_cache_behavior.value.grpc ? [true] : []

        content {
          enabled = true
        }
      }

      dynamic "function_association" {
        for_each = ordered_cache_behavior.value.functions

        content {
          event_type   = "viewer-${function_association.key}"
          function_arn = aws_cloudfront_function.this[function_association.value].arn
        }
      }

      dynamic "lambda_function_association" {
        for_each = ordered_cache_behavior.value.lambda_functions

        content {
          event_type   = lambda_function_association.key
          lambda_arn   = lambda_function_association.value.arn
          include_body = lambda_function_association.value.include_body
        }
      }
    }
  }

  dynamic "custom_error_response" {
    for_each = local.error_pages

    content {
      error_code            = tonumber(custom_error_response.key)
      response_page_path    = custom_error_response.value.page
      response_code         = custom_error_response.value.page == null ? null : custom_error_response.value.status == null ? custom_error_response.key : custom_error_response.value.status
      error_caching_min_ttl = custom_error_response.value.cache_seconds
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = local.country_rule.type
      locations        = local.country_rule.codes
    }
  }

  viewer_certificate {
    acm_certificate_arn            = var.certificate_arn
    cloudfront_default_certificate = var.certificate_arn == null ? true : null
    minimum_protocol_version       = var.certificate_arn == null ? null : var.minimum_tls
    ssl_support_method             = var.certificate_arn == null ? null : "sni-only"
  }

  dynamic "viewer_mtls_config" {
    for_each = var.client_certificates[*]

    content {
      mode = viewer_mtls_config.value.mode

      trust_store_config {
        trust_store_id                 = viewer_mtls_config.value.trust_store_id != null ? viewer_mtls_config.value.trust_store_id : aws_cloudfront_trust_store.this[0].id
        advertise_trust_store_ca_names = viewer_mtls_config.value.show_ca_names
        ignore_certificate_expiry      = viewer_mtls_config.value.allow_expired
      }
    }
  }

  dynamic "connection_function_association" {
    for_each = aws_cloudfront_connection_function.this

    content {
      id = connection_function_association.value.id
    }
  }

  dynamic "cache_tag_config" {
    for_each = var.cache_tag_header[*]

    content {
      header_name = cache_tag_config.value
    }
  }
}

resource "aws_cloudfront_continuous_deployment_policy" "this" {
  count = var.rollout == null ? 0 : 1

  enabled = var.rollout.enabled

  staging_distribution_dns_names {
    items    = [var.rollout.staging_domain_name]
    quantity = 1
  }

  traffic_config {
    type = var.rollout.header == null ? "SingleWeight" : "SingleHeader"

    dynamic "single_weight_config" {
      for_each = var.rollout.header == null ? [var.rollout.percent / 100] : []

      content {
        weight = single_weight_config.value

        dynamic "session_stickiness_config" {
          for_each = var.rollout.sticky_seconds[*]

          content {
            idle_ttl    = session_stickiness_config.value
            maximum_ttl = session_stickiness_config.value
          }
        }
      }
    }

    dynamic "single_header_config" {
      for_each = var.rollout.header[*]

      content {
        header = single_header_config.value
        value  = var.rollout.value
      }
    }
  }
}

resource "aws_cloudfront_monitoring_subscription" "this" {
  count = var.extra_metrics ? 1 : 0

  distribution_id = aws_cloudfront_distribution.this[0].id

  monitoring_subscription {
    realtime_metrics_subscription_config {
      realtime_metrics_subscription_status = "Enabled"
    }
  }
}
