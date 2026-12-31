locals {
  catalog_read_actions = [
    "glue:BatchGetPartition", "glue:GetDatabase", "glue:GetPartition", "glue:GetPartitions", "glue:GetTable", "glue:GetTables", "glue:GetTableVersion", "glue:GetTableVersions", "glue:GetPartitionIndexes",
  ]

  catalog_write_actions = [
    "glue:BatchCreatePartition", "glue:BatchDeletePartition", "glue:BatchUpdatePartition", "glue:CreatePartition", "glue:CreateTable", "glue:DeletePartition", "glue:UpdatePartition", "glue:UpdateTable",
  ]

  network_connections = { for label, connection in var.connections : label => connection if connection.network != null }

  network_statements = {
    for owner, labels in merge(
      { for label, job in var.jobs : "job/${label}" => job.connections },
      { for label, crawler in var.crawlers : "crawler/${label}" => distinct(concat([for source in crawler.jdbc : source.connection], [for source in crawler.mongodb : source.connection], [for source in crawler.s3 : source.connection if source.connection != null])) },
      { for label, target in var.zero_etl : "zero-etl/${label}" => compact([target.network_connection]) },
      ) : owner => merge([
        for inside in [[for label in labels : local.network_connections[label].network if contains(keys(local.network_connections), label)]] : {
          MakeNetworkInterface = {
            effect  = "Allow"
            actions = ["ec2:CreateNetworkInterface"]
            resources = distinct(concat(
              ["${local.ec2_arn}:network-interface/*"],
              [for network in inside : "${local.ec2_arn}:subnet/${network.subnet_id}"],
              flatten([for network in inside : [for id in network.security_group_ids : "${local.ec2_arn}:security-group/${id}"]]),
            ))
            conditions = []
          }
          DeleteNetworkInterface = {
            effect     = "Allow"
            actions    = ["ec2:DeleteNetworkInterface"]
            resources  = ["${local.ec2_arn}:network-interface/*"]
            conditions = []
          }
          TagNetworkInterface = {
            effect     = "Allow"
            actions    = ["ec2:CreateTags", "ec2:DeleteTags"]
            resources  = ["${local.ec2_arn}:network-interface/*"]
            conditions = [{ test = "ForAllValues:StringEquals", variable = "aws:TagKeys", values = ["aws-glue-service-resource"] }]
          }
          LookAtNetwork = {
            effect     = "Allow"
            actions    = ["ec2:DescribeNetworkInterfaces", "ec2:DescribeRouteTables", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcAttribute", "ec2:DescribeVpcEndpoints"]
            resources  = ["*"]
            conditions = []
          }
        } if length(inside) > 0
    ]...)
  }

  own_job_roles = { for label, job in var.jobs : label => job if job.role == null }

  job_reads = {
    for label, job in local.own_job_roles : label => concat(
      [for arn in job.access.read_s3 : strcontains(arn, "/") ? "${arn}*" : "${arn}/*"],
      [for file in concat([job.script], job.python_files, job.jars, [for module in job.python_modules : module if startswith(module, "s3://")]) : "${local.s3_arn}${trimprefix(file, "s3://")}"],
    )
  }

  job_writes = {
    for label, job in local.own_job_roles : label => concat(
      [for arn in job.access.write_s3 : strcontains(arn, "/") ? "${arn}*" : "${arn}/*"],
      [for folder in [job.temp_folder, job.spark_ui_folder] : "${local.s3_arn}${trimprefix(folder, "s3://")}*" if folder != null],
    )
  }

  job_keys    = { for label, job in local.own_job_roles : label => concat(local.own_keys, job.access.kms_key_arns) }
  job_secrets = { for label, job in local.own_job_roles : label => concat(job.access.secret_arns, [for connection in job.connections : var.connections[connection].secret.arn if var.connections[connection].secret != null]) }

  job_statements = {
    for label, job in local.own_job_roles : label => merge(
      {
        ReadFiles = {
          effect     = "Allow"
          actions    = ["s3:GetObject", "s3:GetObjectVersion"]
          resources  = distinct(local.job_reads[label])
          conditions = []
        }
        ListBuckets = {
          effect     = "Allow"
          actions    = ["s3:GetBucketLocation", "s3:ListBucket"]
          resources  = distinct([for arn in concat(local.job_reads[label], local.job_writes[label]) : split("/", arn)[0]])
          conditions = []
        }
        WriteLogs = {
          effect     = "Allow"
          actions    = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
          resources  = [for kind in ["error", "output"] : "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_prefixes[label]}/${kind}:*"]
          conditions = []
        }
        WriteMetrics = {
          effect     = "Allow"
          actions    = ["cloudwatch:PutMetricData"]
          resources  = ["*"]
          conditions = [{ test = "StringEquals", variable = "cloudwatch:namespace", values = ["Glue", "Glue Data Quality"] }]
        }
        RunJob = {
          effect     = "Allow"
          actions    = ["glue:GetJobBookmark", "glue:GetSecurityConfiguration", "glue:PostLineageEvent", "glue:ResetJobBookmark"]
          resources  = ["*"]
          conditions = []
        }
        LookAtJob = {
          effect     = "Allow"
          actions    = ["glue:GetJob", "glue:GetJobRun", "glue:GetJobRuns"]
          resources  = ["${local.glue_arn}:job/${local.rendered_name}-${label}"]
          conditions = []
        }
        CheckQuality = {
          effect     = "Allow"
          actions    = ["glue:GetDataQualityRuleset", "glue:PublishDataQuality"]
          resources  = ["${local.glue_arn}:dataQualityRuleset/*"]
          conditions = []
        }
        LookAtDefaultDatabase = {
          effect     = "Allow"
          actions    = ["glue:GetDatabase"]
          resources  = ["${local.glue_arn}:catalog", "${local.glue_arn}:database/default", "${local.glue_arn}:database/global_temp"]
          conditions = []
        }
      },
      { for sid in ["WriteFiles"] : sid => {
        effect     = "Allow"
        actions    = ["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:GetObject", "s3:ListMultipartUploadParts", "s3:PutObject"]
        resources  = distinct(local.job_writes[label])
        conditions = []
      } if length(local.job_writes[label]) > 0 },
      { for sid in ["ReadCatalog"] : sid => {
        effect     = "Allow"
        actions    = local.catalog_read_actions
        resources  = concat(["${local.glue_arn}:catalog"], flatten([for database in distinct(concat(job.access.read_databases, job.access.write_databases)) : concat(["${local.glue_arn}:database/${lookup(local.database_names, database, database)}", "${local.glue_arn}:table/${lookup(local.database_names, database, database)}/*"], lookup(local.linked_arns, database, []))]))
        conditions = []
      } if length(job.access.read_databases) + length(job.access.write_databases) > 0 },
      { for sid in ["WriteCatalog"] : sid => {
        effect     = "Allow"
        actions    = local.catalog_write_actions
        resources  = concat(["${local.glue_arn}:catalog"], flatten([for database in job.access.write_databases : concat(["${local.glue_arn}:database/${lookup(local.database_names, database, database)}", "${local.glue_arn}:table/${lookup(local.database_names, database, database)}/*"], lookup(local.linked_arns, database, []))]))
        conditions = []
      } if length(job.access.write_databases) > 0 },
      { for sid in ["LookAtTableBuckets"] : sid => {
        effect     = "Allow"
        actions    = ["s3tables:GetTableBucket", "s3tables:ListNamespaces"]
        resources  = [for bucket in values(job.access.table_buckets) : bucket.arn]
        conditions = []
      } if length(job.access.table_buckets) > 0 },
      { for sid in ["LookAtTableCatalogs"] : sid => {
        effect  = "Allow"
        actions = ["glue:GetCatalog", "glue:GetDatabase", "glue:GetTable", "glue:GetTables"]
        resources = concat(
          ["${local.glue_arn}:catalog", "${local.glue_arn}:catalog/s3tablescatalog"],
          [for bucket in values(job.access.table_buckets) : "${local.glue_arn}:catalog/s3tablescatalog/${split("/", bucket.arn)[1]}"],
          flatten([for bucket in values(job.access.table_buckets) : [for namespace in distinct(concat(bucket.read, bucket.write)) : ["${local.glue_arn}:database/s3tablescatalog/${split("/", bucket.arn)[1]}/${namespace}", "${local.glue_arn}:table/s3tablescatalog/${split("/", bucket.arn)[1]}/${namespace}/*"]]]),
        )
        conditions = []
      } if length(job.access.table_buckets) > 0 },
      { for sid in ["ChangeTableCatalogs"] : sid => {
        effect  = "Allow"
        actions = ["glue:CreateTable", "glue:UpdateTable"]
        resources = concat(
          ["${local.glue_arn}:catalog", "${local.glue_arn}:catalog/s3tablescatalog"],
          flatten([for bucket in values(job.access.table_buckets) : [for namespace in bucket.write : ["${local.glue_arn}:catalog/s3tablescatalog/${split("/", bucket.arn)[1]}", "${local.glue_arn}:database/s3tablescatalog/${split("/", bucket.arn)[1]}/${namespace}", "${local.glue_arn}:table/s3tablescatalog/${split("/", bucket.arn)[1]}/${namespace}/*"]]]),
        )
        conditions = []
      } if length(flatten([for bucket in values(job.access.table_buckets) : bucket.write])) > 0 },
      merge([for name, bucket in job.access.table_buckets : {
        "ReadTables${replace(title(replace(name, "_", " ")), " ", "")}" = {
          effect     = "Allow"
          actions    = ["s3tables:GetNamespace", "s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:ListTables"]
          resources  = [bucket.arn, "${bucket.arn}/table/*"]
          conditions = [{ test = "StringEquals", variable = "s3tables:namespace", values = distinct(concat(bucket.read, bucket.write)) }]
        }
      }]...),
      merge([for name, bucket in job.access.table_buckets : {
        "WriteTables${replace(title(replace(name, "_", " ")), " ", "")}" = {
          effect     = "Allow"
          actions    = ["s3tables:CreateTable", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"]
          resources  = [bucket.arn, "${bucket.arn}/table/*"]
          conditions = [{ test = "StringEquals", variable = "s3tables:namespace", values = bucket.write }]
        }
      } if length(bucket.write) > 0]...),
      { for sid in ["ReadStreams"] : sid => {
        effect     = "Allow"
        actions    = ["kinesis:DescribeStream", "kinesis:DescribeStreamConsumer", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards", "kinesis:SubscribeToShard"]
        resources  = concat(job.access.stream_arns, [for arn in job.access.stream_arns : "${arn}/consumer/*"])
        conditions = []
      } if length(job.access.stream_arns) > 0 },
      { for sid in ["UseConnections"] : sid => {
        effect     = "Allow"
        actions    = ["glue:GetConnection", "glue:GetConnections"]
        resources  = concat(["${local.glue_arn}:catalog"], [for connection in job.connections : "${local.glue_arn}:connection/${local.rendered_name}-${connection}"])
        conditions = []
      } if length(job.connections) > 0 },
      { for sid in ["ReadSecrets"] : sid => {
        effect     = "Allow"
        actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
        resources  = distinct(local.job_secrets[label])
        conditions = []
      } if length(local.job_secrets[label]) > 0 },
      { for sid in ["UseKeys"] : sid => {
        effect     = "Allow"
        actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
        resources  = local.job_keys[label]
        conditions = []
      } if length(local.job_keys[label]) > 0 },
      { for sid in ["UseLakeFormation"] : sid => {
        effect     = "Allow"
        actions    = ["lakeformation:GetDataAccess"]
        resources  = ["*"]
        conditions = []
      } if job.access.lake_formation },
      local.network_statements["job/${label}"],
      job.access.statements,
    )
  }

  own_crawler_roles = { for label, crawler in var.crawlers : label => crawler if crawler.role == null }

  crawler_paths = { for label, crawler in local.own_crawler_roles : label => concat([for source in crawler.s3 : source.path], crawler.iceberg, crawler.hudi, crawler.delta) }
  crawler_keys  = { for label, crawler in local.own_crawler_roles : label => concat(local.own_keys, crawler.kms_key_arns) }

  crawler_objects = { for label, paths in local.crawler_paths : label => [for path in paths : "${local.s3_arn}${strcontains(trimprefix(path, "s3://"), "/") ? trimprefix(path, "s3://") : "${trimprefix(path, "s3://")}/"}*"] }

  crawler_connections = { for label, crawler in local.own_crawler_roles : label => distinct(concat([for source in crawler.jdbc : source.connection], [for source in crawler.mongodb : source.connection], [for source in crawler.s3 : source.connection if source.connection != null])) }

  crawler_secrets = { for label, connections in local.crawler_connections : label => [for connection in connections : var.connections[connection].secret.arn if var.connections[connection].secret != null] }

  crawler_statements = {
    for label, crawler in local.own_crawler_roles : label => merge(
      {
        WriteLogs = {
          effect     = "Allow"
          actions    = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
          resources  = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws-glue/crawlers:*"]
          conditions = []
        }
        RunCrawler = {
          effect     = "Allow"
          actions    = ["glue:GetSecurityConfiguration", "glue:PostLineageEvent"]
          resources  = ["*"]
          conditions = []
        }
        WriteCatalog = {
          effect  = "Allow"
          actions = concat(local.catalog_read_actions, local.catalog_write_actions, ["glue:DeleteTable", "glue:BatchDeleteTable"])
          resources = concat(["${local.glue_arn}:catalog"], flatten([
            for database in distinct(concat([crawler.database], [for source in crawler.catalog : source.database])) :
            ["${local.glue_arn}:database/${lookup(local.database_names, database, database)}", "${local.glue_arn}:table/${lookup(local.database_names, database, database)}/*"]
          ]))
          conditions = []
        }
      },
      { for sid in ["ReadFiles"] : sid => {
        effect     = "Allow"
        actions    = ["s3:GetObject"]
        resources  = distinct(local.crawler_objects[label])
        conditions = []
      } if length(local.crawler_objects[label]) > 0 },
      { for sid in ["ListBuckets"] : sid => {
        effect     = "Allow"
        actions    = ["s3:GetBucketLocation", "s3:ListBucket"]
        resources  = distinct([for arn in local.crawler_objects[label] : split("/", arn)[0]])
        conditions = []
      } if length(local.crawler_objects[label]) > 0 },
      { for sid in ["ReadQueues"] : sid => {
        effect     = "Allow"
        actions    = ["sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ListDeadLetterSourceQueues", "sqs:ListQueueTags", "sqs:PurgeQueue", "sqs:ReceiveMessage", "sqs:SetQueueAttributes"]
        resources  = [for source in crawler.s3 : source.queue.arn if source.queue != null]
        conditions = []
      } if length([for source in crawler.s3 : source if source.queue != null]) > 0 },
      { for sid in ["ReadDynamoDB"] : sid => {
        effect     = "Allow"
        actions    = ["dynamodb:DescribeTable", "dynamodb:Scan"]
        resources  = [for source in crawler.dynamodb : startswith(source.table, "arn:") ? source.table : "arn:${local.partition}:dynamodb:${local.region}:${local.account_id}:table/${source.table}"]
        conditions = []
      } if length(crawler.dynamodb) > 0 },
      { for sid in ["UseConnections"] : sid => {
        effect     = "Allow"
        actions    = ["glue:GetConnection", "glue:GetConnections"]
        resources  = concat(["${local.glue_arn}:catalog"], [for connection in local.crawler_connections[label] : "${local.glue_arn}:connection/${local.rendered_name}-${connection}"])
        conditions = []
      } if length(local.crawler_connections[label]) > 0 },
      { for sid in ["ReadSecrets"] : sid => {
        effect     = "Allow"
        actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
        resources  = distinct(local.crawler_secrets[label])
        conditions = []
      } if length(local.crawler_secrets[label]) > 0 },
      { for sid in ["UseKeys"] : sid => {
        effect     = "Allow"
        actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
        resources  = local.crawler_keys[label]
        conditions = []
      } if length(local.crawler_keys[label]) > 0 },
      { for sid in ["UseLakeFormation"] : sid => {
        effect     = "Allow"
        actions    = ["lakeformation:GetDataAccess"]
        resources  = ["*"]
        conditions = []
      } if crawler.lake_formation },
      local.network_statements["crawler/${label}"],
    )
  }

  optimizer_keys = concat(local.own_keys, [for table in values(local.optimized_tables) : table.kms_key.arn if table.kms_key != null])

  optimizer_statements = merge(
    {
      ChangeFiles = {
        effect     = "Allow"
        actions    = ["s3:DeleteObject", "s3:GetObject", "s3:PutObject"]
        resources  = [for table in values(local.optimized_tables) : "${local.s3_arn}${trimprefix(table.location, "s3://")}*"]
        conditions = []
      }
      ListBuckets = {
        effect     = "Allow"
        actions    = ["s3:ListBucket"]
        resources  = distinct([for table in values(local.optimized_tables) : "${local.s3_arn}${split("/", trimprefix(table.location, "s3://"))[0]}"])
        conditions = []
      }
      ChangeTables = {
        effect  = "Allow"
        actions = ["glue:GetTable", "glue:UpdateTable"]
        resources = distinct(concat(["${local.glue_arn}:catalog"], flatten([
          for label, table in local.optimized_tables : ["${local.glue_arn}:database/${lookup(local.database_names, table.database, table.database)}", "${local.glue_arn}:table/${lookup(local.database_names, table.database, table.database)}/${local.table_names[label]}"]
        ])))
        conditions = []
      }
      WriteLogs = {
        effect     = "Allow"
        actions    = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        resources  = [for kind in ["compaction", "orphan-file-deletion", "retention"] : "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws-glue/iceberg-${kind}/logs:*"]
        conditions = []
      }
    },
    { for sid in ["UseKeys"] : sid => {
      effect     = "Allow"
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = local.optimizer_keys
      conditions = []
    } if length(local.optimizer_keys) > 0 },
  )
}
