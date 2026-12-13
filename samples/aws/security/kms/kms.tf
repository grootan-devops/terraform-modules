resource "aws_kms_alias" "this" {
  name          = "alias/${local.rendered_name}"
  target_key_id = aws_kms_key.this.key_id
}

resource "aws_kms_key" "this" {
  description             = var.description
  enable_key_rotation     = true
  deletion_window_in_days = var.deletion_window_in_days

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid    = "KeyAdministration"
          Effect = "Allow"
          Principal = {
            AWS = length(var.administrator_arns) > 0 ? var.administrator_arns : [local.account_root_arn]
          }
          # Explicit list instead of the kms:Create*/Put*/... wildcards in the AWS default
          # administrator statement. kms:DisableKeyRotation and kms:CreateGrant are left out
          # on purpose: rotation stays on, and callers do not need grants.
          Action = [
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
          Resource = "*"
        },
        {
          Sid    = "KeyMetadataReadOnly"
          Effect = "Allow"
          Principal = {
            AWS = local.account_root_arn
          }
          Action   = ["kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags"]
          Resource = "*"
        },
      ],
      # One statement per grant. Principal keeps only the non-empty principal lists.
      [
        for g in var.grants : merge(
          {
            Sid       = g.sid
            Effect    = "Allow"
            Principal = { for type, arns in { AWS = g.aws_principals, Service = g.service_principals } : type => arns if length(arns) > 0 }
            Action    = g.actions
            Resource  = "*"
          },
          g.condition != null ? { Condition = g.condition } : {},
        )
      ],
    )
  })

  # Caller tags first, governance tags last, so a caller cannot overwrite them.
  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  })
}
