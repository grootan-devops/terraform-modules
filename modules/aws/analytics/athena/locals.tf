locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id
  s3_service = "s3.${local.region}.${data.aws_partition.current.dns_suffix}"
  athena_arn = "arn:${local.partition}:athena:${local.region}:${local.account_id}"
  glue_arn   = "arn:${local.partition}:glue:${local.region}"

  results_bucket = var.results == null ? "" : split(":::", var.results.bucket_arn)[1]
  results_prefix = var.results == null ? "" : coalesce(var.results.prefix, "${local.rendered_name}/")

  table_buckets = {
    for label, bucket in var.access.table_buckets : label => {
      arn        = bucket.arn
      account_id = split(":", bucket.arn)[4]
      name       = split("bucket/", bucket.arn)[1]
      namespaces = bucket.namespaces
    }
  }

  catalog_resources = distinct(concat(
    ["${local.glue_arn}:${local.account_id}:catalog", "${local.glue_arn}:${local.account_id}:database/default"],
    flatten([for database in values(var.access.databases) : concat(
      ["${local.glue_arn}:${coalesce(database.account_id, local.account_id)}:catalog", "${local.glue_arn}:${coalesce(database.account_id, local.account_id)}:database/${database.name}"],
      [for table in database.tables : "${local.glue_arn}:${coalesce(database.account_id, local.account_id)}:table/${database.name}/${table}"],
    )]),
    flatten([for bucket in values(local.table_buckets) : concat(
      ["${local.glue_arn}:${bucket.account_id}:catalog/s3tablescatalog", "${local.glue_arn}:${bucket.account_id}:catalog/s3tablescatalog/${bucket.name}"],
      flatten([for namespace in bucket.namespaces : [
        "${local.glue_arn}:${bucket.account_id}:database/s3tablescatalog/${bucket.name}/${namespace}",
        "${local.glue_arn}:${bucket.account_id}:table/s3tablescatalog/${bucket.name}/${namespace}/*",
      ]]),
    )]),
  ))

  data_keys = distinct(concat(
    var.access.lake_formation ? [] : [for bucket in values(var.access.table_buckets) : bucket.kms_key_arn if bucket.kms_key_arn != null],
    [for bucket in values(var.access.buckets) : bucket.kms_key_arn if bucket.kms_key_arn != null],
  ))

  connector_arns = [for catalog in values(var.data_catalogs) : catalog.function_arn if catalog.function_arn != null]

  policy_levels = {
    user = {
      catalog = []
      tables  = []
      files   = []
      keys    = ["kms:Decrypt"]
    }
    writer = {
      catalog = ["glue:BatchCreatePartition", "glue:CreatePartition", "glue:CreateTable", "glue:UpdatePartition", "glue:UpdateTable"]
      tables  = ["s3tables:CreateTable", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"]
      files   = ["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:ListMultipartUploadParts", "s3:PutObject"]
      keys    = ["kms:Decrypt", "kms:GenerateDataKey"]
    }
  }

  policy_json = {
    for level, more in local.policy_levels : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid    = "RunQueries"
            Effect = "Allow"
            Action = [
              "athena:BatchGetNamedQuery",
              "athena:BatchGetPreparedStatement",
              "athena:BatchGetQueryExecution",
              "athena:GetNamedQuery",
              "athena:GetPreparedStatement",
              "athena:GetQueryExecution",
              "athena:GetQueryResults",
              "athena:GetQueryResultsStream",
              "athena:GetQueryRuntimeStatistics",
              "athena:GetWorkGroup",
              "athena:ListNamedQueries",
              "athena:ListPreparedStatements",
              "athena:ListQueryExecutions",
              "athena:StartQueryExecution",
              "athena:StopQueryExecution",
            ]
            Resource = [aws_athena_workgroup.this.arn]
          },
          {
            Sid      = "SeeCatalogs"
            Effect   = "Allow"
            Action   = ["athena:GetDataCatalog", "athena:GetDatabase", "athena:GetTableMetadata", "athena:ListDatabases", "athena:ListTableMetadata"]
            Resource = ["${local.athena_arn}:datacatalog/*"]
          },
          {
            Sid      = "FillTheConsole"
            Effect   = "Allow"
            Action   = ["athena:ListDataCatalogs", "athena:ListEngineVersions", "athena:ListWorkGroups"]
            Resource = ["*"]
          },
          {
            Sid    = "UseTables"
            Effect = "Allow"
            Action = concat(
              ["glue:BatchGetPartition", "glue:GetCatalog", "glue:GetDatabase", "glue:GetDatabases", "glue:GetPartition", "glue:GetPartitions", "glue:GetTable", "glue:GetTables"],
              more.catalog,
            )
            Resource = local.catalog_resources
          },
        ],
        [for used in [var.results != null] : {
          Sid      = "FindResults"
          Effect   = "Allow"
          Action   = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
          Resource = [var.results.bucket_arn]
        } if used],
        [for used in [var.results != null] : {
          Sid      = "KeepResults"
          Effect   = "Allow"
          Action   = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:ListMultipartUploadParts", "s3:PutObject"]
          Resource = ["${var.results.bucket_arn}/${local.results_prefix}*"]
        } if used],
        [for key in data.aws_kms_key.this : {
          Sid      = "UseKeyOfResults"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
          Resource = [key.arn]
        }],
        [for used in [length(var.access.buckets) > 0] : {
          Sid      = "FindFiles"
          Effect   = "Allow"
          Action   = ["s3:GetBucketLocation", "s3:ListBucket"]
          Resource = distinct([for bucket in values(var.access.buckets) : bucket.arn])
        } if used],
        [for used in [length(var.access.buckets) > 0] : {
          Sid      = "UseFiles"
          Effect   = "Allow"
          Action   = concat(["s3:GetObject"], more.files)
          Resource = [for bucket in values(var.access.buckets) : "${bucket.arn}/${bucket.prefix}*"]
        } if used],
        [for used in [length(var.access.table_buckets) > 0 && !var.access.lake_formation] : {
          Sid    = "UseTableBuckets"
          Effect = "Allow"
          Action = concat(
            ["s3tables:GetNamespace", "s3tables:GetTable", "s3tables:GetTableBucket", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:ListNamespaces", "s3tables:ListTables"],
            more.tables,
          )
          Resource = flatten([for bucket in values(local.table_buckets) : [bucket.arn, "${bucket.arn}/table/*"]])
        } if used],
        [for used in [length(local.data_keys) > 0] : {
          Sid       = "UseKeysOfData"
          Effect    = "Allow"
          Action    = more.keys
          Resource  = local.data_keys
          Condition = { StringEquals = { "kms:ViaService" = local.s3_service } }
        } if used],
        [for used in [var.access.lake_formation] : {
          Sid      = "AskLakeFormation"
          Effect   = "Allow"
          Action   = ["lakeformation:GetDataAccess"]
          Resource = ["*"]
        } if used],
        [for used in [length(local.connector_arns) > 0] : {
          Sid      = "CallConnectors"
          Effect   = "Allow"
          Action   = ["lambda:InvokeFunction"]
          Resource = local.connector_arns
        } if used],
      )
    })
  }

  event_states = {
    cancelled = ["CANCELLED", "CANCELED"]
    failed    = ["FAILED"]
    succeeded = ["SUCCEEDED"]
  }

  possible_alarms = {
    failed_queries = { select = "COUNT(TotalExecutionTime)", where = " AND QueryState = 'FAILED'", unit = 1, period = 300, periods = 1, threshold = 10, text = "Many queries of ${local.rendered_name} fail. Look at the recent queries of the workgroup in Athena: wrong SQL, missing rights or a changed table." }
    queue_seconds  = { select = "MAX(QueryQueueTime)", where = "", unit = 1000, period = 300, periods = 3, threshold = 60, text = "Queries of ${local.rendered_name} wait long before they start. Run fewer at once, ask for more active DML queries in Service Quotas, or set capacity." }
    scanned_gb     = { select = "SUM(ProcessedBytes)", where = "", unit = 1073741824, period = 3600, periods = 1, threshold = null, text = "The queries of ${local.rendered_name} read more data in one hour than you expect, which costs money. Look for a query without a filter on a partition. enabled = false stops the workgroup." }
  }

  alarm_keys = keys(local.possible_alarms)

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = alarm.text
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold) * alarm.unit
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.periods
      treat_missing_data  = "notBreaching"

      metric_queries = {
        q1 = {
          expression  = "SELECT ${alarm.select} FROM \"AWS/Athena\" WHERE WorkGroup = '${aws_athena_workgroup.this.name}'${alarm.where}"
          period      = alarm.period
          return_data = true
        }
      }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
