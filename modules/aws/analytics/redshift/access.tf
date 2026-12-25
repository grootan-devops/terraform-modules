locals {
  buckets        = var.data_access == null ? {} : var.data_access.buckets
  table_buckets  = var.data_access == null ? {} : var.data_access.table_buckets
  read_databases = var.data_access == null ? [] : distinct(concat(var.data_access.read_databases, var.data_access.write_databases))

  data_statements = var.data_access == null ? {} : merge(
    { for sid in ["ListBuckets"] : sid => {
      effect     = "Allow"
      actions    = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
      resources  = distinct([for bucket in values(local.buckets) : bucket.arn])
      conditions = []
    } if length(local.buckets) > 0 },
    { for sid in ["ReadFiles"] : sid => {
      effect     = "Allow"
      actions    = ["s3:GetObject", "s3:ListMultipartUploadParts"]
      resources  = distinct([for bucket in values(local.buckets) : "${bucket.arn}/${bucket.prefix}*"])
      conditions = []
    } if length(local.buckets) > 0 },
    { for sid in ["WriteFiles"] : sid => {
      effect     = "Allow"
      actions    = ["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:PutObject"]
      resources  = distinct([for bucket in values(local.buckets) : "${bucket.arn}/${bucket.prefix}*" if bucket.write])
      conditions = []
    } if anytrue([for bucket in values(local.buckets) : bucket.write]) },
    { for sid in ["ReadCatalog"] : sid => {
      effect     = "Allow"
      actions    = ["glue:BatchGetPartition", "glue:GetDatabase", "glue:GetDatabases", "glue:GetPartition", "glue:GetPartitions", "glue:GetTable", "glue:GetTables"]
      resources  = concat(["${local.glue_arn}:catalog"], flatten([for database in local.read_databases : ["${local.glue_arn}:database/${database}", "${local.glue_arn}:table/${database}/*"]]))
      conditions = []
    } if length(local.read_databases) > 0 },
    { for sid in ["WriteCatalog"] : sid => {
      effect     = "Allow"
      actions    = ["glue:BatchCreatePartition", "glue:CreatePartition", "glue:CreateTable", "glue:DeleteTable", "glue:UpdatePartition", "glue:UpdateTable"]
      resources  = concat(["${local.glue_arn}:catalog"], flatten([for database in var.data_access.write_databases : ["${local.glue_arn}:database/${database}", "${local.glue_arn}:table/${database}/*"]]))
      conditions = []
    } if length(var.data_access.write_databases) > 0 },
    { for sid in ["ReadTableCatalogs"] : sid => {
      effect  = "Allow"
      actions = ["glue:GetCatalog", "glue:GetDatabase", "glue:GetDatabases", "glue:GetTable", "glue:GetTables"]
      resources = concat(
        ["${local.glue_arn}:catalog", "${local.glue_arn}:catalog/s3tablescatalog"],
        [for bucket in values(local.table_buckets) : "${local.glue_arn}:catalog/s3tablescatalog/${split("/", bucket.arn)[1]}"],
        flatten([for bucket in values(local.table_buckets) : [for namespace in bucket.read : ["${local.glue_arn}:database/s3tablescatalog/${split("/", bucket.arn)[1]}/${namespace}", "${local.glue_arn}:table/s3tablescatalog/${split("/", bucket.arn)[1]}/${namespace}/*"]]]),
      )
      conditions = []
    } if length(local.table_buckets) > 0 },
    { for sid in ["LookAtTableBuckets"] : sid => {
      effect     = "Allow"
      actions    = ["s3tables:GetTableBucket", "s3tables:ListNamespaces"]
      resources  = [for bucket in values(local.table_buckets) : bucket.arn]
      conditions = []
    } if length(local.table_buckets) > 0 },
    { for label, bucket in local.table_buckets : "ReadTables${replace(title(replace(label, "/[^A-Za-z0-9]/", " ")), " ", "")}" => {
      effect     = "Allow"
      actions    = ["s3tables:GetNamespace", "s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:ListTables"]
      resources  = [bucket.arn, "${bucket.arn}/table/*"]
      conditions = [{ test = "StringEquals", variable = "s3tables:namespace", values = bucket.read }]
    } },
    { for sid in ["FindStreams"] : sid => {
      effect     = "Allow"
      actions    = ["kinesis:ListStreams"]
      resources  = ["*"]
      conditions = []
    } if length(var.data_access.stream_arns) > 0 },
    { for sid in ["ReadStreams"] : sid => {
      effect     = "Allow"
      actions    = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
      resources  = var.data_access.stream_arns
      conditions = []
    } if length(var.data_access.stream_arns) > 0 },
    { for sid in ["CallFunctions"] : sid => {
      effect     = "Allow"
      actions    = ["lambda:InvokeFunction"]
      resources  = var.data_access.function_arns
      conditions = []
    } if length(var.data_access.function_arns) > 0 },
    { for sid in ["ReadSecrets"] : sid => {
      effect     = "Allow"
      actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy", "secretsmanager:GetSecretValue", "secretsmanager:ListSecretVersionIds"]
      resources  = var.data_access.secret_arns
      conditions = []
    } if length(var.data_access.secret_arns) > 0 },
    { for sid in ["CallModels"] : sid => {
      effect     = "Allow"
      actions    = ["bedrock:InvokeModel"]
      resources  = var.data_access.model_arns
      conditions = []
    } if length(var.data_access.model_arns) > 0 },
    { for sid in ["UseKeys"] : sid => {
      effect     = "Allow"
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
      resources  = var.data_access.kms_key_arns
      conditions = []
    } if length(var.data_access.kms_key_arns) > 0 },
    { for sid in ["UseLakeFormation"] : sid => {
      effect     = "Allow"
      actions    = ["lakeformation:GetDataAccess"]
      resources  = ["*"]
      conditions = []
    } if var.data_access.lake_formation },
    var.data_access.statements,
  )
}
