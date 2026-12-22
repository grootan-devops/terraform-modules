locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  provider_name = length(local.rendered_name) > 128 ? "${substr(local.rendered_name, 0, 122)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}
