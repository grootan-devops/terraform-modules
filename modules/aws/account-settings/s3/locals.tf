locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  })

  stored_exports = anytrue([
    for dashboard in values(var.storage_lens) : dashboard == null ? false : anytrue([
      dashboard.export == null ? false : dashboard.export.bucket != null || dashboard.export.table,
      dashboard.all_prefixes_export == null ? false : dashboard.all_prefixes_export.bucket != null || dashboard.all_prefixes_export.table,
    ])
  ])

  storage_lens_home_regions = [
    "ap-northeast-1", "ap-northeast-2", "ap-south-1", "ap-southeast-1", "ap-southeast-2", "ca-central-1",
    "cn-north-1", "cn-northwest-1", "eu-central-1", "eu-north-1", "eu-west-1", "eu-west-2", "eu-west-3",
    "sa-east-1", "us-east-1", "us-east-2", "us-west-1", "us-west-2",
  ]

  s3_tables_iam_access_regions = [
    "af-south-1", "ap-east-1", "ap-east-2", "ap-northeast-1", "ap-northeast-2", "ap-northeast-3", "ap-south-1",
    "ap-south-2", "ap-southeast-1", "ap-southeast-2", "ap-southeast-3", "ap-southeast-4", "ap-southeast-5",
    "ap-southeast-6", "ap-southeast-7", "ca-central-1", "ca-west-1", "eu-central-1", "eu-central-2", "eu-north-1",
    "eu-south-1", "eu-south-2", "eu-west-1", "eu-west-2", "eu-west-3", "il-central-1", "mx-central-1", "sa-east-1",
    "us-east-1", "us-east-2", "us-west-1", "us-west-2",
  ]

  s3_tables_arn = "arn:${data.aws_partition.current.partition}:s3tables:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:bucket/*"

  lake_formation      = var.s3_tables_catalog.lake_formation.create
  lake_formation_role = local.lake_formation && var.s3_tables_catalog.lake_formation.role == null

  lake_formation_trust = {
    "lakeformation.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] }
  }

  lake_formation_statements = merge(
    {
      ListTableBuckets = {
        actions   = ["s3tables:ListTableBuckets"]
        resources = ["*"]
      }
      UseTableBuckets = {
        actions = [
          "s3tables:CreateNamespace",
          "s3tables:CreateTable",
          "s3tables:CreateTableBucket",
          "s3tables:DeleteNamespace",
          "s3tables:DeleteTable",
          "s3tables:DeleteTableBucket",
          "s3tables:GetNamespace",
          "s3tables:GetTable",
          "s3tables:GetTableBucket",
          "s3tables:GetTableData",
          "s3tables:GetTableMetadataLocation",
          "s3tables:ListNamespaces",
          "s3tables:ListTables",
          "s3tables:PutTableData",
          "s3tables:RenameTable",
          "s3tables:UpdateTableMetadataLocation",
        ]
        resources = [local.s3_tables_arn]
      }
    },
    {
      for sid, arns in { UseTableBucketKeys = values(var.s3_tables_catalog.lake_formation.kms_key_arns) } : sid => {
        actions                             = ["kms:Decrypt", "kms:GenerateDataKey"]
        resources                           = arns
      } if length(arns) > 0
    },
  )

  access_grants_actions = [
    "s3:GetAccessGrantsInstanceForPrefix",
    "s3:GetDataAccess",
    "s3:ListAccessGrants",
    "s3:ListAccessGrantsLocations",
    "s3:ListCallerAccessGrants",
  ]

  alert_event_names = {
    changed = "PutAccountPublicAccessBlock"
    removed = "DeleteAccountPublicAccessBlock"
  }
}
