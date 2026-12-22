locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  # Only the scalable target has a tags argument; policies and scheduled actions have none.
  tags = merge(var.tags, local.governance_tags)

  # Policy names are <rendered_name>-<key>. var.policies checks the 255-character limit at plan.
  policy_names = { for key in keys(var.policies) : key => "${local.rendered_name}-${key}" }
}
