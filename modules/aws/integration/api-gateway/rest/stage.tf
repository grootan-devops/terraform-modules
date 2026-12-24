resource "aws_api_gateway_deployment" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  description = "Published by Terraform."
  triggers    = { version = var.canary == null ? local.version : var.canary.stable_version }

  depends_on = [aws_api_gateway_rest_api_policy.this]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_deployment" "canary" {
  count = var.canary == null ? 0 : 1

  rest_api_id = aws_api_gateway_rest_api.this.id
  description = "Canary, published by Terraform."
  triggers    = { version = local.version }

  depends_on = [aws_api_gateway_rest_api_policy.this]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_documentation_version" "this" {
  count = var.documentation == null ? 0 : 1

  rest_api_id = aws_api_gateway_rest_api.this.id
  version     = var.documentation.version
  description = var.documentation.description

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_client_certificate" "this" {
  count = var.backend_certificate.create ? 1 : 0

  description = "Shows the backends of ${local.rendered_name} that API Gateway calls."
  tags        = local.tags

  lifecycle {
    create_before_destroy = true
  }
}

#trivy:ignore:AWS-0001
#trivy:ignore:AWS-0003
resource "aws_api_gateway_stage" "this" {
  rest_api_id           = aws_api_gateway_rest_api.this.id
  deployment_id         = aws_api_gateway_deployment.this.id
  stage_name            = var.stage_name
  description           = "Published by Terraform."
  variables             = var.stage_variables
  cache_cluster_enabled = var.cache != null
  cache_cluster_size    = var.cache == null ? null : var.cache.size
  client_certificate_id = var.backend_certificate.existing == null ? one(aws_api_gateway_client_certificate.this[*].id) : var.backend_certificate.existing.arn
  documentation_version = one(aws_api_gateway_documentation_version.this[*].version)
  xray_tracing_enabled  = var.xray_tracing
  tags                  = local.tags

  depends_on = [module.canary_access_log_group]

  dynamic "access_log_settings" {
    for_each = var.access_logs.create ? [true] : []

    content {
      destination_arn = var.access_logs.firehose == null ? module.access_log_group[0].arn : var.access_logs.firehose.arn
      format          = var.access_logs.format == null ? local.access_log_format : var.access_logs.format
    }
  }

  dynamic "canary_settings" {
    for_each = var.canary == null ? [] : [var.canary]

    content {
      deployment_id            = aws_api_gateway_deployment.canary[0].id
      percent_traffic          = canary_settings.value.percent_traffic
      stage_variable_overrides = canary_settings.value.variables
      use_stage_cache          = false
    }
  }

  lifecycle {
    precondition {
      condition     = var.cache == null || anytrue([for route in values(local.route_settings) : route.cache_seconds != null])
      error_message = "cache needs at least one route with cache_seconds. Without it you would pay for a cache that nobody uses."
    }
  }
}

#trivy:ignore:AWS-0190
resource "aws_api_gateway_method_settings" "stage" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this.stage_name
  method_path = "*/*"

  settings {
    metrics_enabled                            = var.detailed_metrics
    logging_level                              = var.execution_logs.create ? var.execution_logs.level : "OFF"
    data_trace_enabled                         = var.execution_logs.create && var.execution_logs.full_messages
    throttling_rate_limit                      = local.throttling.rate
    throttling_burst_limit                     = local.throttling.burst
    caching_enabled                            = false
    cache_data_encrypted                       = true
    require_authorization_for_cache_control    = true
    unauthorized_cache_control_header_strategy = "FAIL_WITH_403"
  }
}

#trivy:ignore:AWS-0190
resource "aws_api_gateway_method_settings" "this" {
  for_each = local.route_settings

  rest_api_id = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this.stage_name
  method_path = each.value.path

  settings {
    metrics_enabled                            = var.detailed_metrics
    logging_level                              = var.execution_logs.create ? var.execution_logs.level : "OFF"
    data_trace_enabled                         = var.execution_logs.create && var.execution_logs.full_messages
    throttling_rate_limit                      = each.value.rate
    throttling_burst_limit                     = each.value.burst
    caching_enabled                            = each.value.cache_seconds != null
    cache_ttl_in_seconds                       = each.value.cache_seconds
    cache_data_encrypted                       = true
    require_authorization_for_cache_control    = true
    unauthorized_cache_control_header_strategy = "FAIL_WITH_403"
  }

  depends_on = [aws_api_gateway_method_settings.stage]
}

resource "aws_wafv2_web_acl_association" "this" {
  count = var.web_acl == null ? 0 : 1

  resource_arn = aws_api_gateway_stage.this.arn
  web_acl_arn  = var.web_acl.arn
}
