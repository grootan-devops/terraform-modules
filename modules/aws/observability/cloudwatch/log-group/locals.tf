locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # AWS fixes retention for the DELIVERY class, so the module sends none.
  retention_effective = var.log_group_class == "DELIVERY" ? null : var.retention_in_days

  log_group_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${var.log_group_name}"

  resource_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for key, producer in var.producers : {
        Sid       = "Producer${key}"
        Effect    = "Allow"
        Principal = { Service = producer.service }
        Action    = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource  = "${local.log_group_arn_prefix}:log-stream:*"
        Condition = merge(
          length(producer.source_accounts) > 0 ? { StringEquals = { "aws:SourceAccount" = producer.source_accounts } } : {},
          length(producer.source_arns) > 0 ? { ArnLike = { "aws:SourceArn" = producer.source_arns } } : {},
        )
      }
    ]
  })

  index_policy_json = jsonencode({
    FieldsV2 = {
      for field, settings in var.index_policy.fields : field => {
        type = settings.type
      }
    }
  })
}
