resource "aws_api_gateway_domain_name" "this" {
  count = local.makes_domain ? 1 : 0

  domain_name                            = var.domain.name
  certificate_arn                        = var.endpoint.type == "REGIONAL" ? null : var.domain.certificate_arn
  regional_certificate_arn               = var.endpoint.type == "REGIONAL" ? var.domain.certificate_arn : null
  ownership_verification_certificate_arn = var.domain.ownership_certificate_arn
  security_policy                        = local.has_mutual_tls ? "TLS_1_2" : local.security_policy
  endpoint_access_mode                   = local.has_mutual_tls ? null : local.access_mode
  routing_mode                           = length(local.domain_rules) > 0 || var.domain.other_routing_rules ? "ROUTING_RULE_THEN_BASE_PATH_MAPPING" : "BASE_PATH_MAPPING_ONLY"
  policy                                 = local.is_private ? local.domain_policy : null
  tags                                   = merge(local.tags, { Name = var.domain.name })

  endpoint_configuration {
    types           = [var.endpoint.type]
    ip_address_type = var.endpoint.ip_address_type
  }

  dynamic "mutual_tls_authentication" {
    for_each = local.has_mutual_tls ? [var.domain.mutual_tls] : []

    content {
      truststore_uri     = mutual_tls_authentication.value.truststore_uri
      truststore_version = mutual_tls_authentication.value.truststore_version
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", var.domain.certificate_arn)[3] == (var.endpoint.type == "EDGE" ? "us-east-1" : local.region)
      error_message = "domain.certificate_arn must be a certificate in ${var.endpoint.type == "EDGE" ? "us-east-1" : local.region}. Got ${var.domain.certificate_arn}."
    }
  }
}

resource "aws_api_gateway_base_path_mapping" "this" {
  count = local.maps_base_path ? 1 : 0

  api_id         = aws_api_gateway_rest_api.this.id
  stage_name     = aws_api_gateway_stage.this.stage_name
  domain_name    = local.makes_domain ? aws_api_gateway_domain_name.this[0].domain_name : var.domain.name
  domain_name_id = !local.is_private ? null : local.makes_domain ? aws_api_gateway_domain_name.this[0].domain_name_id : var.domain.id
  base_path      = local.domain_base_path == "" ? null : local.domain_base_path
}

resource "aws_apigatewayv2_routing_rule" "this" {
  for_each = local.domain_rules

  domain_name = local.makes_domain ? aws_api_gateway_domain_name.this[0].domain_name : var.domain.name
  priority    = each.value.priority

  dynamic "condition" {
    for_each = each.value.base_path == null ? [] : [each.value.base_path]

    content {
      match_base_paths {
        any_of = [condition.value]
      }
    }
  }

  dynamic "condition" {
    for_each = each.value.headers

    content {
      match_headers {
        any_of {
          header     = condition.key
          value_glob = condition.value
        }
      }
    }
  }

  action {
    invoke_api {
      api_id          = aws_api_gateway_rest_api.this.id
      stage           = aws_api_gateway_stage.this.stage_name
      strip_base_path = each.value.strip_base_path
    }
  }
}

resource "aws_api_gateway_domain_name_access_association" "this" {
  for_each = local.is_private && local.makes_domain ? var.endpoint.vpc_endpoints : {}

  domain_name_arn                = aws_api_gateway_domain_name.this[0].arn
  access_association_source      = each.value
  access_association_source_type = "VPCE"
  tags                           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
