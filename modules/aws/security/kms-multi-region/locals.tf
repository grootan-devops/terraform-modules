locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  alias_name    = "alias/${local.rendered_name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = "${local.rendered_name}-replica"
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  description = var.description != null ? var.description : "Replica of ${var.primary_key_arn}"
}
