locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  network_policy_name = "${local.rendered_name}-net"
  access_policy_name  = "${local.rendered_name}-data"

  # AWS defaults for a NextGen group (min 0 scales to zero, max 96). All four values are always sent.
  capacity = var.collection_group.capacity != null ? var.collection_group.capacity : {
    min_indexing_ocu = 0
    max_indexing_ocu = 96
    min_search_ocu   = 0
    max_search_ocu   = 96
  }

  # Exactly one of the owned group or the existing group exists.
  collection_group = one(concat(
    [for group in aws_opensearchserverless_collection_group.this : {
      id               = group.id
      name             = group.name
      max_indexing_ocu = local.capacity.max_indexing_ocu
      max_search_ocu   = local.capacity.max_search_ocu
    }],
    [for group in data.aws_opensearchserverless_collection_group.existing : {
      id               = group.id
      name             = group.name
      max_indexing_ocu = coalesce(try(group.capacity_limits[0].max_indexing_capacity_in_ocu, null), 96)
      max_search_ocu   = coalesce(try(group.capacity_limits[0].max_search_capacity_in_ocu, null), 96)
    }],
  ))

  # Network policy: one rule set for the collection endpoint and, when dashboards is on, one for
  # Dashboards. A public rule carries no source lists; source_services never reaches Dashboards.
  collection_sources = var.network.allow_public ? {} : merge(
    length(var.network.vpc_endpoint_ids) > 0 ? { SourceVPCEs = sort(var.network.vpc_endpoint_ids) } : {},
    length(var.network.source_services) > 0 ? { SourceServices = sort(var.network.source_services) } : {},
  )

  dashboard_sources = var.network.allow_public ? {} : { SourceVPCEs = sort(var.network.vpc_endpoint_ids) }

  network_policy = jsonencode(concat(
    [merge({
      Description     = "Collection endpoint access for ${local.rendered_name}"
      Rules           = [{ ResourceType = "collection", Resource = ["collection/${local.rendered_name}"] }]
      AllowFromPublic = var.network.allow_public
    }, local.collection_sources)],
    var.network.dashboards ? [merge({
      Description     = "Dashboards access for ${local.rendered_name}"
      Rules           = [{ ResourceType = "dashboard", Resource = ["collection/${local.rendered_name}"] }]
      AllowFromPublic = var.network.allow_public
    }, local.dashboard_sources)] : [],
  ))

  # Data access policy: one statement per non-empty tier, each with one collection rule and one
  # index rule. Permissions are listed explicitly; aoss:* is never written.
  reader_collection_permissions = ["aoss:DescribeCollectionItems"]
  reader_index_permissions      = ["aoss:DescribeIndex", "aoss:ReadDocument"]
  writer_collection_permissions = concat(local.reader_collection_permissions, ["aoss:CreateCollectionItems", "aoss:UpdateCollectionItems"])
  writer_index_permissions      = concat(local.reader_index_permissions, ["aoss:CreateIndex", "aoss:UpdateIndex", "aoss:WriteDocument"])
  admin_collection_permissions  = concat(local.writer_collection_permissions, ["aoss:DeleteCollectionItems", "aoss:DescribeSnapshot", "aoss:RestoreSnapshot"])
  admin_index_permissions       = concat(local.writer_index_permissions, ["aoss:DeleteIndex"])

  access_tiers = [
    { tier = "reader", principals = var.reader_arns, collection = local.reader_collection_permissions, index = local.reader_index_permissions },
    { tier = "writer", principals = var.writer_arns, collection = local.writer_collection_permissions, index = local.writer_index_permissions },
    { tier = "admin", principals = var.admin_arns, collection = local.admin_collection_permissions, index = local.admin_index_permissions },
  ]

  access_statements = [
    for tier in local.access_tiers : {
      Description = "${tier.tier} access to ${local.rendered_name}"
      Rules = [
        { ResourceType = "collection", Resource = ["collection/${local.rendered_name}"], Permission = sort(tier.collection) },
        { ResourceType = "index", Resource = ["index/${local.rendered_name}/*"], Permission = sort(tier.index) },
      ]
      Principal = sort(distinct(values(tier.principals)))
    } if length(tier.principals) > 0
  ]

  access_policy  = jsonencode(local.access_statements)
  principal_arns = distinct(concat(values(var.reader_arns), values(var.writer_arns), values(var.admin_arns)))

  # Identity-side policy each principal needs besides the data access grant.
  data_plane_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "CollectionApiAccess"
        Effect   = "Allow"
        Action   = ["aoss:APIAccessAll"]
        Resource = [aws_opensearchserverless_collection.this.arn]
      }],
      var.network.dashboards ? [{
        Sid      = "DashboardsAccess"
        Effect   = "Allow"
        Action   = ["aoss:DashboardsAccessAll"]
        Resource = ["arn:${data.aws_partition.current.partition}:aoss:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:dashboards/default"]
      }] : [],
    )
  })

  alarm_keys = ["server_errors", "search_request_errors", "ingestion_request_errors", "search_latency", "ingestion_latency", "search_ocu", "indexing_ocu"]

  # ClientId is the account ID (assumed; open question O18, sandbox S7).
  collection_dimensions = {
    ClientId       = data.aws_caller_identity.current.account_id
    CollectionId   = aws_opensearchserverless_collection.this.id
    CollectionName = aws_opensearchserverless_collection.this.name
  }

  group_dimensions = {
    ClientId            = data.aws_caller_identity.current.account_id
    CollectionGroupId   = local.collection_group.id
    CollectionGroupName = local.collection_group.name
  }

  # Default thresholds are module choices, not AWS values. OCU alarms fire at 80% of the group maximum;
  # X9 rejects an OCU alarm on a maximum of 0.
  alarm_defaults = {
    server_errors = {
      metric_name = "5xx"
      statistic   = "Sum"
      threshold   = 1
      dimensions  = local.collection_dimensions
      description = "Collection ${local.rendered_name} returned HTTP 5xx errors for 5 minutes. Check the AWS Health Dashboard and the collection group's OCU usage; raise max capacity if OCUs are at the limit."
    }
    search_request_errors = {
      metric_name = "SearchRequestErrors"
      statistic   = "Sum"
      threshold   = 1
      dimensions  = local.collection_dimensions
      description = "Search requests to ${local.rendered_name} failed for 5 minutes. Check client queries, the data access policy and the search OCU usage."
    }
    ingestion_request_errors = {
      metric_name = "IngestionRequestErrors"
      statistic   = "Sum"
      threshold   = 1
      dimensions  = local.collection_dimensions
      description = "Ingestion requests to ${local.rendered_name} failed for 5 minutes. Check writer permissions, document mappings and the indexing OCU usage."
    }
    search_latency = {
      metric_name = "SearchRequestLatency"
      statistic   = "Average"
      threshold   = 1000
      dimensions  = local.collection_dimensions
      description = "Average search latency on ${local.rendered_name} was at or above the threshold (ms) for 5 minutes. Check query cost and whether search OCUs are capped at the group maximum."
    }
    ingestion_latency = {
      metric_name = "IngestionRequestLatency"
      statistic   = "Average"
      threshold   = 1000
      dimensions  = local.collection_dimensions
      description = "Average ingestion latency on ${local.rendered_name} was at or above the threshold (ms) for 5 minutes. Check bulk request sizes and whether indexing OCUs are capped at the group maximum."
    }
    search_ocu = {
      metric_name = "SearchOCU"
      statistic   = "Sum"
      threshold   = local.collection_group.max_search_ocu * 0.8
      dimensions  = local.group_dimensions
      description = "Search OCUs of group ${local.collection_group.name} reached 80% of its maximum for 5 minutes. Raise max_search_ocu or reduce query load before requests are throttled."
    }
    indexing_ocu = {
      metric_name = "IndexingOCU"
      statistic   = "Sum"
      threshold   = local.collection_group.max_indexing_ocu * 0.8
      dimensions  = local.group_dimensions
      description = "Indexing OCUs of group ${local.collection_group.name} reached 80% of its maximum for 5 minutes. Raise max_indexing_ocu or reduce ingestion load before requests are throttled."
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_defaults : key => {
      description         = alarm.description
      namespace           = "AWS/AOSS"
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      dimensions          = alarm.dimensions
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
    } if !contains(var.alarms.disabled, key)
  } : {}
}
