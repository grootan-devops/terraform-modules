locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Resource defaults to "*" when neither resources nor not_resources is set. Null
  # elements are dropped so the JSON carries only the keys the statement uses.
  policy_statements = [
    for sid, s in var.statements : {
      for k, v in {
        Sid         = sid
        Effect      = s.effect
        Action      = s.actions
        NotAction   = s.not_actions
        Resource    = s.not_resources == null ? coalesce(s.resources, ["*"]) : null
        NotResource = s.not_resources
        Condition   = length(s.conditions) > 0 ? s.conditions : null
      } : k => v if v != null
    }
  ]

  # Built with jsonencode so the policy is plain data that unit tests can inspect under mock_provider.
  policy_content = jsonencode({
    Version   = "2012-10-17"
    Statement = local.policy_statements
  })
}
