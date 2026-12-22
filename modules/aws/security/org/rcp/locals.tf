locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # AWS requires Principal "*" in a resource control policy. Who a statement covers is set by its conditions.
  # Null elements are dropped so no statement carries a null Condition.
  policy_statements = [
    for sid, s in var.statements : {
      for k, v in {
        Sid       = sid
        Effect    = s.effect
        Principal = "*"
        Action    = s.actions
        Resource  = s.resources
        Condition = length(s.conditions) > 0 ? s.conditions : null
      } : k => v if v != null
    }
  ]

  policy_content = jsonencode({
    Version   = "2012-10-17"
    Statement = local.policy_statements
  })
}
