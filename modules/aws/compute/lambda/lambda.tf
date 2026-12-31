module "log_group" {
  source = "../../observability/cloudwatch/log-group"

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-lambda"
  tags              = var.tags
  log_group_name    = "/aws/lambda/${local.name}"
  encryption        = var.encryption
  kms_key_arn       = local.kms_key_arn
  retention_in_days = var.logs.retention_in_days
  log_group_class   = var.logs.infrequent ? "INFREQUENT_ACCESS" : "STANDARD"
}

#trivy:ignore:AWS-0066
resource "aws_lambda_function" "pipeline" {
  count = local.pipeline ? 1 : 0

  function_name           = local.name
  description             = coalesce(var.description, local.name)
  role                    = module.role.arn
  package_type            = local.zip ? "Zip" : "Image"
  image_uri               = try(var.code.image.uri, null)
  filename                = local.file
  s3_bucket               = try(var.code.s3.bucket, null)
  s3_key                  = try(var.code.s3.key, null)
  s3_object_version       = try(var.code.s3.version, null)
  code_signing_config_arn = var.code_signing_config_arn
  runtime                 = var.runtime
  handler                 = local.handler
  layers                  = local.layers
  publish                 = true
  publish_to              = local.managed ? "LATEST_PUBLISHED" : null

  architectures                  = [var.architecture]
  memory_size                    = var.memory_size
  timeout                        = var.timeout
  reserved_concurrent_executions = coalesce(var.reserved_concurrency, -1)
  kms_key_arn                    = local.kms_key_arn
  source_kms_key_arn             = local.zip ? local.kms_key_arn : null
  tags                           = local.tags

  replace_security_groups_on_destroy = local.replaces_groups ? true : null
  replacement_security_group_ids     = local.replaces_groups ? var.network.security_group_ids_on_destroy : null

  ephemeral_storage {
    size = var.ephemeral_storage
  }

  logging_config {
    log_group             = module.log_group.name
    log_format            = var.logs.format
    application_log_level = var.logs.app_level
    system_log_level      = var.logs.system_level
  }

  tracing_config {
    mode = var.tracing ? "Active" : "PassThrough"
  }

  dynamic "environment" {
    for_each = length(local.environment_variables) == 0 ? [] : [local.environment_variables]

    content {
      variables = environment.value
    }
  }

  dynamic "image_config" {
    for_each = [for image in var.code.image[*] : image if length(image.command) > 0 || length(image.entry_point) > 0 || image.working_directory != null]

    content {
      command           = image_config.value.command
      entry_point       = image_config.value.entry_point
      working_directory = image_config.value.working_directory
    }
  }

  dynamic "vpc_config" {
    for_each = var.network[*]

    content {
      subnet_ids                  = vpc_config.value.subnet_ids
      security_group_ids          = vpc_config.value.security_group_ids
      ipv6_allowed_for_dual_stack = vpc_config.value.ipv6
    }
  }

  dynamic "file_system_config" {
    for_each = var.file_system[*]

    content {
      arn              = file_system_config.value.arn
      local_mount_path = file_system_config.value.path
    }
  }

  dynamic "snap_start" {
    for_each = var.snap_start ? ["PublishedVersions"] : []

    content {
      apply_on = snap_start.value
    }
  }

  dynamic "dead_letter_config" {
    for_each = local.dead_letter[*]

    content {
      target_arn = dead_letter_config.value.arn
    }
  }

  dynamic "durable_config" {
    for_each = var.durable[*]

    content {
      execution_timeout = durable_config.value.execution_timeout
      retention_period  = durable_config.value.retention_days
      kms_key_arn       = local.kms_key_arn
    }
  }

  dynamic "tenancy_config" {
    for_each = var.tenant_isolation ? ["PER_TENANT"] : []

    content {
      tenant_isolation_mode = tenancy_config.value
    }
  }

  dynamic "capacity_provider_config" {
    for_each = var.capacity_provider[*]

    content {
      lambda_managed_instances_capacity_provider_config {
        capacity_provider_arn                     = local.capacity_provider_arn
        execution_environment_memory_gib_per_vcpu = capacity_provider_config.value.memory_per_vcpu
        per_execution_environment_max_concurrency = capacity_provider_config.value.max_concurrency
      }
    }
  }

  dynamic "accelerator_config" {
    for_each = [for provider in var.capacity_provider[*] : provider.gpu_memory if provider.gpu_memory != null]

    content {
      accelerator_memory_size = accelerator_config.value
    }
  }

  depends_on = [module.role]

  lifecycle {
    # A release without --source-kms-key-arn must not bring the first code back.
    ignore_changes = [filename, image_uri, s3_bucket, s3_key, s3_object_version, source_code_hash, source_kms_key_arn]

    precondition {
      condition     = var.network == null ? true : !var.network.multi_az || length(distinct(data.aws_subnet.this[*].availability_zone)) >= 2
      error_message = "network.subnet_ids are in one zone only. Take subnets in at least two zones, or set network.multi_az = false."
    }

    precondition {
      condition     = var.code.image == null ? true : strcontains(var.code.image.uri, ".ecr.${local.region}.")
      error_message = "code.image.uri must be in ${local.region}, the Region of the function."
    }
  }
}

