locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  glue_arn   = "arn:${data.aws_partition.current.partition}:glue:${data.aws_region.current.region}:${local.account_id}"

  uses_role           = var.encryption == "customer_key" && var.encryption_role.create
  makes_role          = local.uses_role && var.encryption_role.role == null
  encryption_role_arn = !local.uses_role ? null : local.makes_role ? module.encryption_role[0].arn : var.encryption_role.role.arn
  encryption_mode     = var.encryption == "off" ? "DISABLED" : local.uses_role ? "SSE-KMS-WITH-SERVICE-ROLE" : "SSE-KMS"

  own_password_key   = var.password_key != null
  encrypts_passwords = local.own_password_key || var.encryption == "customer_key"

  checked_keys = merge(
    { for use in ["catalog"] : use => var.kms_key_arn if var.encryption == "customer_key" },
    { for key in var.password_key[*] : "passwords" => key.arn },
  )

  password_key_arn = !local.encrypts_passwords ? null : local.own_password_key ? data.aws_kms_key.this["passwords"].arn : data.aws_kms_key.this["catalog"].arn

  key_statements = {
    UseKey = {
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey"]
      resources  = [for use, key in data.aws_kms_key.this : key.arn if use == "catalog"]
      conditions = []
    }
    LetGlueUseKeyInBackground = {
      actions   = ["kms:CreateGrant"]
      resources = [for use, key in data.aws_kms_key.this : key.arn if use == "catalog"]
      conditions = [
        { test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] },
        { test = "StringEquals", variable = "kms:CallerAccount", values = [local.account_id] },
        { test = "StringEquals", variable = "kms:EncryptionContext:glue_catalog_id", values = [local.account_id] },
      ]
    }
  }

  user_statements = concat(
    [for needed in [var.encryption == "customer_key" && !local.uses_role] : {
      Sid      = "UseCatalogKey"
      Effect   = "Allow"
      Action   = local.key_statements.UseKey.actions
      Resource = local.key_statements.UseKey.resources
    } if needed],
    [for needed in [var.encryption == "customer_key" && !local.uses_role] : {
      Sid       = "LetGlueUseKeyInBackground"
      Effect    = "Allow"
      Action    = local.key_statements.LetGlueUseKeyInBackground.actions
      Resource  = local.key_statements.LetGlueUseKeyInBackground.resources
      Condition = { Bool = { "kms:GrantIsForAWSResource" = "true" }, StringEquals = { "kms:CallerAccount" = local.account_id, "kms:EncryptionContext:glue_catalog_id" = local.account_id } }
    } if needed],
    [for needed in [local.encrypts_passwords] : {
      Sid      = "UseConnectionPasswords"
      Effect   = "Allow"
      Action   = ["kms:Decrypt"]
      Resource = [local.password_key_arn]
    } if needed],
  )

  iam_default = try(var.lake_formation.default_access, null) == "iam" ? ["IAM_ALLOWED_PRINCIPALS"] : []

  read_actions = [
    "glue:BatchGetPartition", "glue:GetColumnStatisticsForPartition", "glue:GetColumnStatisticsForTable", "glue:GetDatabase", "glue:GetDatabases",
    "glue:GetPartition", "glue:GetPartitions", "glue:GetTable", "glue:GetTables", "glue:GetTableVersion", "glue:GetTableVersions",
  ]

  write_actions = [
    "glue:BatchCreatePartition", "glue:BatchDeletePartition", "glue:BatchUpdatePartition", "glue:CreatePartition", "glue:CreateTable",
    "glue:DeletePartition", "glue:DeleteTable", "glue:UpdatePartition", "glue:UpdateTable",
  ]

  catalog_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "LetLakeFormationShare"
        Effect    = "Allow"
        Principal = { Service = ["ram.amazonaws.com"] }
        Action    = ["glue:ShareResource"]
        Resource  = ["${local.glue_arn}:catalog", "${local.glue_arn}:database/*", "${local.glue_arn}:table/*/*"]
      }],
      [for label, access in var.catalog_access : {
        Sid       = "Share${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = sort(access.principal_arns) }
        Action    = access.write ? concat(local.read_actions, local.write_actions) : local.read_actions
        Resource  = concat(["${local.glue_arn}:catalog"], flatten([for database in sort(access.databases) : ["${local.glue_arn}:database/${database}", "${local.glue_arn}:table/${database}/*"]]))
      }],
      [for label, entry in var.zero_etl : {
        Sid       = "ZeroEtl${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { Service = ["glue.amazonaws.com"] }
        Action    = ["glue:AuthorizeInboundIntegration"]
        Resource = concat(
          length(entry.databases) > 0 ? ["${local.glue_arn}:catalog"] : [],
          [for database in sort(entry.databases) : "${local.glue_arn}:database/${database}"],
          [for bucket in sort(entry.table_buckets) : "${local.glue_arn}:catalog/s3tablescatalog/${bucket}"],
        )
        Condition = { StringEquals = { "aws:SourceArn" = sort(entry.source_arns) } }
      }],
    )
  })

  alert_event_names = {
    encryption     = ["PutDataCatalogEncryptionSettings"]
    lake_formation = ["PutDataLakeSettings", "CreateLakeFormationIdentityCenterConfiguration", "UpdateLakeFormationIdentityCenterConfiguration", "DeleteLakeFormationIdentityCenterConfiguration"]
    sharing        = ["PutResourcePolicy", "DeleteResourcePolicy"]
  }
}
