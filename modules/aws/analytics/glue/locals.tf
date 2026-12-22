locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  security_configuration_name = "${local.rendered_name}-security"

  crawler_names    = { for key, _ in var.crawlers : key => "${local.rendered_name}-${key}" }
  job_names        = { for key, _ in var.jobs : key => "${local.rendered_name}-${key}" }
  connection_names = { for key, _ in var.connections : key => "${local.rendered_name}-${key}" }
}
