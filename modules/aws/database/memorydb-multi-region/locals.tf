locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # The suffix AWS prefixes. Defaults to the rendered name, which must fit the 40-character limit.
  multi_region_suffix = coalesce(var.multi_region_cluster_name_suffix, local.rendered_name)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}
