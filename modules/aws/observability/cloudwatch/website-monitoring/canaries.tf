resource "aws_synthetics_canary" "this" {
  for_each = var.canaries

  name                     = local.canary_names[each.key]
  artifact_s3_location     = "s3://${var.artifact_bucket}/${local.rendered_name}/${each.key}"
  execution_role_arn       = var.canary_role != null ? var.canary_role.arn : module.canary_role[0].arn
  kms_key_arn              = local.kms_key_arn
  runtime_version          = contains(local.latest_runtimes, each.value.runtime) ? data.aws_synthetics_runtime_version.this[each.value.runtime].version_name : each.value.runtime
  handler                  = each.value.handler
  zip_file                 = each.value.zip_file
  s3_bucket                = each.value.s3_bucket
  s3_key                   = each.value.s3_key
  s3_version               = each.value.s3_version
  start_canary             = each.value.enabled
  delete_lambda            = true
  success_retention_period = each.value.success_retention
  failure_retention_period = each.value.failure_retention
  tags                     = merge(local.tags, { Name = local.canary_names[each.key] })

  artifact_config {
    s3_encryption {
      encryption_mode = var.encryption == "customer_key" ? "SSE_KMS" : "SSE_S3"
      kms_key_arn     = local.kms_key_arn
    }
  }

  schedule {
    expression          = each.value.schedule
    duration_in_seconds = each.value.duration_in_seconds

    retry_config {
      max_retries = each.value.max_retries
    }
  }

  run_config {
    timeout_in_seconds    = local.timeouts[each.key]
    memory_in_mb          = each.value.memory_in_mb
    ephemeral_storage     = each.value.ephemeral_storage
    active_tracing        = each.value.tracing
    environment_variables = each.value.environment_variables
  }

  dynamic "vpc_config" {
    for_each = each.value.vpc == null ? [] : [each.value.vpc]

    content {
      subnet_ids                  = vpc_config.value.subnet_ids
      security_group_ids          = vpc_config.value.security_group_ids
      ipv6_allowed_for_dual_stack = vpc_config.value.ipv6
    }
  }

  depends_on = [module.canary_role]
}

resource "aws_synthetics_group" "this" {
  count = local.create_group ? 1 : 0

  name = local.rendered_name
  tags = local.tags
}

resource "aws_synthetics_group_association" "this" {
  for_each = local.create_group ? var.canaries : {}

  group_name = aws_synthetics_group.this[0].name
  canary_arn = aws_synthetics_canary.this[each.key].arn
}

resource "aws_synthetics_group_association" "existing" {
  for_each = local.group_memberships

  group_name = each.value.group
  canary_arn = aws_synthetics_canary.this[each.value.canary].arn
}
