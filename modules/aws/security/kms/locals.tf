locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  alias_name    = "alias/${local.rendered_name}"
  description   = var.description != null ? var.description : "KMS key ${local.rendered_name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Rotation is only supported on symmetric encryption keys; null means "on where supported".
  symmetric_encryption = var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT"
  rotation_enabled     = var.rotation.enabled != null ? var.rotation.enabled : local.symmetric_encryption

  # AWS default key policy administrator actions (wildcards as AWS publishes them).
  administrator_actions = concat(
    [
      "kms:Create*",
      "kms:Describe*",
      "kms:Enable*",
      "kms:List*",
      "kms:Put*",
      "kms:Update*",
      "kms:Revoke*",
      "kms:Disable*",
      "kms:Get*",
      "kms:Delete*",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion",
      "kms:RotateKeyOnDemand",
    ],
    var.multi_region ? ["kms:ReplicateKey", "kms:UpdatePrimaryRegion"] : [],
  )

  key_user_action_table = {
    SYMMETRIC_ENCRYPT_DECRYPT = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:DescribeKey",
    ]
    ENCRYPT_DECRYPT = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:DescribeKey",
      "kms:GetPublicKey",
    ]
    SIGN_VERIFY = [
      "kms:DescribeKey",
      "kms:GetPublicKey",
      "kms:Sign",
      "kms:Verify",
    ]
    GENERATE_VERIFY_MAC = [
      "kms:DescribeKey",
      "kms:GenerateMac",
      "kms:VerifyMac",
    ]
    KEY_AGREEMENT = [
      "kms:DescribeKey",
      "kms:GetPublicKey",
      "kms:DeriveSharedSecret",
    ]
  }

  key_user_actions = local.key_user_action_table[local.symmetric_encryption ? "SYMMETRIC_ENCRYPT_DECRYPT" : var.key_usage]

  grant_user_actions = [
    "kms:CreateGrant",
    "kms:ListGrants",
    "kms:RevokeGrant",
  ]
}

locals {
  root_principal_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"

  principal_arns = concat(
    var.administrator_arns,
    values(var.key_user_arns),
    values(var.decrypt_only_arns),
    values(var.grant_user_arns),
  )

  # Role ARNs outside this account or partition; checked by a precondition on aws_kms_key.this.
  foreign_principal_arns = [
    for arn in local.principal_arns : arn
    if split(":", arn)[1] != data.aws_partition.current.partition || split(":", arn)[4] != data.aws_caller_identity.current.account_id
  ]

  principal_statements = concat(
    [
      {
        Sid    = "EnableRootAccountPermissions"
        Effect = "Allow"
        Principal = {
          AWS = local.root_principal_arn
        }
        Action   = "kms:*"
        Resource = "*"
      },
    ],
    length(var.administrator_arns) > 0 ? [
      {
        Sid    = "KeyAdministrators"
        Effect = "Allow"
        Principal = {
          AWS = var.administrator_arns
        }
        Action   = local.administrator_actions
        Resource = "*"
      },
    ] : [],
    length(var.key_user_arns) > 0 ? [
      {
        Sid    = "KeyUsers"
        Effect = "Allow"
        Principal = {
          AWS = values(var.key_user_arns)
        }
        Action   = local.key_user_actions
        Resource = "*"
      },
    ] : [],
    length(var.decrypt_only_arns) > 0 ? [
      {
        Sid    = "DecryptOnly"
        Effect = "Allow"
        Principal = {
          AWS = values(var.decrypt_only_arns)
        }
        Action   = ["kms:Decrypt"]
        Resource = "*"
      },
    ] : [],
    length(var.grant_user_arns) > 0 ? [
      {
        Sid    = "GrantUsers"
        Effect = "Allow"
        Principal = {
          AWS = values(var.grant_user_arns)
        }
        Action   = local.grant_user_actions
        Resource = "*"
        Condition = {
          Bool = {
            "kms:GrantIsForAWSResource" = "true"
          }
        }
      },
    ] : [],
  )

  service_principal_sets = {
    primary = var.service_principals
    replica = var.replica.service_principals != null ? var.replica.service_principals : var.service_principals
  }

  # Condition block per service principal: StringEquals for accounts and encryption context, ArnLike for source ARNs.
  service_conditions = {
    for scope, principals in local.service_principal_sets : scope => {
      for key, sp in principals : key => merge(
        length(sp.source_accounts) + length(sp.encryption_context) > 0 ? {
          StringEquals = merge(
            length(sp.source_accounts) > 0 ? {
              "aws:SourceAccount" = sp.source_accounts
            } : {},
            {
              for context_key, context_value in sp.encryption_context : "kms:EncryptionContext:${context_key}" => [context_value]
            },
          )
        } : {},
        length(sp.source_arns) > 0 ? {
          ArnLike = {
            "aws:SourceArn" = sp.source_arns
          }
        } : {},
      )
    }
  }

  # The CreateGrant split compares case-insensitively; validation also rejects other spellings and wildcards.
  service_statements = {
    for scope, principals in local.service_principal_sets : scope => flatten([
      for key, sp in principals : concat(
        length([for action in sp.actions : action if lower(action) != "kms:creategrant"]) > 0 ? [
          {
            Sid    = "Service-${key}"
            Effect = "Allow"
            Principal = {
              Service = sp.service
            }
            Action    = [for action in sp.actions : action if lower(action) != "kms:creategrant"]
            Resource  = "*"
            Condition = local.service_conditions[scope][key]
          },
        ] : [],
        contains([for action in sp.actions : lower(action)], "kms:creategrant") ? [
          {
            Sid    = "Service-${key}-CreateGrant"
            Effect = "Allow"
            Principal = {
              Service = sp.service
            }
            Action   = ["kms:CreateGrant"]
            Resource = "*"
            Condition = merge(local.service_conditions[scope][key], {
              Bool = {
                "kms:GrantIsForAWSResource" = "true"
              }
            })
          },
        ] : [],
      )
    ])
  }

  policy = {
    for scope, statements in local.service_statements : scope => jsonencode({
      Version   = "2012-10-17"
      Statement = concat(local.principal_statements, statements)
    })
  }
}
