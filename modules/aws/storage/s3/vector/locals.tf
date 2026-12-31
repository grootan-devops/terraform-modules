locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  bedrock_metadata_keys = ["AMAZON_BEDROCK_TEXT", "AMAZON_BEDROCK_METADATA"]

  indexes = {
    for key, index in var.indexes : key => {
      dimension           = index.dimension
      distance_metric     = index.distance_metric
      data_type           = index.data_type
      non_filterable_keys = setunion(index.non_filterable_metadata_keys, index.for_bedrock ? local.bedrock_metadata_keys : [])
      encryption          = index.encryption == null ? var.encryption : index.encryption
      kms_key_arn         = index.encryption == null ? var.kms_key_arn : index.kms_key_arn
    }
  }

  sse_types = {
    customer_key = "aws:kms"
    aws_key      = "AES256"
  }

  customer_keys = merge(
    { for name, encryption in { bucket = var.encryption } : name => var.kms_key_arn if encryption == "customer_key" },
    { for key, index in var.indexes : "index/${key}" => index.kms_key_arn if index.encryption == "customer_key" },
  )

  key_arns = sort(distinct(values(local.customer_keys)))

  bucket_arn = aws_s3vectors_vector_bucket.this.vector_bucket_arn

  all_index_arns = "${local.bucket_arn}/index/*"

  managed_index_arns = [for index in aws_s3vectors_index.this : index.index_arn]

  access = {
    reader = {
      sid     = "Read"
      actions = ["s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:ListVectors", "s3vectors:QueryVectors"]
    }
    writer = {
      sid     = "Write"
      actions = ["s3vectors:DeleteVectors", "s3vectors:GetIndex", "s3vectors:PutVectors"]
    }
  }

  access_policy_json = {
    for level, access in local.access : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = "${access.sid}Vectors"
          Effect   = "Allow"
          Action   = access.actions
          Resource = length(var.indexes) > 0 ? local.managed_index_arns : [local.all_index_arns]
        }],
        [
          for arns in [local.key_arns] : {
            Sid      = "DecryptTo${access.sid}"
            Effect   = "Allow"
            Action   = ["kms:Decrypt"]
            Resource = arns
          } if length(arns) > 0
        ],
      )
    })
  }

  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3vectors:*"
        Resource  = [local.bucket_arn, local.all_index_arns]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }],
      [
        for sid, statement in var.policy_statements : merge(
          {
            Sid       = sid
            Effect    = "Allow"
            Principal = { AWS = statement.principals }
            Action    = statement.actions
            Resource = concat(
              [local.bucket_arn],
              length(statement.indexes) > 0 ? [for name in sort(statement.indexes) : "${local.bucket_arn}/index/${name}"] : [local.all_index_arns],
            )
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
}
