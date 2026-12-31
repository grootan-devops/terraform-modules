locals {
  rendered_name   = "${var.application}-${var.environment}-${var.name}"
  collection_name = coalesce(var.collection_name, local.rendered_name)
  account_id      = data.aws_caller_identity.current.account_id
  region          = data.aws_region.current.region
  group_name      = var.existing_group == null ? one(aws_opensearchserverless_collection_group.this[*].name) : one(data.aws_opensearchserverless_collection_group.existing[*].name)
  group_id        = var.existing_group == null ? one(aws_opensearchserverless_collection_group.this[*].id) : one(data.aws_opensearchserverless_collection_group.existing[*].id)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  fixed = {
    name       = local.collection_name
    type       = var.type
    encryption = var.encryption
    key        = var.kms_key_arn
    group      = var.existing_group == null ? "own" : var.existing_group.name
  }

  types = { search = "SEARCH", time_series = "TIMESERIES", vector = "VECTORSEARCH" }

  max_ocu = {
    indexing = var.existing_group == null ? var.capacity.max_indexing : coalesce(try(data.aws_opensearchserverless_collection_group.existing[0].capacity_limits[0].max_indexing_capacity_in_ocu, null), 96)
    search   = var.existing_group == null ? var.capacity.max_search : coalesce(try(data.aws_opensearchserverless_collection_group.existing[0].capacity_limits[0].max_search_capacity_in_ocu, null), 96)
  }

  network_services = concat(
    length(var.indexes) > 0 && !var.network.public ? ["aoss.amazonaws.com"] : [],
    var.network.bedrock ? ["bedrock.amazonaws.com"] : [],
  )

  network_rules = [
    for endpoint in concat(["collection"], var.network.dashboards ? ["dashboard"] : []) : merge(
      {
        Description     = endpoint == "collection" ? "Who reaches the data" : "Who reaches Dashboards"
        Rules           = [{ ResourceType = endpoint, Resource = ["collection/${aws_opensearchserverless_collection.this.name}"] }]
        AllowFromPublic = var.network.public
      },
      { for key in ["SourceVPCEs"] : key => sort(var.network.vpc_endpoint_ids) if length(var.network.vpc_endpoint_ids) > 0 },
      { for key in ["SourceServices"] : key => local.network_services if length(local.network_services) > 0 && endpoint == "collection" },
    )
  ]

  index_policy_name = "${trimsuffix(substr(local.collection_name, 0, 21), "-")}-index-${substr(md5(local.collection_name), 0, 4)}"

  index_fields = {
    for name, index in var.indexes : name => merge(
      { for field, type in index.fields : field => { type = type } },
      { for field, vector in index.vectors : field => merge(
        { type = "knn_vector", dimension = vector.dimensions, space_type = vector.binary ? "hamming" : vector.distance },
        vector.binary ? { data_type = "binary" } : {},
        vector.compression == null ? {} : { compression_level = vector.compression },
        index.for_bedrock ? { method = { name = "hnsw", engine = "faiss" } } : {},
      ) },
      { for field, indexed in { AMAZON_BEDROCK_TEXT_CHUNK = true, AMAZON_BEDROCK_METADATA = false } : field => { type = "text", index = indexed } if index.for_bedrock },
    )
  }

  index_schemas = {
    for name, index in var.indexes : name => jsonencode(merge(
      { mappings = { properties = local.index_fields[name] } },
      length(index.vectors) > 0 ? { settings = { index = { knn = true } } } : {},
    ))
  }

  index_parts = merge(
    { for name, index in var.indexes : name => length(index.vectors) > 0 ? local.index_schemas[name] : "no vectors" },
    merge([for name, index in var.indexes : { for field, type in index.fields : "${name}/${field}" => type } if length(index.vectors) == 0]...),
  )

  access_levels = {
    reader = {
      principals = var.reader_arns
      collection = ["aoss:DescribeCollectionItems"]
      index      = ["aoss:DescribeIndex", "aoss:ReadDocument"]
    }
    writer = {
      principals = var.writer_arns
      collection = ["aoss:CreateCollectionItems", "aoss:DescribeCollectionItems", "aoss:UpdateCollectionItems"]
      index      = ["aoss:CreateIndex", "aoss:DescribeIndex", "aoss:ReadDocument", "aoss:UpdateIndex", "aoss:WriteDocument"]
    }
    admin = {
      principals = var.admin_arns
      collection = ["aoss:CreateCollectionItems", "aoss:DeleteCollectionItems", "aoss:DescribeCollectionItems", "aoss:DescribeSnapshot", "aoss:RestoreSnapshot", "aoss:UpdateCollectionItems"]
      index      = ["aoss:CreateIndex", "aoss:DeleteIndex", "aoss:DescribeIndex", "aoss:ReadDocument", "aoss:UpdateIndex", "aoss:WriteDocument"]
    }
  }

  has_access = length(var.reader_arns) + length(var.writer_arns) + length(var.admin_arns) > 0
  role_arns  = [for principal in concat(values(var.reader_arns), values(var.writer_arns), values(var.admin_arns)) : principal if startswith(principal, "arn:")]

  access_rules = [
    for level in ["reader", "writer", "admin"] : {
      Description = "Rights of each ${level}"
      Rules = [
        { ResourceType = "collection", Resource = ["collection/${aws_opensearchserverless_collection.this.name}"], Permission = local.access_levels[level].collection },
        { ResourceType = "index", Resource = ["index/${aws_opensearchserverless_collection.this.name}/*"], Permission = local.access_levels[level].index },
      ]
      Principal = sort(distinct(values(local.access_levels[level].principals)))
    } if length(local.access_levels[level].principals) > 0
  ]

  user_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{ Sid = "UseCollection", Effect = "Allow", Action = ["aoss:APIAccessAll"], Resource = [aws_opensearchserverless_collection.this.arn] }],
      [for used in [var.network.dashboards] : {
        Sid       = "UseDashboards"
        Effect    = "Allow"
        Action    = ["aoss:DashboardsAccessAll"]
        Resource  = ["arn:${data.aws_partition.current.partition}:aoss:${local.region}:${local.account_id}:dashboards/default"]
        Condition = { StringEquals = { "aoss:collection" = [aws_opensearchserverless_collection.this.name] } }
      } if used],
    )
  })

  collection_dimensions = { ClientId = local.account_id, CollectionId = aws_opensearchserverless_collection.this.id, CollectionName = aws_opensearchserverless_collection.this.name }
  group_dimensions      = { ClientId = local.account_id, CollectionGroupId = local.group_id, CollectionGroupName = local.group_name }

  alarm_catalog = {
    server_errors     = { metric = "5xx", statistic = "Sum", dimensions = local.collection_dimensions, threshold = 1, text = "Requests to ${local.collection_name} fail in OpenSearch. Look if the group is at its max of compute units, and at the AWS Health Dashboard." }
    search_errors     = { metric = "SearchRequestErrors", statistic = "Sum", dimensions = local.collection_dimensions, threshold = 1, text = "Searches in ${local.collection_name} fail. Look at the query, the rights of the role and the compute units for searching." }
    write_errors      = { metric = "IngestionRequestErrors", statistic = "Sum", dimensions = local.collection_dimensions, threshold = 1, text = "Writes to ${local.collection_name} fail. Look at the rights of the writer, the fields of the index and the compute units for indexing." }
    search_slow       = { metric = "SearchRequestLatency", statistic = "Average", dimensions = local.collection_dimensions, threshold = null, text = "Searches in ${local.collection_name} are slow. Make the query smaller, or raise capacity." }
    write_slow        = { metric = "IngestionRequestLatency", statistic = "Average", dimensions = local.collection_dimensions, threshold = null, text = "Writes to ${local.collection_name} are slow. Send bigger batches, or raise capacity." }
    search_capacity   = { metric = "SearchOCU", statistic = "Sum", dimensions = local.group_dimensions, threshold = local.max_ocu.search * 0.8, text = "The group of ${local.collection_name} is near its max of compute units for searching. Raise capacity.max_search, or look for heavy queries." }
    indexing_capacity = { metric = "IndexingOCU", statistic = "Sum", dimensions = local.group_dimensions, threshold = local.max_ocu.indexing * 0.8, text = "The group of ${local.collection_name} is near its max of compute units for writing. Raise capacity.max_indexing, or send less at once." }
  }

  alarm_keys = ["indexing_capacity", "search_capacity", "search_errors", "search_slow", "server_errors", "write_errors", "write_slow"]

  active_alarm_keys = [for key in local.alarm_keys : key if var.alarms.create && !contains(var.alarms.disabled, key) && (!endswith(key, "_slow") || contains(keys(var.alarms.thresholds), key))]

  alarms = {
    for key in local.active_alarm_keys : key => {
      description         = local.alarm_catalog[key].text
      namespace           = "AWS/AOSS"
      metric_name         = local.alarm_catalog[key].metric
      dimensions          = local.alarm_catalog[key].dimensions
      statistic           = local.alarm_catalog[key].statistic
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_catalog[key].threshold)
      treat_missing_data  = "notBreaching"
    }
  }
}
