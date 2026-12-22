locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  tables_arn = "${aws_s3tables_table_bucket.this.arn}/table/*"

  # Actions from the AWS table bucket policy examples. Every policy that modifies tables also
  # needs GetTableMetadataLocation and UpdateTableMetadataLocation (AWS resource policy guidance).
  reader_actions = [
    "s3tables:GetTableData",
    "s3tables:GetTableMetadataLocation",
  ]

  writer_actions = [
    "s3tables:GetTableData",
    "s3tables:GetTableMetadataLocation",
    "s3tables:PutTableData",
    "s3tables:UpdateTableMetadataLocation",
  ]

  # Access to a table encrypted with a KMS key needs both actions (S3 Tables SSE-KMS permissions).
  key_actions = [
    "kms:Decrypt",
    "kms:GenerateDataKey",
  ]

  policy_resources = {
    bucket = aws_s3tables_table_bucket.this.arn
    tables = local.tables_arn
  }

  # Built with jsonencode so the rendered policy is plain data that unit tests can inspect under
  # mock_provider. One statement per role list, so the plan never filters on an unknown role ARN.
  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        for roles in [values(var.bucket_policy.readers)] : {
          Sid    = "Readers"
          Effect = "Allow"
          Principal = {
            AWS = roles
          }
          Action   = local.reader_actions
          Resource = local.tables_arn
        } if length(roles) > 0
      ],
      [
        for roles in [values(var.bucket_policy.writers)] : {
          Sid    = "Writers"
          Effect = "Allow"
          Principal = {
            AWS = roles
          }
          Action   = local.writer_actions
          Resource = local.tables_arn
        } if length(roles) > 0
      ],
      [
        for key, statement in var.bucket_policy.statements : merge(
          {
            Sid    = key
            Effect = statement.effect
            Principal = {
              for type, identifiers in { for principal in statement.principals : principal.type => principal.identifiers... } :
              type => distinct(flatten(identifiers))
            }
            Action   = statement.actions
            Resource = [for resource in sort(tolist(statement.resources)) : local.policy_resources[resource]]
          },
          length(statement.conditions) == 0 ? {} : {
            Condition = {
              for test in distinct([for condition in statement.conditions : condition.test]) : test => {
                for variable, values in { for condition in statement.conditions : condition.variable => condition.values... if condition.test == test } :
                variable => distinct(flatten(values))
              }
            }
          },
        )
      ],
    )
  })

  reader_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadTables"
        Effect   = "Allow"
        Action   = local.reader_actions
        Resource = local.tables_arn
      },
      {
        Sid      = "UseTableKey"
        Effect   = "Allow"
        Action   = local.key_actions
        Resource = data.aws_kms_key.this.arn
      },
    ]
  })

  writer_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteTables"
        Effect   = "Allow"
        Action   = local.writer_actions
        Resource = local.tables_arn
      },
      {
        Sid      = "UseTableKey"
        Effect   = "Allow"
        Action   = local.key_actions
        Resource = data.aws_kms_key.this.arn
      },
    ]
  })

  putrows_commit_blocked_threshold = lookup(var.alarms.thresholds, "putrows_commit_blocked", 1)

  # Metrics Insights over every series of the metric for this bucket, so the alarm does not
  # depend on which dimension combinations S3 Tables publishes. Names are quoted identifiers.
  alarm_definitions = {
    putrows_commit_blocked = {
      description         = "S3 Tables cannot commit rows that PutRows accepted for a table in table bucket ${local.rendered_name}. Call GetChannel on the affected table to read errorCode; for kms_key_disabled, kms_access_denied or kms_key_not_found, re-enable the key or restore S3 Tables access to it."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.putrows_commit_blocked_threshold
      evaluation_periods  = 1
      # No data is reported while commits succeed.
      treat_missing_data = "notBreaching"
      metric_queries = {
        blocked = {
          expression  = "SELECT MAX(\"PutRowsCommitBlocked\") FROM \"AWS/S3/Tables\" WHERE \"TableBucketName\" = '${local.rendered_name}'"
          label       = "PutRowsCommitBlocked"
          period      = 300
          return_data = true
        }
      }
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}
