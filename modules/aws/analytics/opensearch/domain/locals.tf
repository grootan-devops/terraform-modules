locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # The domain name allows 3 to 28 characters; longer rendered names keep a readable prefix plus a stable hash.
  domain_name = length(local.rendered_name) > 28 ? "${substr(local.rendered_name, 0, 23)}-${substr(md5(local.rendered_name), 0, 4)}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # OpenSearch_<major>.<minor> as major * 100 + minor, for version gates (2.11 -> 211, 3.3 -> 303).
  engine_version_number = try(tonumber(regex("^OpenSearch_([0-9]+)\\.([0-9]+)$", var.engine.version)[0]) * 100 + tonumber(regex("^OpenSearch_([0-9]+)\\.([0-9]+)$", var.engine.version)[1]), 0)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  # Built from the name so log group policies and the access policy exist before the domain (no cycle).
  domain_arn = "arn:${local.partition}:es:${data.aws_region.current.region}:${local.account_id}:domain/${local.domain_name}"

  log_group_names = {
    for type in var.logging.log_types : type => "/aws/opensearch/domains/${local.domain_name}/${lookup({
      ES_APPLICATION_LOGS = "application-logs"
      AUDIT_LOGS          = "audit-logs"
      SEARCH_SLOW_LOGS    = "search-slow-logs"
      INDEX_SLOW_LOGS     = "index-slow-logs"
    }, type)}"
  }

  # OpenSearch publishes with the es.amazonaws.com principal, scoped to this account and domain.
  log_producers = {
    opensearch = {
      service         = "es.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = [local.domain_arn]
    }
  }

  access_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      merge(
        {
          Sid    = "DomainHttpAccess"
          Effect = "Allow"
          Principal = {
            AWS = var.access.open_to_all_principals ? ["*"] : (length(var.access.principal_arns) > 0 ? sort(var.access.principal_arns) : ["arn:${local.partition}:iam::${local.account_id}:root"])
          }
          Action   = "es:ESHttp*"
          Resource = "${local.domain_arn}/*"
        },
        length(var.access.source_cidrs) > 0 ? { Condition = { IpAddress = { "aws:SourceIp" = sort(var.access.source_cidrs) } } } : {},
      )
    ]
  })

  client_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "OpenSearchHttpAccess"
        Effect   = "Allow"
        Action   = "es:ESHttp*"
        Resource = "${local.domain_arn}/*"
      }
    ]
  })

  alarm_keys = [
    "cluster_status_red", "cluster_status_yellow", "free_storage_space", "index_writes_blocked", "nodes_minimum",
    "automated_snapshot_failure", "cpu_utilization", "jvm_memory_pressure", "old_gen_jvm_memory_pressure",
    "master_cpu_utilization", "master_jvm_memory_pressure", "master_old_gen_jvm_memory_pressure",
    "kms_key_error", "kms_key_inaccessible", "http_5xx_rate", "master_reachable_from_node",
    "threadpool_write_queue", "threadpool_search_queue", "threadpool_search_rejected", "threadpool_write_rejected",
    "warm_cpu_utilization", "warm_jvm_memory_pressure", "warm_old_gen_jvm_memory_pressure",
    "hot_to_warm_migration_failure_count", "warm_to_cold_migration_failure_count",
  ]

  alarm_dimensions = {
    ClientId   = local.account_id
    DomainName = local.domain_name
  }

  # Thresholds from the AWS "Recommended CloudWatch alarms" page unless noted in the README.
  simple_alarms = {
    cluster_status_red                   = { enabled = true, metric_name = "ClusterStatus.red", statistic = "Maximum", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "At least one primary shard and its replicas are unassigned. Check cluster health and free storage; automated snapshots stop while the cluster is red." }
    cluster_status_yellow                = { enabled = true, metric_name = "ClusterStatus.yellow", statistic = "Maximum", period = 60, evaluation_periods = 5, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "Replica shards are unassigned. Check node count against index replica settings, and disk and JVM pressure." }
    free_storage_space                   = { enabled = var.storage.ebs_enabled, metric_name = "FreeStorageSpace", statistic = "Minimum", period = 60, evaluation_periods = 1, comparison_operator = "LessThanOrEqualToThreshold", threshold = 20480, description = "A data node has 20 GiB (default) or less free storage. Delete old indexes or raise storage.volume_size; writes block when storage runs out." }
    index_writes_blocked                 = { enabled = true, metric_name = "ClusterIndexWritesBlocked", statistic = "Maximum", period = 300, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "The cluster is blocking writes. Check FreeStorageSpace, JVMMemoryPressure and CPU; free storage or scale the domain." }
    nodes_minimum                        = { enabled = true, metric_name = "Nodes", statistic = "Minimum", period = 86400, evaluation_periods = 1, comparison_operator = "LessThanThreshold", threshold = var.cluster.instance_count + (var.cluster.dedicated_master.enabled ? var.cluster.dedicated_master.count : 0) + (var.cluster.warm == null ? 0 : var.cluster.warm.count), description = "Fewer nodes than configured were in the cluster in the last day. Check the domain's health and any blue/green change in progress." }
    automated_snapshot_failure           = { enabled = true, metric_name = "AutomatedSnapshotFailure", statistic = "Maximum", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "An automated snapshot failed. Check cluster status (red blocks snapshots) and take a manual snapshot if needed." }
    cpu_utilization                      = { enabled = true, metric_name = "CPUUtilization", statistic = "Maximum", period = 900, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 80, description = "Data node CPU stayed at 80% or more for 45 minutes. Scale the instance type or count, or reduce load." }
    jvm_memory_pressure                  = { enabled = true, metric_name = "JVMMemoryPressure", statistic = "Maximum", period = 60, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 95, description = "Data node JVM memory pressure is 95% or more; out-of-memory errors are likely. Scale to larger instances or reduce shard count and query load." }
    old_gen_jvm_memory_pressure          = { enabled = true, metric_name = "OldGenJVMMemoryPressure", statistic = "Maximum", period = 60, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 80, description = "Data node old-generation heap is 80% or more full. Review heavy aggregations and field data usage, or scale the domain." }
    master_cpu_utilization               = { enabled = var.cluster.dedicated_master.enabled, metric_name = "MasterCPUUtilization", statistic = "Maximum", period = 900, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 50, description = "Dedicated master CPU stayed at 50% or more for 45 minutes. Use a larger dedicated master instance type." }
    master_jvm_memory_pressure           = { enabled = var.cluster.dedicated_master.enabled, metric_name = "MasterJVMMemoryPressure", statistic = "Maximum", period = 60, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 95, description = "Dedicated master JVM memory pressure is 95% or more. Use a larger dedicated master instance type or reduce shard count." }
    master_old_gen_jvm_memory_pressure   = { enabled = var.cluster.dedicated_master.enabled, metric_name = "MasterOldGenJVMMemoryPressure", statistic = "Maximum", period = 60, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 80, description = "Dedicated master old-generation heap is 80% or more full. Use a larger dedicated master instance type or reduce shard count." }
    kms_key_error                        = { enabled = true, metric_name = "KMSKeyError", statistic = "Maximum", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "The KMS key that encrypts the domain is disabled. Re-enable the key at once; the domain cannot read its data without it." }
    kms_key_inaccessible                 = { enabled = true, metric_name = "KMSKeyInaccessible", statistic = "Maximum", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "The KMS key is deleted or its grants were revoked. Restore access to the key at once; a deleted key makes the domain unrecoverable." }
    master_reachable_from_node           = { enabled = true, metric_name = "MasterReachableFromNode", statistic = "Maximum", period = 300, evaluation_periods = 1, comparison_operator = "LessThanThreshold", threshold = 1, description = "The master node is unreachable from a data node. Check master CPU and JVM pressure and the domain's health." }
    threadpool_write_queue               = { enabled = true, metric_name = "ThreadpoolWriteQueue", statistic = "Average", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 100, description = "The write thread pool queue is 100 or more on average. Reduce indexing rate or batch size, or scale the domain." }
    threadpool_search_queue              = { enabled = true, metric_name = "ThreadpoolSearchQueue", statistic = "Average", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 500, description = "The search thread pool queue is 500 or more on average. Reduce query load or scale the domain." }
    warm_cpu_utilization                 = { enabled = var.cluster.warm != null, metric_name = "WarmCPUUtilization", statistic = "Maximum", period = 900, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 80, description = "UltraWarm node CPU stayed at 80% or more for 45 minutes. Add warm nodes or reduce warm queries." }
    warm_jvm_memory_pressure             = { enabled = var.cluster.warm != null, metric_name = "WarmJVMMemoryPressure", statistic = "Maximum", period = 60, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 95, description = "UltraWarm node JVM memory pressure is 95% or more. Add warm nodes or use a larger warm type." }
    warm_old_gen_jvm_memory_pressure     = { enabled = var.cluster.warm != null, metric_name = "WarmOldGenJVMMemoryPressure", statistic = "Maximum", period = 60, evaluation_periods = 3, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 80, description = "UltraWarm old-generation heap is 80% or more full. Add warm nodes or use a larger warm type." }
    hot_to_warm_migration_failure_count  = { enabled = var.cluster.warm != null, metric_name = "HotToWarmMigrationFailureCount", statistic = "Maximum", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "A hot-to-warm index migration failed. Check the migration status API and warm storage, then retry the migration." }
    warm_to_cold_migration_failure_count = { enabled = try(var.cluster.warm.cold_storage_enabled, false), metric_name = "WarmToColdMigrationFailureCount", statistic = "Maximum", period = 60, evaluation_periods = 1, comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, description = "A warm-to-cold index migration failed. Check the migration status API, then retry the migration." }
  }

  math_alarms = {
    http_5xx_rate = {
      description = "10% (default) or more of requests returned HTTP 5xx in 5 minutes. Check cluster status, JVM pressure and thread pool rejections."
      threshold   = 10
      metric_queries = {
        m5xx = { metric_name = "5xx", namespace = "AWS/ES", stat = "Sum", period = 300, dimensions = local.alarm_dimensions }
        mreq = { metric_name = "OpenSearchRequests", namespace = "AWS/ES", stat = "Sum", period = 300, dimensions = local.alarm_dimensions }
        rate = { expression = "100 * m5xx / mreq", label = "5xx rate (%)", return_data = true }
      }
    }
    threadpool_search_rejected = {
      description = "Search requests were rejected because the search thread pool was full. Reduce query load or scale the domain."
      threshold   = 1
      metric_queries = {
        rejected = { metric_name = "ThreadpoolSearchRejected", namespace = "AWS/ES", stat = "Sum", period = 60, dimensions = local.alarm_dimensions }
        delta    = { expression = "DIFF(rejected)", label = "New search rejections", return_data = true }
      }
    }
    threadpool_write_rejected = {
      description = "Write requests were rejected because the write thread pool was full. Reduce indexing rate or scale the domain."
      threshold   = 1
      metric_queries = {
        rejected = { metric_name = "ThreadpoolWriteRejected", namespace = "AWS/ES", stat = "Sum", period = 60, dimensions = local.alarm_dimensions }
        delta    = { expression = "DIFF(rejected)", label = "New write rejections", return_data = true }
      }
    }
  }

  alarm_definitions = merge(
    {
      for key, alarm in local.simple_alarms : key => {
        enabled = alarm.enabled
        alarm = {
          description         = alarm.description
          comparison_operator = alarm.comparison_operator
          threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
          evaluation_periods  = alarm.evaluation_periods
          namespace           = "AWS/ES"
          metric_name         = alarm.metric_name
          dimensions          = local.alarm_dimensions
          statistic           = alarm.statistic
          period              = alarm.period
          treat_missing_data  = "notBreaching"
        }
      }
    },
    {
      for key, alarm in local.math_alarms : key => {
        enabled = true
        alarm = {
          description         = alarm.description
          comparison_operator = "GreaterThanOrEqualToThreshold"
          threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
          evaluation_periods  = 1
          treat_missing_data  = "notBreaching"
          metric_queries      = alarm.metric_queries
        }
      }
    },
  )

  alarms = {
    for key, definition in local.alarm_definitions : key => definition.alarm
    if var.alarms.create && definition.enabled && !contains(var.alarms.disabled, key)
  }
}