#trivy:ignore:AWS-0066
resource "aws_lambda_function" "terraform" {
  count = local.pipeline ? 0 : 1

  function_name           = local.name
  description             = coalesce(var.description, local.name)
  role                    = module.role.arn
  package_type            = local.zip ? "Zip" : "Image"
  image_uri               = try(var.code.image.uri, null)
  filename                = local.file
  source_code_hash        = var.code.file == null || var.code.file_hash != null ? var.code.file_hash : filebase64sha256(var.code.file)
  s3_bucket               = try(var.code.s3.bucket, null)
  s3_key                  = try(var.code.s3.key, null)
  s3_object_version       = try(var.code.s3.version, null)
  code_signing_config_arn = var.code_signing_config_arn
  runtime                 = var.runtime
  handler                 = local.handler
  layers                  = local.layers
  publish                 = true
  publish_to              = local.managed ? "LATEST_PUBLISHED" : null

  architectures                  = [var.architecture]
  memory_size                    = var.memory_size
  timeout                        = var.timeout
  reserved_concurrent_executions = coalesce(var.reserved_concurrency, -1)
  kms_key_arn                    = local.kms_key_arn
  source_kms_key_arn             = local.zip ? local.kms_key_arn : null
  tags                           = local.tags

  replace_security_groups_on_destroy = local.replaces_groups ? true : null
  replacement_security_group_ids     = local.replaces_groups ? var.network.security_group_ids_on_destroy : null

  ephemeral_storage {
    size = var.ephemeral_storage
  }

  logging_config {
    log_group             = module.log_group.name
    log_format            = var.logs.format
    application_log_level = var.logs.app_level
    system_log_level      = var.logs.system_level
  }

  tracing_config {
    mode = var.tracing ? "Active" : "PassThrough"
  }

  dynamic "environment" {
    for_each = length(local.environment_variables) == 0 ? [] : [local.environment_variables]

    content {
      variables = environment.value
    }
  }

  dynamic "image_config" {
    for_each = [for image in var.code.image[*] : image if length(image.command) > 0 || length(image.entry_point) > 0 || image.working_directory != null]

    content {
      command           = image_config.value.command
      entry_point       = image_config.value.entry_point
      working_directory = image_config.value.working_directory
    }
  }

  dynamic "vpc_config" {
    for_each = var.network[*]

    content {
      subnet_ids                  = vpc_config.value.subnet_ids
      security_group_ids          = vpc_config.value.security_group_ids
      ipv6_allowed_for_dual_stack = vpc_config.value.ipv6
    }
  }

  dynamic "file_system_config" {
    for_each = var.file_system[*]

    content {
      arn              = file_system_config.value.arn
      local_mount_path = file_system_config.value.path
    }
  }

  dynamic "snap_start" {
    for_each = var.snap_start ? ["PublishedVersions"] : []

    content {
      apply_on = snap_start.value
    }
  }

  dynamic "dead_letter_config" {
    for_each = local.dead_letter[*]

    content {
      target_arn = dead_letter_config.value.arn
    }
  }

  dynamic "durable_config" {
    for_each = var.durable[*]

    content {
      execution_timeout = durable_config.value.execution_timeout
      retention_period  = durable_config.value.retention_days
      kms_key_arn       = local.kms_key_arn
    }
  }

  dynamic "tenancy_config" {
    for_each = var.tenant_isolation ? ["PER_TENANT"] : []

    content {
      tenant_isolation_mode = tenancy_config.value
    }
  }

  dynamic "capacity_provider_config" {
    for_each = var.capacity_provider[*]

    content {
      lambda_managed_instances_capacity_provider_config {
        capacity_provider_arn                     = local.capacity_provider_arn
        execution_environment_memory_gib_per_vcpu = capacity_provider_config.value.memory_per_vcpu
        per_execution_environment_max_concurrency = capacity_provider_config.value.max_concurrency
      }
    }
  }

  dynamic "accelerator_config" {
    for_each = [for provider in var.capacity_provider[*] : provider.gpu_memory if provider.gpu_memory != null]

    content {
      accelerator_memory_size = accelerator_config.value
    }
  }

  depends_on = [module.role]

  lifecycle {
    precondition {
      condition     = var.network == null ? true : !var.network.multi_az || length(distinct(data.aws_subnet.this[*].availability_zone)) >= 2
      error_message = "network.subnet_ids are in one zone only. Take subnets in at least two zones, or set network.multi_az = false."
    }

    precondition {
      condition     = var.code.image == null ? true : strcontains(var.code.image.uri, ".ecr.${local.region}.")
      error_message = "code.image.uri must be in ${local.region}, the Region of the function."
    }
  }
}

