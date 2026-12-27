locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  managed       = var.type == "managed"
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  dns_suffix    = data.aws_partition.current.dns_suffix
  role_arn      = var.role == null ? module.role[0].arn : var.role.arn
  sync_key_arn  = local.managed ? null : var.kms_key_arn

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  buckets    = { for label, source in var.data_sources : label => source.s3 if source.s3 != null }
  connectors = { for label, source in var.data_sources : label => source.connector if source.connector != null }

  source_types = {
    for label, source in var.data_sources : label => source.s3 != null ? "S3" : source.custom != null ? "CUSTOM" : source.connector.type
  }

  connector_parameters = merge(
    {
      for label, bucket in local.buckets : label => jsonencode(merge(
        {
          type       = "S3"
          version    = "1"
          aclEnabled = var.data_sources[label].access_lists
          connectionConfiguration = {
            bucketName           = element(split(":::", bucket.bucket_arn), 1)
            bucketOwnerAccountId = coalesce(bucket.account_id, local.account_id)
          }
          filterConfiguration = merge(
            { maxFileSizeInMegaBytes = tostring(coalesce(bucket.max_file_size_mb, 500)) },
            {
              for field, texts in {
                inclusionPrefixes = bucket.prefixes
                exclusionPrefixes = bucket.exclude_prefixes
                inclusionPatterns = bucket.include_patterns
                exclusionPatterns = bucket.exclude_patterns
              } : field => sort(texts) if length(texts) > 0
            },
          )
        },
        { for field, text in { metadataFilesPrefix = bucket.metadata_prefix } : field => text if text != null },
        { for field, key in { aclConfiguration = bucket.access_list_key } : field => { globalAccessControlListS3Uri = "s3://${element(split(":::", bucket.bucket_arn), 1)}/${key}" } if key != null },
      ))
    },
    {
      for label, connector in local.connectors : label => jsonencode(merge(
        jsondecode(connector.settings),
        { type = connector.type, version = "1" },
        { for field, type in { connectorType = connector.type } : field => type if contains(["DROPBOX", "SALESFORCE", "SERVICENOW", "ZENDESK"], type) },
        { for field, enabled in { aclEnabled = var.data_sources[label].access_lists } : field => enabled if connector.type != "WEB" },
        {
          connectionConfiguration = merge(
            jsondecode(connector.settings).connectionConfiguration,
            { for field, arn in { secretArn = connector.secret_arn } : field => arn if arn != null },
            {
              for field, file in { certificateS3Path = connector.certificate } : field => {
                s3BucketName                         = element(split(":::", file.bucket_arn), 1)
                s3KeyName                            = file.key
              } if file != null
            },
          )
        },
      ))
    },
    {
      for label, source in var.data_sources : label => jsonencode({ type = "CUSTOM", version = "1", aclEnabled = source.access_lists }) if source.custom != null
    },
  )

  store_arns = [
    for arn in [
      try(var.store.s3_vectors.index_arn, null), try(var.store.opensearch_serverless.collection_arn, null), try(var.store.opensearch.domain_arn, null),
      try(var.store.aurora.cluster_arn, null), try(var.store.neptune_analytics.graph_arn, null),
    ] : arn if arn != null
  ]

  models = concat(
    var.embedding == null ? [] : [{ model_arn = var.embedding.model_arn, invoke_arns = var.embedding.invoke_arns }],
    try(var.store.neptune_analytics, null) == null ? [] : [{ model_arn = var.store.neptune_analytics.model_arn, invoke_arns = var.store.neptune_analytics.invoke_arns }],
    [for source in values(var.data_sources) : { model_arn = source.parsing.model_arn, invoke_arns = source.parsing.invoke_arns } if source.parsing != null],
  )

  secrets = concat(
    [for connector in values(local.connectors) : { arn = connector.secret_arn, kms_key_arn = connector.secret_kms_key_arn, renew = connector.renew_secret } if connector.secret_arn != null],
    [
      for store in [try(var.store.aurora, null), try(var.store.mongodb_atlas, null), try(var.store.pinecone, null), try(var.store.redis, null)] :
      { arn = store.secret_arn, kms_key_arn = store.secret_kms_key_arn, renew = false } if store != null
    ],
  )

  third_party_secret_arns = [for store in [try(var.store.mongodb_atlas, null), try(var.store.pinecone, null), try(var.store.redis, null)] : store.secret_arn if store != null]

  certificates    = [for connector in values(local.connectors) : connector.certificate if connector.certificate != null]
  transformations = [for source in values(var.data_sources) : source.transformation if source.transformation != null]

  work_buckets = concat(
    var.image_storage == null ? [] : [{ bucket_arn = var.image_storage.bucket_arn, prefix = "", kms_key_arn = var.image_storage.kms_key_arn }],
    [for step in local.transformations : { bucket_arn = step.bucket_arn, prefix = step.prefix == null ? "" : "${trimsuffix(step.prefix, "/")}/", kms_key_arn = step.kms_key_arn }],
  )

  bucket_owners = distinct([for bucket in values(local.buckets) : coalesce(bucket.account_id, local.account_id)])

  source_statements = concat(
    [
      for owner in local.bucket_owners : {
        Sid       = "ListBucketsOf${owner}"
        Effect    = "Allow"
        Action    = ["s3:ListBucket"]
        Resource  = distinct([for bucket in values(local.buckets) : bucket.bucket_arn if coalesce(bucket.account_id, local.account_id) == owner])
        Condition = { StringEquals = { "aws:ResourceAccount" = owner } }
      }
    ],
    [
      for owner in local.bucket_owners : {
        Sid    = "ReadDocumentsOf${owner}"
        Effect = "Allow"
        Action = ["s3:GetObject"]
        Resource = distinct(flatten([
          for bucket in values(local.buckets) : concat(
            length(bucket.prefixes) == 0 ? ["${bucket.bucket_arn}/*"] : [for prefix in sort(bucket.prefixes) : "${bucket.bucket_arn}/${prefix}*"],
            [for prefix in [bucket.metadata_prefix] : "${bucket.bucket_arn}/${prefix}*" if prefix != null],
            [for key in [bucket.access_list_key] : "${bucket.bucket_arn}/${key}" if key != null],
          ) if coalesce(bucket.account_id, local.account_id) == owner
        ]))
        Condition = { StringEquals = { "aws:ResourceAccount" = owner } }
      }
    ],
  )

  rights = {
    CallModels = {
      actions   = ["bedrock:InvokeModel"]
      resources = distinct(flatten([for model in local.models : model.invoke_arns == null ? [model.model_arn] : model.invoke_arns]))
      condition = null
    }
    CallModelsLater = {
      actions = ["bedrock:GetAsyncInvoke", "bedrock:InvokeModel"]
      resources = length([for model in local.models : true if strcontains(model.model_arn, "multimodal-embeddings")]) > 0 ? [
        "arn:${local.partition}:bedrock:${local.region}::async-invoke/*", "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:async-invoke/*",
      ] : []
      condition = null
    }
    LookUpInferenceProfiles = {
      actions   = ["bedrock:GetInferenceProfile"]
      resources = length([for model in local.models : true if model.invoke_arns != null]) > 0 ? ["*"] : []
      condition = null
    }
    WriteMetrics = {
      actions   = ["cloudwatch:PutMetricData"]
      resources = local.managed ? ["*"] : []
      condition = { StringEquals = { "cloudwatch:namespace" = "AWS/Bedrock/KnowledgeBases" } }
    }
    ReadCertificates = {
      actions   = ["s3:GetObject"]
      resources = distinct([for file in local.certificates : "${file.bucket_arn}/${file.key}"])
      condition = null
    }
    DecryptFiles = {
      actions = ["kms:Decrypt"]
      resources = distinct(concat(
        [for bucket in values(local.buckets) : bucket.kms_key_arn if bucket.kms_key_arn != null],
        [for file in local.certificates : file.kms_key_arn if file.kms_key_arn != null],
      ))
      condition = { StringEquals = { "kms:ViaService" = "s3.${local.region}.${local.dns_suffix}" } }
    }
    LookUpKeys = {
      actions   = ["kms:DescribeKey"]
      resources = local.managed ? distinct([for bucket in values(local.buckets) : bucket.kms_key_arn if bucket.kms_key_arn != null && coalesce(bucket.account_id, local.account_id) != local.account_id]) : []
      condition = null
    }
    ListWorkBuckets = {
      actions   = ["s3:ListBucket"]
      resources = distinct([for bucket in local.work_buckets : bucket.bucket_arn])
      condition = { StringEquals = { "aws:ResourceAccount" = local.account_id } }
    }
    UseWorkBuckets = {
      actions   = ["s3:DeleteObject", "s3:GetObject", "s3:PutObject"]
      resources = distinct([for bucket in local.work_buckets : "${bucket.bucket_arn}/${bucket.prefix}*"])
      condition = { StringEquals = { "aws:ResourceAccount" = local.account_id } }
    }
    EncryptWorkBuckets = {
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = distinct([for bucket in local.work_buckets : bucket.kms_key_arn if bucket.kms_key_arn != null])
      condition = { StringEquals = { "kms:ViaService" = "s3.${local.region}.${local.dns_suffix}" } }
    }
    CallFunctions = {
      actions   = ["lambda:InvokeFunction"]
      resources = distinct(flatten([for step in local.transformations : [step.function_arn, "${step.function_arn}:*"]]))
      condition = null
    }
    ReadSecrets = {
      actions   = ["secretsmanager:GetSecretValue"]
      resources = distinct([for secret in local.secrets : secret.arn])
      condition = null
    }
    RenewSecrets = {
      actions   = ["secretsmanager:PutSecretValue"]
      resources = distinct([for secret in local.secrets : secret.arn if secret.renew])
      condition = null
    }
    DecryptSecrets = {
      actions   = ["kms:Decrypt"]
      resources = distinct([for secret in local.secrets : secret.kms_key_arn if secret.kms_key_arn != null])
      condition = { StringEquals = { "kms:ViaService" = "secretsmanager.${local.region}.${local.dns_suffix}" } }
    }
    EncryptSecrets = {
      actions   = ["kms:GenerateDataKey"]
      resources = distinct([for secret in local.secrets : secret.kms_key_arn if secret.kms_key_arn != null && secret.renew])
      condition = { StringEquals = { "kms:ViaService" = "secretsmanager.${local.region}.${local.dns_suffix}" } }
    }
    EncryptSyncs = {
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = [for arn in [local.sync_key_arn] : arn if arn != null]
      condition = null
    }
    UseVectorIndex = {
      actions   = ["s3vectors:DeleteVectors", "s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:PutVectors", "s3vectors:QueryVectors"]
      resources = [for store in [try(var.store.s3_vectors, null)] : store.index_arn if store != null]
      condition = null
    }
    DecryptVectorIndex = {
      actions   = ["kms:Decrypt"]
      resources = [for arn in [try(var.store.s3_vectors.kms_key_arn, null)] : arn if arn != null]
      condition = { StringEquals = { "kms:ViaService" = "s3vectors.${local.region}.${local.dns_suffix}" } }
    }
    UseThirdPartyStore = {
      actions   = ["bedrock:AssociateThirdPartyKnowledgeBase"]
      resources = length(local.third_party_secret_arns) > 0 ? ["*"] : []
      condition = { StringEquals = { "bedrock:ThirdPartyKnowledgeBaseCredentialsSecretArn" = local.third_party_secret_arns } }
    }
    UseCollection = {
      actions   = ["aoss:APIAccessAll"]
      resources = [for store in [try(var.store.opensearch_serverless, null)] : store.collection_arn if store != null]
      condition = null
    }
    DescribeDomain = {
      actions   = ["es:DescribeDomain"]
      resources = [for store in [try(var.store.opensearch, null)] : store.domain_arn if store != null]
      condition = null
    }
    UseDomainIndex = {
      actions   = ["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPost", "es:ESHttpPut"]
      resources = flatten([for store in [try(var.store.opensearch, null)] : ["${store.domain_arn}/${store.index_name}", "${store.domain_arn}/${store.index_name}/*"] if store != null])
      condition = null
    }
    UseCluster = {
      actions   = ["rds-data:BatchExecuteStatement", "rds-data:ExecuteStatement", "rds:DescribeDBClusters"]
      resources = [for store in [try(var.store.aurora, null)] : store.cluster_arn if store != null]
      condition = null
    }
    UseGraph = {
      actions   = ["neptune-graph:DeleteDataViaQuery", "neptune-graph:GetGraph", "neptune-graph:ReadDataViaQuery", "neptune-graph:WriteDataViaQuery"]
      resources = [for store in [try(var.store.neptune_analytics, null)] : store.graph_arn if store != null]
      condition = null
    }
  }

  role_statements = concat(
    local.source_statements,
    [
      for sid, right in local.rights : merge(
        { Sid = sid, Effect = "Allow", Action = right.actions, Resource = right.resources },
        { for field, condition in { Condition = right.condition } : field => condition if condition != null },
      ) if length(right.resources) > 0
    ],
  )

  retrieve_policy = {
    Version = "2012-10-17"
    Statement = [{
      Sid      = "SearchKnowledgeBase"
      Effect   = "Allow"
      Action   = ["bedrock:Retrieve"]
      Resource = aws_bedrockagent_knowledge_base.this.arn
    }]
  }

  delivery_prefix = length(local.rendered_name) <= 38 ? local.rendered_name : "${substr(local.rendered_name, 0, 32)}-${substr(md5(local.rendered_name), 0, 5)}"

  deliveries = merge(
    var.logs.create ? { logs = "APPLICATION_LOGS" } : {},
    var.tracing ? { traces = "TRACES" } : {},
  )

  metric_alarms = {
    client_errors = {
      metric    = "ClientErrors"
      statistic = "Sum"
      default   = null
      text      = "searches in 5 minutes failed because of the caller, such as a missing right or a wrong filter. Look at the logs of the apps."
    }
    data_size = {
      metric    = "RawDataSize"
      statistic = "Maximum"
      default   = 8000
      period    = 3600
      missing   = "ignore"
      text      = "GB of documents are stored. AWS allows 10 TB for one knowledge base: ask for more, or make a second one."
    }
    requests = {
      metric    = "Invocations"
      statistic = "Sum"
      default   = null
      text      = "searches in 5 minutes. Each one costs money: look for an app that asks too often."
    }
    server_errors = {
      metric    = "ServerErrors"
      statistic = "Sum"
      default   = 0
      text      = "searches in 5 minutes failed inside AWS. Look at the AWS Health Dashboard, and let the apps try again."
    }
    throttles = {
      metric    = "Throttles"
      statistic = "Sum"
      default   = 0
      text      = "searches in 5 minutes were refused, because there were too many. Let the apps wait and try again, or ask AWS for a higher quota."
    }
  }

  thresholds = merge(
    { for key, alarm in local.metric_alarms : key => alarm.default if local.managed && alarm.default != null },
    var.logs.create ? { failed_documents = 0 } : {},
    var.alarms.thresholds,
  )

  alarm_keys     = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])
  count_failures = contains(local.alarm_keys, "failed_documents")
  log_namespace  = "${local.rendered_name}-knowledge-base"

  alarms = merge(
    {
      for key, alarm in local.metric_alarms : key => {
        description         = "Knowledge base ${local.rendered_name}: more than ${local.thresholds[key]} ${alarm.text}"
        comparison_operator = "GreaterThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = "AWS/Bedrock/KnowledgeBases"
        metric_name         = alarm.metric
        dimensions = merge(
          { KnowledgeBaseId = "knowledge-base/${aws_bedrockagent_knowledge_base.this.id}" },
          key == "data_size" ? {} : { Operation = "Retrieve" },
        )
        statistic           = alarm.statistic
        period              = lookup(alarm, "period", 300)
        evaluation_periods  = 1
        datapoints_to_alarm = 1
        treat_missing_data  = lookup(alarm, "missing", "notBreaching")
      } if contains(local.alarm_keys, key)
    },
    {
      for key in ["failed_documents"] : key => {
        description         = "Knowledge base ${local.rendered_name}: more than ${local.thresholds[key]} errors in 5 minutes during a sync. The log group ${local.log_group_name} names each document and the reason."
        comparison_operator = "GreaterThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = local.log_namespace
        metric_name         = "FailedDocuments"
        dimensions          = {}
        statistic           = "Sum"
        period              = 300
        evaluation_periods  = 1
        datapoints_to_alarm = 1
        treat_missing_data  = "notBreaching"
      } if contains(local.alarm_keys, key)
    },
  )

  failure_pattern = "{ ${join(" || ", [
    "($.level = \"ERROR\")",
    "($.event.ingestion_job_status = \"FAILED\")",
    "($.event.connector_document_status.Status = \"FAILED\")",
    "($.event.status = \"FAILED\")",
    "($.event.status = \"INGESTION_JOB_FAILED\")",
  ])} }"

  log_group_name = "/aws/vendedlogs/knowledge-base/${local.rendered_name}/sync"
}
