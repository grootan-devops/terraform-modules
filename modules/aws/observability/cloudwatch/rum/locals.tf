locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  identity_pool_id = split("identitypool/", var.identity_pool_arn)[1]

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}
