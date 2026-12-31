resource "aws_lambdaweb_function" "this" {
  function_name = local.rendered_name
  tags          = local.tags
}

resource "aws_lambdaweb_function_revision" "this" {
  for_each = var.revisions

  function_name = aws_lambdaweb_function.this.function_name
  description   = coalesce(each.value.description, each.key)
  kms_key_arn   = var.kms_key_arn

  build_config {
    code_config {
      s3_object {
        bucket     = each.value.code.bucket
        key        = each.value.code.key
        version_id = each.value.code.version_id
      }
    }

    runtime_config {
      runtime = each.value.runtime
    }
  }

  service_config {
    execution_role_arn              = local.execution_role_arn
    egress_network_connector_arn    = local.connector_arn
    environment_variables           = length(each.value.environment_variables) > 0 ? each.value.environment_variables : null
    timeout_seconds                 = each.value.timeout_seconds
    max_concurrency_per_environment = each.value.requests_per_environment

    telemetry_config {
      logging_config {
        log_group             = local.log_group_name
        application_log_level = var.logs.application_level
        system_log_level      = var.logs.system_level
      }
    }
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [module.execution_role, module.log_group, aws_cloudwatch_log_group.other_region, data.aws_kms_key.this]
}

resource "aws_lambdaweb_function_endpoint" "this" {
  for_each = var.endpoints

  function_name        = aws_lambdaweb_function.this.function_name
  endpoint_name        = each.key
  endpoint_type        = each.value.type
  regions              = length(each.value.regions) > 0 ? setunion(each.value.regions, [local.region]) : null
  auth_type            = each.value.public ? "ApplicationManaged" : "IamAuth"
  auto_deployment_mode = "Disabled"
  description          = each.value.description

  dynamic "revision_weight" {
    for_each = local.endpoint_weights[each.key]

    content {
      revision_id = aws_lambdaweb_function_revision.this[revision_weight.key].revision_id
      weight      = revision_weight.value
    }
  }

  dynamic "scaling_config" {
    for_each = each.value.max_environments[*]

    content {
      max_environments = scaling_config.value
    }
  }

  dynamic "throttle_config" {
    for_each = each.value.requests_per_second[*]

    content {
      rate_limit = throttle_config.value
    }
  }

  lifecycle {
    precondition {
      condition     = length(each.value.regions) == 0 || length(setsubtract(each.value.regions, [local.region])) > 0
      error_message = "endpoints[\"${each.key}\"].regions needs a Region other than ${local.region}, the one of the function."
    }
  }
}

resource "aws_lambdaweb_resource_policy" "this" {
  count = length(var.callers) > 0 ? 1 : 0

  resource_arn = aws_lambdaweb_function.this.arn
  policy       = local.caller_policy

  lifecycle {
    precondition {
      condition     = length(local.private_endpoints) > 0
      error_message = "callers needs an endpoint that is not public: AWS does not check callers of a public one."
    }
  }
}
