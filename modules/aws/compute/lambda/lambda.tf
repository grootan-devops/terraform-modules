resource "aws_lambda_function" "this" {
  function_name = local.function_name
  description   = var.function.description
  role          = module.role.arn
  package_type  = local.package_type
  publish       = true
  publish_to    = var.capacity_provider == null ? null : "LATEST_PUBLISHED"

  image_uri               = var.package.image_uri
  filename                = var.package.filename
  source_code_hash        = var.package.source_code_hash
  s3_bucket               = var.package.s3_bucket
  s3_key                  = var.package.s3_key
  s3_object_version       = var.package.s3_object_version
  runtime                 = var.package.runtime
  handler                 = var.package.handler
  code_signing_config_arn = var.code_signing_config_arn

  architectures                  = [var.function.architecture]
  memory_size                    = var.function.memory_size
  timeout                        = var.function.timeout
  reserved_concurrent_executions = var.function.reserved_concurrent_executions
  layers                         = var.function.layers

  kms_key_arn        = local.kms_key_arn
  source_kms_key_arn = local.package_type == "Zip" ? local.kms_key_arn : null

  replace_security_groups_on_destroy = try(length(var.network.replacement_security_group_ids) > 0, false)
  replacement_security_group_ids     = try(length(var.network.replacement_security_group_ids) > 0, false) ? var.network.replacement_security_group_ids : null
  skip_destroy                       = false

  tags = local.tags

  dynamic "image_config" {
    for_each = var.package.image_config == null ? [] : [var.package.image_config]

    content {
      command           = image_config.value.command
      entry_point       = image_config.value.entry_point
      working_directory = image_config.value.working_directory
    }
  }

  dynamic "environment" {
    for_each = length(var.function.environment_variables) == 0 ? [] : [var.function.environment_variables]

    content {
      variables = environment.value
    }
  }

  ephemeral_storage {
    size = var.function.ephemeral_storage_mb
  }

  tracing_config {
    mode = var.function.tracing_mode
  }

  # Referencing the log group child orders the function after its log group, so Lambda never
  # creates an unencrypted group with no retention.
  logging_config {
    log_format            = var.logging.log_format
    application_log_level = var.logging.application_log_level
    system_log_level      = var.logging.system_log_level
    log_group             = module.log_group.name
  }

  dynamic "vpc_config" {
    for_each = var.network == null ? [] : [var.network]

    content {
      subnet_ids                  = vpc_config.value.subnet_ids
      security_group_ids          = concat([aws_security_group.this[0].id], vpc_config.value.additional_security_group_ids)
      ipv6_allowed_for_dual_stack = vpc_config.value.ipv6_allowed_for_dual_stack
    }
  }

  dynamic "file_system_config" {
    for_each = var.function.file_system == null ? [] : [var.function.file_system]

    content {
      arn              = file_system_config.value.access_point_arn
      local_mount_path = file_system_config.value.local_mount_path
    }
  }

  dynamic "snap_start" {
    for_each = var.function.snap_start ? ["PublishedVersions"] : []

    content {
      apply_on = snap_start.value
    }
  }

  dynamic "durable_config" {
    for_each = var.function.durable == null ? [] : [var.function.durable]

    content {
      execution_timeout = durable_config.value.execution_timeout
      retention_period  = durable_config.value.retention_period
      kms_key_arn       = local.kms_key_arn
    }
  }

  dynamic "capacity_provider_config" {
    for_each = var.capacity_provider == null ? [] : [var.capacity_provider]

    content {
      lambda_managed_instances_capacity_provider_config {
        capacity_provider_arn                     = capacity_provider_config.value.arn
        execution_environment_memory_gib_per_vcpu = capacity_provider_config.value.execution_environment_memory_gib_per_vcpu
        per_execution_environment_max_concurrency = capacity_provider_config.value.per_execution_environment_max_concurrency
      }
    }
  }

  timeouts {
    delete = "60m"
  }

  # The inline policies must exist before Lambda checks the role (VPC network interfaces).
  depends_on = [module.role]

  lifecycle {
    # A re-created execution role invalidates the KMS grant Lambda made for the old role.
    replace_triggered_by = [terraform_data.role_identity]

    precondition {
      condition     = local.image == null ? true : local.image.region == local.region
      error_message = "package.image_uri ${coalesce(var.package.image_uri, "null")} is in Region ${try(local.image.region, "null")}. Allowed: an ECR repository in the function's Region ${local.region}."
    }

    precondition {
      condition     = var.network == null || !var.ha.multi_az || length(distinct([for subnet in data.aws_subnet.network : subnet.availability_zone])) >= 2
      error_message = "ha.multi_az is true but network.subnet_ids span ${length(distinct([for subnet in data.aws_subnet.network : subnet.availability_zone]))} Availability Zone(s) (${join(", ", distinct([for subnet in data.aws_subnet.network : subnet.availability_zone]))}). Allowed: subnets in at least two AZs, or ha.multi_az = false."
    }

    precondition {
      condition     = alltrue([for arn in local.arn_inputs : try(split(":", arn)[1], "") == local.partition])
      error_message = "ARN inputs in another partition than ${local.partition}: ${join(", ", [for arn in local.arn_inputs : arn if try(split(":", arn)[1], "") != local.partition])}. Allowed: ARNs in the current partition."
    }

    precondition {
      condition     = var.async_invoke.on_success_arn == null ? true : var.async_invoke.on_success_arn != local.function_arn && !startswith(var.async_invoke.on_success_arn, "${local.function_arn}:")
      error_message = "async_invoke.on_success_arn ${coalesce(var.async_invoke.on_success_arn, "null")} is this function (${local.function_arn}). Allowed: a destination other than the function itself (a loop otherwise)."
    }
  }
}

resource "aws_lambda_function_recursion_config" "this" {
  function_name  = aws_lambda_function.this.function_name
  recursive_loop = var.function.recursive_loop
}

resource "aws_lambda_runtime_management_config" "this" {
  count = var.function.runtime_management == null ? 0 : 1

  function_name       = aws_lambda_function.this.function_name
  update_runtime_on   = var.function.runtime_management.update_runtime_on
  runtime_version_arn = var.function.runtime_management.runtime_version_arn
}

# Managed Instances publish to $LATEST.PUBLISHED; scaling applies to that qualifier.
resource "aws_lambda_function_scaling_config" "this" {
  count = try(var.capacity_provider.scaling, null) == null ? 0 : 1

  function_name = aws_lambda_function.this.function_name
  qualifier     = "$LATEST.PUBLISHED"

  function_scaling_config {
    min_execution_environments = var.capacity_provider.scaling.min_execution_environments
    max_execution_environments = var.capacity_provider.scaling.max_execution_environments
  }
}
