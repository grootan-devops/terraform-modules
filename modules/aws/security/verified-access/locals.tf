locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  instance_description = coalesce(var.description, local.rendered_name)

  sse = {
    customer_managed_key_enabled = true
    kms_key_arn                  = data.aws_kms_key.this.arn
  }
}