resource "aws_lambda_alias" "pipeline" {
  count = local.pipeline && !local.managed ? 1 : 0

  name             = var.alias.name
  description      = var.alias.description
  function_name    = local.function.function_name
  function_version = local.function.version

  lifecycle {
    ignore_changes = [function_version, routing_config]
  }
}

resource "aws_lambda_alias" "terraform" {
  count = local.pipeline || local.managed ? 0 : 1

  name             = var.alias.name
  description      = var.alias.description
  function_name    = local.function.function_name
  function_version = local.function.version

  dynamic "routing_config" {
    for_each = length(var.alias.other_versions) == 0 ? [] : [var.alias.other_versions]

    content {
      additional_version_weights = routing_config.value
    }
  }
}

resource "aws_lambda_function_recursion_config" "this" {
  function_name  = local.function.function_name
  recursive_loop = var.allow_recursion ? "Allow" : "Terminate"
}

resource "aws_lambda_runtime_management_config" "this" {
  count = var.runtime_updates == null ? 0 : 1

  function_name       = local.function.function_name
  update_runtime_on   = var.runtime_updates.mode
  runtime_version_arn = var.runtime_updates.version_arn
}

resource "aws_lambda_provisioned_concurrency_config" "this" {
  count = var.provisioned_concurrency != null && var.provisioned_scaling == null ? 1 : 0

  function_name                     = local.function.function_name
  qualifier                         = local.qualifier
  provisioned_concurrent_executions = var.provisioned_concurrency

  depends_on = [terraform_data.scaling_switch]
}

resource "aws_lambda_invocation" "this" {
  count = var.invocation == null ? 0 : 1

  function_name   = local.function.function_name
  qualifier       = local.qualifier
  input           = var.invocation.input
  triggers        = var.invocation.triggers
  lifecycle_scope = var.invocation.every_change ? "CRUD" : "CREATE_ONLY"
  tenant_id       = var.invocation.tenant_id
}
