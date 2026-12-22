locals {
  # Namespace and table names allow underscores but not hyphens, so the table keeps the name
  # the caller gives and the Name tag carries it unchanged.
  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = var.name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  table_bucket_name = split("/", var.table_bucket_arn)[1]

  table_kms_key_arn = coalesce(var.encryption.kms_key_arn, var.kms_key_arn)

  # Null leaves the provider's Optional and Computed attribute unset, so the table inherits the
  # bucket key at creation and keeps it if the bucket key changes later.
  encryption_configuration = var.encryption.kms_key_arn == null ? null : {
    sse_algorithm = "aws:kms"
    kms_key_arn   = data.aws_kms_key.this.arn
  }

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

  key_actions = [
    "kms:Decrypt",
    "kms:GenerateDataKey",
  ]

  # Statements without Resource; every statement's Resource is the table ARN, added below.
  table_policy_statements = concat(
    [
      for roles in [values(var.table_policy.readers)] : {
        Sid    = "Readers"
        Effect = "Allow"
        Principal = {
          AWS = roles
        }
        Action = local.reader_actions
      } if length(roles) > 0
    ],
    [
      for roles in [values(var.table_policy.writers)] : {
        Sid    = "Writers"
        Effect = "Allow"
        Principal = {
          AWS = roles
        }
        Action = local.writer_actions
      } if length(roles) > 0
    ],
    [
      for key, statement in var.table_policy.statements : merge(
        {
          Sid    = key
          Effect = statement.effect
          Principal = {
            for type, identifiers in { for principal in statement.principals : principal.type => principal.identifiers... } :
            type => distinct(flatten(identifiers))
          }
          Action = statement.actions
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

  table_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [for statement in local.table_policy_statements : merge(statement, { Resource = aws_s3tables_table.this.arn })]
  })

  # The table ARN is unknown until the table exists. It is the bucket ARN plus /table/ and a
  # 36-character UUID, so the policy rendered with a placeholder UUID has the real policy's length
  # and the size limit is checked at plan time.
  table_policy_plan_size = length(jsonencode({
    Version   = "2012-10-17"
    Statement = [for statement in local.table_policy_statements : merge(statement, { Resource = "${var.table_bucket_arn}/table/00000000-0000-0000-0000-000000000000" })]
  }))

  reader_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadTable"
        Effect   = "Allow"
        Action   = local.reader_actions
        Resource = aws_s3tables_table.this.arn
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
        Sid      = "WriteTable"
        Effect   = "Allow"
        Action   = local.writer_actions
        Resource = aws_s3tables_table.this.arn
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

  # Metrics Insights over every series of the metric for this table (all PutRows channels), so the
  # alarm does not depend on which dimension combinations S3 Tables publishes.
  alarm_definitions = {
    putrows_commit_blocked = {
      description         = "S3 Tables cannot commit rows that PutRows accepted for table ${var.namespace}.${var.name} in table bucket ${local.table_bucket_name}. Call GetChannel on the table to read errorCode; for kms_key_disabled, kms_access_denied or kms_key_not_found, re-enable the table key or restore S3 Tables access to it."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.putrows_commit_blocked_threshold
      evaluation_periods  = 1
      # No data is reported while commits succeed.
      treat_missing_data = "notBreaching"
      metric_queries = {
        blocked = {
          expression  = "SELECT MAX(\"PutRowsCommitBlocked\") FROM \"AWS/S3/Tables\" WHERE \"TableBucketName\" = '${local.table_bucket_name}' AND \"Namespace\" = '${var.namespace}' AND \"TableName\" = '${var.name}'"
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
