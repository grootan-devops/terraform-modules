locals {
  rendered_name  = "${var.application}-${var.environment}-${var.name}"
  role_name_hash = substr(md5(local.rendered_name), 0, 5)
  role_name      = length(local.rendered_name) > 64 ? "${substr(local.rendered_name, 0, 58)}-${local.role_name_hash}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  conditioned_services   = sort([for service in var.trusted_services : service if contains(keys(var.trust_conditions), service)])
  unconditioned_services = sort([for service in var.trusted_services : service if !contains(keys(var.trust_conditions), service)])

  trust_statements = concat(
    [
      for services in [local.unconditioned_services] : {
        Effect = "Allow"
        Principal = {
          Service = services
        }
        Action = "sts:AssumeRole"
      } if length(services) > 0
    ],
    [
      for service in local.conditioned_services : {
        Effect = "Allow"
        Principal = {
          Service = [service]
        }
        Action = "sts:AssumeRole"
        Condition = {
          for operator, entry in {
            StringEquals = {
              "aws:SourceAccount" = var.trust_conditions[service].source_accounts
            }
            ArnLike = {
              "aws:SourceArn" = var.trust_conditions[service].source_arns
            }
          } : operator => entry if length(values(entry)[0]) > 0
        }
      }
    ],
  )

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.trust_statements
  })
}
