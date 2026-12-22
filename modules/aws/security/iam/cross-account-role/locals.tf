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

  external_condition = { for k, v in { "sts:ExternalId" = var.trust.external_id } : k => v if var.trust.external_id != null }
  mfa_condition      = { for k, v in { "aws:MultiFactorAuthPresent" = "true" } : k => v if var.trust.require_mfa }
  org_condition      = { for k, v in { "aws:PrincipalOrgID" = var.trust.org_id } : k => v if var.trust.org_id != null }

  account_conditions = { for k, v in { StringEquals = local.external_condition, Bool = local.mfa_condition } : k => v if length(v) > 0 }
  org_conditions     = { for k, v in { StringEquals = merge(local.external_condition, local.org_condition), Bool = local.mfa_condition } : k => v if length(v) > 0 }

  trust_statements = concat(
    [for _ in [1] : { for k, v in {
      Effect    = "Allow"
      Principal = { AWS = [for id in var.trust.account_ids : "arn:${data.aws_partition.current.partition}:iam::${id}:root"] }
      Action    = "sts:AssumeRole"
      Condition = local.account_conditions
    } : k => v if k != "Condition" || length(local.account_conditions) > 0 } if length(var.trust.account_ids) > 0],
    [for _ in [1] : { for k, v in {
      Effect    = "Allow"
      Principal = { AWS = "*" }
      Action    = "sts:AssumeRole"
      Condition = local.org_conditions
    } : k => v if k != "Condition" || length(local.org_conditions) > 0 } if var.trust.org_id != null],
  )

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.trust_statements
  })
}
