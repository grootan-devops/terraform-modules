locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # One entry per attachment-to-route-table propagation, keyed attachment:route_table.
  propagations = merge([
    for key, attachment in var.vpc_attachments : {
      for table in attachment.propagate_to : "${key}:${table}" => { attachment = key, route_table = table }
    }
  ]...)
}
