locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  secret_name   = coalesce(var.secret_name, local.rendered_name)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  customer_keys = var.encryption == "customer_key" ? merge(
    { secret = var.kms_key_arn },
    { for region, replica in var.replicas : region => replica.kms_key_arn },
  ) : {}

  arn_parts = split(":", aws_secretsmanager_secret.this.arn)

  replica_arns = {
    for region in keys(var.replicas) :
    region => join(":", concat(slice(local.arn_parts, 0, 3), [region], slice(local.arn_parts, 4, length(local.arn_parts))))
  }

  secret_arns = concat([aws_secretsmanager_secret.this.arn], values(local.replica_arns))
  key_arns    = distinct(values(local.customer_keys))

  access = {
    reader = {
      sid         = "Read"
      arns        = var.reader_arns
      actions     = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
      key_actions = ["kms:Decrypt"]
      secret_arns = local.secret_arns
      key_arns    = local.key_arns
    }

    writer = {
      sid         = "Write"
      arns        = var.writer_arns
      actions     = ["secretsmanager:DescribeSecret", "secretsmanager:PutSecretValue"]
      key_actions = ["kms:Decrypt", "kms:GenerateDataKey"]
      secret_arns = [aws_secretsmanager_secret.this.arn]
      key_arns    = var.encryption == "customer_key" ? [var.kms_key_arn] : []
    }
  }

  access_policy_json = {
    for level, access in local.access : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = "${access.sid}Secret"
          Effect   = "Allow"
          Action   = access.actions
          Resource = access.secret_arns
        }],
        [
          for arns in [access.key_arns] : {
            Sid       = "KeyTo${access.sid}"
            Effect    = "Allow"
            Action    = access.key_actions
            Resource  = arns
            Condition = { StringEquals = { "kms:EncryptionContext:SecretARN" = access.secret_arns } }
          } if length(arns) > 0
        ],
      )
    })
  }

  allowed_arns = distinct(concat(
    values(var.reader_arns),
    values(var.writer_arns),
    flatten([
      for statement in values(var.policy_statements) : [
        for principal in statement.principals : principal.identifiers if principal.type == "AWS"
      ] if statement.effect == "Allow"
    ]),
  ))

  other_account_arns = [
    for arn in local.allowed_arns : arn if arn == "*" || try(split(":", arn)[4], "") != data.aws_caller_identity.current.account_id
  ]

  secret_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        for access in values(local.access) : {
          Sid       = "${access.sid}Secret"
          Effect    = "Allow"
          Principal = { AWS = sort(distinct(values(access.arns))) }
          Action    = access.actions
          Resource  = "*"
        } if length(access.arns) > 0
      ],
      [
        for label, statement in var.policy_statements : merge(
          {
            Sid      = label
            Effect   = statement.effect
            Action   = statement.actions
            Resource = "*"
            Principal = {
              for type in distinct(statement.principals[*].type) : type => flatten([for principal in statement.principals : principal.identifiers if principal.type == type])
            }
          },
          length(statement.conditions) == 0 ? {} : {
            Condition = {
              for test in distinct(statement.conditions[*].test) : test => {
                for condition in statement.conditions : condition.variable => condition.values if condition.test == test
              }
            }
          },
        )
      ],
    )
  })

  alert_patterns = {
    value_changed = {
      "detail-type" = ["Secret Label Updated"]
      resources     = [aws_secretsmanager_secret.this.arn]
      detail        = { labelUpdated = ["AWSCURRENT"] }
    }

    rotation_failed = {
      "detail-type" = ["AWS Service Event via CloudTrail"]
      detail = {
        eventName           = ["RotationAbandoned", "RotationFailed", "TestRotationFailed"]
        additionalEventData = { SecretId = [aws_secretsmanager_secret.this.arn] }
      }
    }

    replication_failed = {
      "detail-type" = ["AWS Service Event via CloudTrail"]
      detail = {
        eventName           = ["ReplicationFailed"]
        additionalEventData = { SecretId = [aws_secretsmanager_secret.this.arn, { exists = false }] }
      }
    }

    deleted = {
      "detail-type" = ["AWS API Call via CloudTrail"]
      detail = {
        eventName        = ["DeleteSecret"]
        responseElements = { arn = [aws_secretsmanager_secret.this.arn] }
      }
    }

    policy_changed = {
      "detail-type" = ["AWS API Call via CloudTrail"]
      detail = {
        eventName        = ["DeleteResourcePolicy", "PutResourcePolicy"]
        responseElements = { arn = [aws_secretsmanager_secret.this.arn] }
      }
    }
  }
}
