locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  alias_name    = var.alias.name != null ? var.alias.name : local.rendered_name
  description   = var.description != null ? var.description : "KMS key ${local.rendered_name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  symmetric_encryption = var.key_spec == "SYMMETRIC_DEFAULT" && var.key_usage == "ENCRYPT_DECRYPT"
  rotation_enabled     = var.rotation.enabled != null ? var.rotation.enabled : local.symmetric_encryption && var.custom_key_store_id == null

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

  service_principal_sets = merge(
    { primary = var.service_principals },
    { for key, replica in var.replicas : key => replica.service_principals != null ? replica.service_principals : var.service_principals },
  )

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
            Condition = merge(
              local.service_conditions[scope][key],
              { for operations in [sp.grant_operations] : "ForAllValues:StringEquals" => { "kms:GrantOperations" = operations } if length(operations) > 0 },
              { for test in ["Bool"] : test => { "kms:GrantIsForAWSResource" = "true" } if length(sp.grant_operations) == 0 },
            )
          },
        ] : [],
      )
    ])
  }

  key_regions = merge(
    { primary = data.aws_region.current.region },
    { for key, replica in var.replicas : key => replica.region },
  )

  aws_service_statements = {
    for scope, region in local.key_regions : scope => [
      for key, entry in var.aws_services : merge(
        {
          Sid    = "AwsService-${key}"
          Effect = "Allow"
          Principal = {
            Service = distinct([
              for service in entry.services :
              service == "logs" ? "logs.${region}.${data.aws_partition.current.dns_suffix}" :
              can(regex("\\.amazonaws\\.com(\\.cn)?$", service)) ? service : "${service}.amazonaws.com"
            ])
          }
          Action   = entry.actions
          Resource = entry.resources
        },
        length(entry.conditions) > 0 ? {
          Condition = {
            for test in distinct(entry.conditions[*].test) : test => {
              for condition in entry.conditions : condition.variable => condition.values if condition.test == test
            }
          }
        } : {},
      ) if scope == "primary" || entry.include_replicas
    ]
  }

  custom_statements = {
    for key, statement in var.key_policy_statements : key => merge(
      {
        Sid       = "Custom-${key}"
        Effect    = statement.effect
        Principal = statement.principals
        Action    = statement.actions
        Resource  = "*"
      },
      length(statement.conditions) > 0 ? {
        Condition = {
          for test in distinct(statement.conditions[*].test) : test => {
            for condition in statement.conditions : condition.variable => condition.values if condition.test == test
          }
        }
      } : {},
    )
  }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      local.principal_statements,
      local.service_statements["primary"],
      local.aws_service_statements["primary"],
      values(local.custom_statements),
    )
  })

  replica_policies = {
    for key in keys(var.replicas) : key => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        local.principal_statements,
        local.service_statements[key],
        local.aws_service_statements[key],
        [for name, statement in local.custom_statements : statement if var.key_policy_statements[name].include_replicas],
      )
    })
  }

  possible_alarms = {
    requests = {
      problem    = "The key is used more than expected in 5 minutes, and AWS charges for requests. Look in CloudTrail for the caller, and turn on S3 Bucket Keys or data key caching."
      query      = "SELECT SUM(SuccessfulRequest) FROM \"AWS/KMS\" WHERE KeyArn = '${aws_kms_key.this.arn}'"
      operator   = "GreaterThanOrEqualToThreshold"
      threshold  = null
      period     = 300
      periods    = 3
      datapoints = 3
      missing    = "notBreaching"
    }
  }

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.datapoints
      treat_missing_data  = alarm.missing
      metric_queries      = { q1 = { expression = alarm.query, period = alarm.period, return_data = true } }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
