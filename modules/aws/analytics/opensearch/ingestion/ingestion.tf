resource "aws_osis_pipeline" "this" {
  pipeline_name               = local.pipeline_name
  pipeline_configuration_body = local.body
  pipeline_role_arn           = local.role_arn
  min_units                   = var.units.min
  max_units                   = var.units.max
  tags                        = local.tags

  buffer_options {
    persistent_buffer_enabled = var.persistent_buffer
  }

  dynamic "encryption_at_rest_options" {
    for_each = var.persistent_buffer && var.encryption == "customer_key" ? [data.aws_kms_key.this[0].arn] : []

    content {
      kms_key_arn = encryption_at_rest_options.value
    }
  }

  log_publishing_options {
    is_logging_enabled = var.logs.create

    dynamic "cloudwatch_log_destination" {
      for_each = module.logs[*].name

      content {
        log_group = cloudwatch_log_destination.value
      }
    }
  }

  dynamic "vpc_options" {
    for_each = length(var.network.subnet_ids) > 0 ? [var.network] : []

    content {
      subnet_ids              = vpc_options.value.subnet_ids
      security_group_ids      = vpc_options.value.security_group_ids
      vpc_endpoint_management = "SERVICE"
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.body) <= 24000
      error_message = "The definition of ${local.pipeline_name} has ${length(local.body)} characters. AWS allows 24,000. Use fewer processors, or two pipelines."
    }
  }

  depends_on = [module.pipeline_role]
}

resource "aws_osis_resource_policy" "this" {
  count = length(var.allowed_account_ids) > 0 ? 1 : 0

  resource_arn = aws_osis_pipeline.this.pipeline_arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ConnectOtherAccounts"
      Effect    = "Allow"
      Principal = { AWS = sort(var.allowed_account_ids) }
      Action    = "osis:CreatePipelineEndpoint"
      Resource  = aws_osis_pipeline.this.pipeline_arn
    }]
  })
}

resource "aws_osis_pipeline_endpoint" "this" {
  for_each = var.extra_vpcs

  pipeline_arn = aws_osis_pipeline.this.pipeline_arn

  vpc_options {
    subnet_ids         = each.value.subnet_ids
    security_group_ids = each.value.security_group_ids
  }
}
