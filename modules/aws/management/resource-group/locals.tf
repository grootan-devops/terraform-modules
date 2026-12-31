locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  resources = merge([
    for key, group in var.groups : {
      for label, arn in group == null ? {} : group.resource_arns : "${key}/${label}" => { group = key, arn = arn }
    }
  ]...)
}
