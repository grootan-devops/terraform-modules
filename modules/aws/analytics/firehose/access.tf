locals {
  s3_actions = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject"]

  written_buckets = merge(
    { bucket = { arn = var.bucket.arn, key = local.bucket_key, has_key = local.bucket_has_key } },
    var.keep_original == null ? {} : { original = { arn = local.original_bucket.arn, key = local.original_bucket.kms_key_arn, has_key = local.original_bucket.has_key } },
  )

  iceberg = {
    tables      = try(var.destination.iceberg.tables, {})
    table_path  = local.table_bucket_name == null ? "" : "s3tablescatalog/${local.table_bucket_name}/"
    in_s3_table = local.kind == "iceberg" && try(var.destination.iceberg.table_bucket_arn, null) != null
    in_bucket   = local.kind == "iceberg" && try(var.destination.iceberg.table_bucket_arn, null) == null
    data_arn    = try(var.destination.iceberg.data_bucket, null) == null ? var.bucket.arn : var.destination.iceberg.data_bucket.arn
    data_prefix = try(var.destination.iceberg.data_bucket.prefix, "")
    key         = try(var.destination.iceberg.kms_key_arn, null)
    lake        = try(var.destination.iceberg.lake_formation, false)
  }

  vpc    = try(coalesce(try(var.destination.opensearch.vpc, null), try(var.destination.opensearch_serverless.vpc, null)), null)
  secret = try(one([for config in [var.destination.redshift, var.destination.splunk, var.destination.https] : config.secret if try(config.secret, null) != null]), null)

  s3_via = { test = "StringEquals", variable = "kms:ViaService", values = ["s3.${local.region}.${local.dns_suffix}"] }

  delivery_statements = merge(
    {
      LookAtBuckets = {
        actions    = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
        resources  = distinct([for bucket in values(local.written_buckets) : bucket.arn])
        conditions = []
      }
      WriteFiles = {
        actions    = concat(local.s3_actions, var.bucket.other_account ? ["s3:PutObjectAcl"] : [])
        resources  = distinct([for bucket in values(local.written_buckets) : "${bucket.arn}/*"])
        conditions = []
      }
    },
    { for name, bucket in local.written_buckets : "UseKeyOf${title(name)}" => {
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = [bucket.key]
      conditions = [
        local.s3_via,
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [bucket.arn, "${bucket.arn}/*"] },
      ]
    } if bucket.has_key },
    { for name in ["WriteLogs"] : name => {
      actions    = ["logs:PutLogEvents"]
      resources  = [for stream in values(local.log_streams) : "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}:log-stream:${stream}"]
      conditions = []
    } if var.error_logs.create },
    { for name in ["ReadKinesis"] : name => {
      actions    = ["kinesis:DescribeStream", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
      resources  = [var.stream_source.kinesis.stream_arn]
      conditions = []
    } if var.stream_source.kinesis != null },
    { for name in ["UseKinesisKey"] : name => {
      actions   = ["kms:Decrypt"]
      resources = [var.stream_source.kinesis.kms_key_arn]
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["kinesis.${local.region}.${local.dns_suffix}"] },
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:kinesis:arn", values = [var.stream_source.kinesis.stream_arn] },
      ]
    } if try(var.stream_source.kinesis.kms_key_arn, null) != null },
    { for name, rights in {
      ConnectToKafka    = { actions = ["kafka-cluster:Connect", "kafka:DescribeCluster", "kafka:DescribeClusterV2", "kafka:GetBootstrapBrokers"], kind = "cluster", end = "" }
      ReadKafkaTopic    = { actions = ["kafka-cluster:DescribeTopic", "kafka-cluster:DescribeTopicDynamicConfiguration", "kafka-cluster:ReadData"], kind = "topic", end = "/${try(var.stream_source.msk.topic, "")}" }
      LookAtKafkaGroups = { actions = ["kafka-cluster:DescribeGroup"], kind = "group", end = "/*" }
      } : name => {
      actions    = rights.actions
      resources  = ["${replace(var.stream_source.msk.cluster_arn, ":cluster/", ":${rights.kind}/")}${rights.end}"]
      conditions = []
    } if var.stream_source.msk != null },
    { for name in ["RunFunction"] : name => {
      actions    = ["lambda:GetFunctionConfiguration", "lambda:InvokeFunction"]
      resources  = [var.processing.lambda.arn]
      conditions = []
    } if var.processing.lambda != null },
    { for name in ["ReadSchema"] : name => {
      actions = ["glue:GetTable", "glue:GetTableVersion", "glue:GetTableVersions"]
      resources = [for end in ["catalog", "database/${try(var.destination.s3.format.database, "")}", "table/${try(var.destination.s3.format.database, "")}/${try(var.destination.s3.format.table, "")}"] :
        "arn:${local.partition}:glue:${local.region}:${try(coalesce(var.destination.s3.format.catalog_id, local.account_id), local.account_id)}:${end}"
      ]
      conditions = []
    } if local.converts },
    { for name in ["CommitTables"] : name => {
      actions = ["glue:GetDatabase", "glue:GetDatabases", "glue:GetTable", "glue:GetTables", "glue:UpdateTable"]
      resources = concat(
        ["${local.glue_arn}:catalog"],
        local.iceberg.in_s3_table ? ["${local.glue_arn}:catalog/s3tablescatalog", local.iceberg_catalog] : [],
        distinct([for table in values(local.iceberg.tables) : "${local.glue_arn}:database/${local.iceberg.table_path}${table.database}"]),
        [for table in values(local.iceberg.tables) : "${local.glue_arn}:table/${local.iceberg.table_path}${table.database}/${table.table}"],
      )
      conditions = []
    } if local.kind == "iceberg" },
    { for name in ["LookAtTableBucket"] : name => {
      actions    = ["s3tables:GetTableBucket"]
      resources  = [var.destination.iceberg.table_bucket_arn]
      conditions = []
    } if local.iceberg.in_s3_table && !local.iceberg.lake },
    { for name in ["WriteTables"] : name => {
      actions    = ["s3tables:GetNamespace", "s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"]
      resources  = [var.destination.iceberg.table_bucket_arn, "${var.destination.iceberg.table_bucket_arn}/table/*"]
      conditions = [{ test = "StringEquals", variable = "s3tables:namespace", values = distinct([for table in values(local.iceberg.tables) : table.database]) }]
    } if local.iceberg.in_s3_table && !local.iceberg.lake },
    { for name in ["UseLakeFormation"] : name => {
      actions    = ["lakeformation:GetDataAccess"]
      resources  = ["*"]
      conditions = []
    } if local.iceberg.lake },
    { for name in ["LookAtTableFiles"] : name => {
      actions    = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
      resources  = [local.iceberg.data_arn]
      conditions = []
    } if local.iceberg.in_bucket },
    { for name in ["WriteTableFiles"] : name => {
      actions    = concat(local.s3_actions, ["s3:DeleteObject"])
      resources  = ["${local.iceberg.data_arn}/${local.iceberg.data_prefix}*"]
      conditions = []
    } if local.iceberg.in_bucket },
    { for name in ["UseTableKey"] : name => {
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = [local.iceberg.key]
      conditions = [
        local.s3_via,
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = local.iceberg.in_s3_table ? ["${try(var.destination.iceberg.table_bucket_arn, "")}/table/*"] : [local.iceberg.data_arn, "${local.iceberg.data_arn}/*"] },
      ]
    } if local.iceberg.key != null && !local.iceberg.lake },
    { for name in ["ReadSecret"] : name => {
      actions    = ["secretsmanager:GetSecretValue"]
      resources  = [local.secret.arn]
      conditions = []
    } if local.secret != null },
    { for name in ["UseSecretKey"] : name => {
      actions    = ["kms:Decrypt"]
      resources  = [local.secret.kms_key_arn]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["secretsmanager.${local.region}.${local.dns_suffix}"] }]
    } if try(local.secret.kms_key_arn, null) != null },
    { for name in ["LookAtDomain"] : name => {
      actions    = ["es:DescribeDomain", "es:DescribeDomainConfig", "es:DescribeDomains"]
      resources  = [var.destination.opensearch.domain_arn]
      conditions = []
    } if var.destination.opensearch != null },
    { for name in ["WriteDocuments"] : name => {
      actions    = ["es:ESHttpGet", "es:ESHttpPost", "es:ESHttpPut"]
      resources  = [var.destination.opensearch.domain_arn, "${var.destination.opensearch.domain_arn}/*"]
      conditions = []
    } if var.destination.opensearch != null },
    { for name in ["WriteCollection"] : name => {
      actions    = ["aoss:APIAccessAll"]
      resources  = [var.destination.opensearch_serverless.collection_arn]
      conditions = []
    } if var.destination.opensearch_serverless != null },
    { for name, rights in {
      LookAtNetwork = { actions = ["ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcAttribute", "ec2:DescribeVpcs"], resources = ["*"] }
      UseNetwork = {
        actions = ["ec2:CreateNetworkInterface", "ec2:CreateNetworkInterfacePermission", "ec2:DeleteNetworkInterface"]
        resources = concat(
          ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:network-interface/*"],
          [for id in try(local.vpc.subnet_ids, []) : "arn:${local.partition}:ec2:${local.region}:${local.account_id}:subnet/${id}"],
          [for id in try(local.vpc.security_group_ids, []) : "arn:${local.partition}:ec2:${local.region}:${local.account_id}:security-group/${id}"],
        )
      }
      } : name => {
      actions    = rights.actions
      resources  = rights.resources
      conditions = []
    } if local.vpc != null },
  )
}

resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "delivery_role" {
  source = "../../security/iam/role"
  count  = var.delivery_role.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-firehose-delivery-${terraform_data.region.output}"
  description              = "Lets the Firehose stream ${local.stream_name} read its source and write to its destination."
  tags                     = var.tags
  trusted_services         = ["firehose.amazonaws.com"]
  managed_policy_arns      = var.delivery_role.managed_policy_arns
  permissions_boundary_arn = var.delivery_role.permissions_boundary_arn

  inline_policies = {
    deliver = { statements = local.delivery_statements }
  }
}
