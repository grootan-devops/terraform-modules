locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # In a secret's resource policy, Resource "*" means the secret the policy is attached to.
  reader_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReaderRoles"
        Effect = "Allow"
        Principal = {
          AWS = sort(distinct(values(var.reader_role_arns)))
        }
        Action   = "secretsmanager:GetSecretValue"
        Resource = "*"
      },
    ]
  })
}
