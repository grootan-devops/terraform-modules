locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Bucket and index ARNs are built from the names, so every policy is known at plan time and
  # a key policy can name bucket/* without reading this module's outputs.
  vector_bucket_arn = "arn:${data.aws_partition.current.partition}:s3vectors:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:bucket/${local.rendered_name}"

  index_arns = {
    for key in keys(var.indexes) : key => "${local.vector_bucket_arn}/index/${key}"
  }

  bucket_policy_resources = [
    local.vector_bucket_arn,
    "${local.vector_bucket_arn}/index/*",
  ]

  reader_index_actions = [
    "s3vectors:GetIndex",
    "s3vectors:GetVectors",
    "s3vectors:ListVectors",
    "s3vectors:QueryVectors",
  ]

  reader_bucket_actions = [
    "s3vectors:ListIndexes",
  ]

  writer_index_actions = [
    "s3vectors:DeleteVectors",
    "s3vectors:PutVectors",
  ]

  # Built with jsonencode rather than aws_iam_policy_document so the rendered policy is plain
  # data that unit tests can inspect under mock_provider.
  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid       = "DenyInsecureTransport"
          Effect    = "Deny"
          Principal = "*"
          Action    = "s3vectors:*"
          Resource  = local.bucket_policy_resources
          Condition = {
            Bool = {
              "aws:SecureTransport" = "false"
            }
          }
        },
      ],
      # One statement over all roles, so the plan never filters on a role ARN that may be unknown.
      [
        for roles in [values(var.readers)] : {
          Sid    = "ReaderRoles"
          Effect = "Allow"
          Principal = {
            AWS = roles
          }
          Action   = concat(local.reader_bucket_actions, local.reader_index_actions)
          Resource = concat([local.vector_bucket_arn], values(local.index_arns))
        } if length(roles) > 0
      ],
      [
        for roles in [values(var.writers)] : {
          Sid    = "WriterRoles"
          Effect = "Allow"
          Principal = {
            AWS = roles
          }
          Action   = local.writer_index_actions
          Resource = values(local.index_arns)
        } if length(roles) > 0
      ],
      [
        for key, statement in var.bucket_policy_statements : merge(
          {
            Sid    = key
            Effect = statement.effect
            Principal = {
              for type, identifiers in { for principal in statement.principals : principal.type => principal.identifiers... } :
              type => distinct(flatten(identifiers))
            }
            Action   = statement.actions
            Resource = local.bucket_policy_resources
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

  # AWS requires kms:Decrypt on the bucket key for every vector-level operation.
  reader_policy = length(var.indexes) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadVectorIndexes"
        Effect   = "Allow"
        Action   = local.reader_index_actions
        Resource = values(local.index_arns)
      },
      {
        Sid      = "ListVectorIndexes"
        Effect   = "Allow"
        Action   = local.reader_bucket_actions
        Resource = local.vector_bucket_arn
      },
      {
        Sid      = "DecryptVectorData"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = data.aws_kms_key.this.arn
      },
    ]
  })

  writer_policy = length(var.indexes) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteVectorIndexes"
        Effect   = "Allow"
        Action   = local.writer_index_actions
        Resource = values(local.index_arns)
      },
      {
        Sid      = "DecryptVectorData"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = data.aws_kms_key.this.arn
      },
    ]
  })
}
