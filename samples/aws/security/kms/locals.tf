locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(
    var.tags,
    {
      Application = var.application
      Environment = var.environment
      Name        = local.rendered_name
      ManagedBy   = "Terraform"
    }
  )

  account_root_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"

  # Explicit list instead of the kms:Create*/Put*/... wildcards in the AWS default
  # administrator statement. kms:DisableKeyRotation and kms:CreateGrant are left out
  # on purpose: rotation stays on, and callers do not need grants.
  admin_actions = [
    "kms:CancelKeyDeletion",
    "kms:CreateAlias",
    "kms:DeleteAlias",
    "kms:DescribeKey",
    "kms:DisableKey",
    "kms:EnableKey",
    "kms:EnableKeyRotation",
    "kms:GetKeyPolicy",
    "kms:GetKeyRotationStatus",
    "kms:ListAliases",
    "kms:ListGrants",
    "kms:ListKeyPolicies",
    "kms:ListKeyRotations",
    "kms:ListResourceTags",
    "kms:PutKeyPolicy",
    "kms:RevokeGrant",
    "kms:RotateKeyOnDemand",
    "kms:ScheduleKeyDeletion",
    "kms:TagResource",
    "kms:UntagResource",
    "kms:UpdateAlias",
    "kms:UpdateKeyDescription",
  ]

  administrator_principals = length(var.administrator_arns) > 0 ? var.administrator_arns : [local.account_root_arn]

  grant_statements = [
    for g in var.grants : merge(
      {
        Sid    = g.sid
        Effect = "Allow"
        Principal = merge(
          length(g.aws_principals) > 0 ? { AWS = g.aws_principals } : {},
          length(g.service_principals) > 0 ? { Service = g.service_principals } : {},
        )
        Action   = g.actions
        Resource = "*"
      },
      g.condition != null ? { Condition = g.condition } : {},
    )
  ]

  key_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid       = "KeyAdministration"
          Effect    = "Allow"
          Principal = { AWS = local.administrator_principals }
          Action    = local.admin_actions
          Resource  = "*"
        },
        {
          Sid       = "KeyMetadataReadOnly"
          Effect    = "Allow"
          Principal = { AWS = local.account_root_arn }
          Action    = ["kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags"]
          Resource  = "*"
        },
      ],
      local.grant_statements,
    )
  })
}
