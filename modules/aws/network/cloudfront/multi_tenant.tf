resource "aws_cloudfront_multitenant_distribution" "this" {
  count = local.standard ? 0 : 1

  enabled             = var.enabled
  comment             = local.comment
  default_root_object = local.index_file
  http_version        = var.http_version
  web_acl_id          = var.web_acl_arn
  tags                = local.tags

  dynamic "origin" {
    for_each = var.origins

    content {
      id                          = origin.key
      domain_name                 = origin.value.domain_name
      origin_path                 = origin.value.path
      origin_access_control_id    = contains(["s3", "lambda"], origin.value.type) ? aws_cloudfront_origin_access_control.this[origin.value.type].id : null
      connection_attempts         = origin.value.connect_attempts
      connection_timeout          = origin.value.connect_seconds
      response_completion_timeout = origin.value.complete_seconds

      dynamic "custom_header" {
        for_each = origin.value.headers

        content {
          header_name  = custom_header.key
          header_value = custom_header.value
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
      id = origin_group.key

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

      allowed_methods {
        items          = default_cache_behavior.value.allowed
        cached_methods = default_cache_behavior.value.allowed == tolist(["GET", "HEAD"]) || length(default_cache_behavior.value.allowed) == 2 ? ["GET", "HEAD"] : ["GET", "HEAD", "OPTIONS"]
      }

      dynamic "trusted_key_groups" {
        for_each = length(default_cache_behavior.value.key_group_ids) > 0 ? [default_cache_behavior.value.key_group_ids] : []

        content {
          enabled = true
          items   = trusted_key_groups.value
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
          event_type          = lambda_function_association.key
          lambda_function_arn = lambda_function_association.value.arn
          include_body        = lambda_function_association.value.include_body
        }
      }
    }
  }

  dynamic "cache_behavior" {
    for_each = slice(local.resolved_behaviors, 1, length(local.resolved_behaviors))

    content {
      path_pattern               = cache_behavior.value.path
      target_origin_id           = cache_behavior.value.target
      viewer_protocol_policy     = cache_behavior.value.viewer
      compress                   = cache_behavior.value.compress
      cache_policy_id            = cache_behavior.value.cache_policy_id
      origin_request_policy_id   = cache_behavior.value.request_policy_id
      response_headers_policy_id = cache_behavior.value.response_policy_id
      field_level_encryption_id  = cache_behavior.value.field_level_id
      realtime_log_config_arn    = cache_behavior.value.realtime_arn

      allowed_methods {
        items          = cache_behavior.value.allowed
        cached_methods = cache_behavior.value.allowed == tolist(["GET", "HEAD"]) || length(cache_behavior.value.allowed) == 2 ? ["GET", "HEAD"] : ["GET", "HEAD", "OPTIONS"]
      }

      dynamic "trusted_key_groups" {
        for_each = length(cache_behavior.value.key_group_ids) > 0 ? [cache_behavior.value.key_group_ids] : []

        content {
          enabled = true
          items   = trusted_key_groups.value
        }
      }

      dynamic "function_association" {
        for_each = cache_behavior.value.functions

        content {
          event_type   = "viewer-${function_association.key}"
          function_arn = aws_cloudfront_function.this[function_association.value].arn
        }
      }

      dynamic "lambda_function_association" {
        for_each = cache_behavior.value.lambda_functions

        content {
          event_type          = lambda_function_association.key
          lambda_function_arn = lambda_function_association.value.arn
          include_body        = lambda_function_association.value.include_body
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
      items            = local.country_rule.codes
    }
  }

  viewer_certificate {
    acm_certificate_arn            = var.certificate_arn
    cloudfront_default_certificate = var.certificate_arn == null ? true : null
    minimum_protocol_version       = var.certificate_arn == null ? null : var.minimum_tls
    ssl_support_method             = var.certificate_arn == null ? null : "sni-only"
  }

  tenant_config {
    dynamic "parameter_definition" {
      for_each = var.tenant_parameters

      content {
        name = parameter_definition.key

        definition {
          string_schema {
            required      = parameter_definition.value.required && parameter_definition.value.default == null
            default_value = parameter_definition.value.default
            comment       = parameter_definition.value.description
          }
        }
      }
    }
  }
}

resource "aws_cloudfront_connection_group" "this" {
  for_each = var.connection_groups

  name               = "${local.rendered_name}-${each.key}"
  enabled            = each.value.enabled
  ipv6_enabled       = each.value.ipv6
  anycast_ip_list_id = each.value.static_ips_id
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  # The tenants stop using it first. AWS refuses to delete what a tenant still uses.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_distribution_tenant" "this" {
  for_each = var.tenants

  name                = "${local.rendered_name}-${each.key}"
  distribution_id     = aws_cloudfront_multitenant_distribution.this[0].id
  connection_group_id = each.value.connection_group == null ? null : aws_cloudfront_connection_group.this[each.value.connection_group].id
  enabled             = each.value.enabled
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "domain" {
    for_each = each.value.domains

    content {
      domain = domain.value
    }
  }

  dynamic "parameter" {
    for_each = each.value.parameters

    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  dynamic "managed_certificate_request" {
    for_each = each.value.managed_certificate ? [sort(each.value.domains)[0]] : []

    content {
      primary_domain_name                         = managed_certificate_request.value
      validation_token_host                       = "cloudfront"
      certificate_transparency_logging_preference = "enabled"
    }
  }

  dynamic "customizations" {
    for_each = each.value.certificate_arn != null || each.value.web_acl_arn != null || each.value.without_waf || length(each.value.only_countries) > 0 ? [each.value] : []

    content {
      dynamic "certificate" {
        for_each = customizations.value.certificate_arn[*]

        content {
          arn = certificate.value
        }
      }

      dynamic "web_acl" {
        for_each = customizations.value.web_acl_arn != null || customizations.value.without_waf ? [customizations.value] : []

        content {
          action = web_acl.value.without_waf ? "disable" : "override"
          arn    = web_acl.value.web_acl_arn
        }
      }

      dynamic "geo_restriction" {
        for_each = length(customizations.value.only_countries) > 0 ? [customizations.value.only_countries] : []

        content {
          restriction_type = "whitelist"
          locations        = geo_restriction.value
        }
      }
    }
  }
}
