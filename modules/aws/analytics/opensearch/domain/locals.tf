locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  domain_name   = coalesce(var.domain_name, local.rendered_name)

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
  domain_arn = "arn:${local.partition}:es:${local.region}:${local.account_id}:domain/${local.domain_name}"

  type_pattern     = "^((m7g|r7g|r7gd|m8g|r8g|r8gd|or1|or2)\\.medium|(c7g|m7g|r7g|r7gd|c8g|m8g|r8g|r8gd|or1|or2|om2|oi2|im4gn|i4i|i7i|i8g|i8ge|c7i|m7i|r7i)\\.(large|([0-9]+)?xlarge)|t3\\.(small|medium))\\.search$"
  own_disk_pattern = "^(i4i|i7i|i8g|i8ge|im4gn|oi2|r7gd|r8gd)\\."

  zone_count = var.public_access == null ? min(max(length(var.subnets), 1), max(floor(coalesce(var.data_nodes.count, 1)), 1)) : var.public_access.zones
  data_count = coalesce(var.data_nodes.count, local.zone_count)
  own_disks  = can(regex(local.own_disk_pattern, var.data_nodes.type))
  disk_min   = startswith(var.data_nodes.type, "o") ? 20 : 10
  disk_gib   = coalesce(var.data_nodes.disk_gib, local.disk_min)

  is_t3 = startswith(var.data_nodes.type, "t3.") || startswith(try(var.master_nodes.type, "none"), "t3.")

  coordinators_on = try(var.coordinator_nodes.enabled, false)

  node_count = local.data_count + try(var.master_nodes.count, 0) + try(var.warm_nodes.count, 0)

  log_types = {
    errors        = "ES_APPLICATION_LOGS"
    slow_searches = "SEARCH_SLOW_LOGS"
    slow_writes   = "INDEX_SLOW_LOGS"
    audit         = "AUDIT_LOGS"
  }

  logs = { for type in var.logs.types : type => local.log_types[type] if var.logs.create }

  every_action = ["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPatch", "es:ESHttpPost", "es:ESHttpPut"]
  search_paths = ["_search", "_msearch", "_count", "_mget", "*/_search", "*/_msearch", "*/_count", "*/_mget"]

  access_statements = {
    read = [
      { name = "Read", actions = ["es:ESHttpGet", "es:ESHttpHead"], resources = ["${local.domain_arn}/*"] },
      { name = "Search", actions = ["es:ESHttpPost"], resources = [for path in local.search_paths : "${local.domain_arn}/${path}"] },
      { name = "OtherDomains", actions = ["es:ESCrossClusterGet"], resources = [local.domain_arn] },
    ]
    write = [
      { name = "Write", actions = local.every_action, resources = ["${local.domain_arn}/*"] },
      { name = "OtherDomains", actions = ["es:ESCrossClusterGet"], resources = [local.domain_arn] },
    ]
  }

  login_without_iam = var.saml != null || var.jwt != null

  access_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [for statement in local.access_statements.write : {
        Sid       = trimsuffix("Admin${statement.name}", "Write")
        Effect    = "Allow"
        Principal = { AWS = [var.admin_role_arn] }
        Action    = statement.actions
        Resource  = statement.resources
      }],
      flatten([for label, client in var.clients : [for statement in local.access_statements[client.access] : {
        Sid       = "${statement.name}${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = sort(client.principal_arns) }
        Action    = statement.actions
        Resource  = statement.resources
      }]]),
      [for statement in local.access_statements.write : {
        Sid       = trimsuffix("LoginInsideOpenSearch${statement.name}", "Write")
        Effect    = "Allow"
        Principal = { AWS = ["*"] }
        Action    = statement.actions
        Resource  = statement.resources
      } if local.login_without_iam],
    )
  })

  access_policy_json = {
    for access, statements in local.access_statements : access => jsonencode({
      Version = "2012-10-17"
      Statement = [for statement in statements : {
        Sid      = statement.name
        Effect   = "Allow"
        Action   = statement.actions
        Resource = statement.resources
      }]
    })
  }

  remote_domains = {
    for label, connection in var.connections : label => {
      region     = split(":", connection.domain_arn)[3]
      account_id = split(":", connection.domain_arn)[4]
      name       = split("/", connection.domain_arn)[1]
    }
  }

  alert_types = {
    auto_tune     = ["Amazon OpenSearch Service Auto-Tune Notification"]
    cluster       = ["Amazon OpenSearch Service Cluster Status Notification"]
    domain        = ["Amazon OpenSearch Service Domain Update Notification", "Domain Error Notification"]
    software      = ["Amazon OpenSearch Service Software Update Notification"]
    vpc_endpoints = ["Amazon OpenSearch Service VPC Endpoint Notification"]
    warnings      = ["Amazon OpenSearch Service Notification"]
  }

  possible_alarms = {
    cluster_red     = { on = true, metric = "ClusterStatus.red", statistic = "Maximum", threshold = 1, period = 60, periods = 1, text = "Some data of ${local.domain_name} cannot be reached: a main shard has no server. Look for a full disk or a failed server, and restore the index from a snapshot when it does not come back." }
    cluster_yellow  = { on = local.data_count > 1, metric = "ClusterStatus.yellow", statistic = "Maximum", threshold = 1, period = 60, periods = 5, text = "Some copies of data of ${local.domain_name} have no server. Add data nodes, or lower the number of copies of the index." }
    writes_blocked  = { on = true, metric = "ClusterIndexWritesBlocked", statistic = "Maximum", threshold = 1, period = 300, periods = 1, text = "${local.domain_name} refuses writes, mostly because a disk is full. Delete old indexes or raise data_nodes.disk_gib." }
    snapshot_failed = { on = true, metric = "AutomatedSnapshotFailure", statistic = "Maximum", threshold = 1, period = 60, periods = 1, text = "AWS made no backup of ${local.domain_name} for 36 hours. Look at the state of the cluster first." }
    cpu             = { on = true, metric = "CPUUtilization", statistic = "Maximum", threshold = 80, period = 900, periods = 3, text = "The data nodes of ${local.domain_name} are busy all the time. Take bigger or more data_nodes, or look at slow searches." }
    memory          = { on = true, metric = "OldGenJVMMemoryPressure", statistic = "Maximum", threshold = 80, period = 60, periods = 3, text = "The data nodes of ${local.domain_name} run out of memory. Take a bigger type, or keep fewer shards." }
    search_queue    = { on = true, metric = "ThreadpoolSearchQueue", statistic = "Average", threshold = 500, period = 60, periods = 1, text = "Searches wait in ${local.domain_name}. Take more data_nodes, or look at slow searches." }
    write_queue     = { on = true, metric = "ThreadpoolWriteQueue", statistic = "Average", threshold = 100, period = 60, periods = 1, text = "Writes wait in ${local.domain_name}. Send bigger and fewer bulk requests, or take more data_nodes." }
    master_cpu      = { on = var.master_nodes != null, metric = "MasterCPUUtilization", statistic = "Maximum", threshold = 50, period = 900, periods = 3, text = "The master nodes of ${local.domain_name} are too small. Take a bigger master_nodes.type." }
    master_memory   = { on = var.master_nodes != null, metric = "MasterOldGenJVMMemoryPressure", statistic = "Maximum", threshold = 80, period = 60, periods = 3, text = "The master nodes of ${local.domain_name} run out of memory. Take a bigger master_nodes.type, or keep fewer shards." }
    coordinator_cpu = { on = local.coordinators_on, metric = "CoordinatorCPUUtilization", statistic = "Maximum", threshold = 80, period = 900, periods = 3, text = "The coordinator nodes of ${local.domain_name} are busy all the time. Take bigger or more coordinator_nodes." }
    warm_cpu        = { on = var.warm_nodes != null, metric = "WarmCPUUtilization", statistic = "Maximum", threshold = 80, period = 900, periods = 3, text = "The warm nodes of ${local.domain_name} are busy all the time. Take more warm_nodes, or keep data that is searched often on the data nodes." }
    key_disabled    = { on = var.encryption == "customer_key", metric = "KMSKeyError", statistic = "Maximum", threshold = 1, period = 60, periods = 1, text = "The key of ${local.domain_name} is disabled, and the domain stops soon. Turn the key on again at once." }
    key_lost        = { on = var.encryption == "customer_key", metric = "KMSKeyInaccessible", statistic = "Maximum", threshold = 1, period = 60, periods = 1, text = "The key of ${local.domain_name} is deleted or refuses OpenSearch. The data is lost if the key does not come back. Cancel its deletion at once." }
    disk_space      = { on = true, metric = "FreeStorageSpace", statistic = "Minimum", threshold = local.own_disks ? 20480 : local.disk_gib * 256, period = 60, periods = 1, text = "A disk of ${local.domain_name} is nearly full. Delete old indexes, raise data_nodes.disk_gib or take more data_nodes, before writes are refused." }
    node_missing    = { on = true, metric = "Nodes", statistic = "Minimum", threshold = local.node_count - 1, period = 3600, periods = 1, text = "A server of ${local.domain_name} was gone in the last hour. AWS replaces it by itself. Look if the cluster is green again." }
    server_errors   = { on = true, metric = null, statistic = null, threshold = 10, period = 300, periods = 3, text = "Many requests to ${local.domain_name} fail in OpenSearch (percent). Look at the load of the data nodes and at the log errors." }
  }

  falling_alarms = ["disk_space", "node_missing"]
  alarm_keys     = [for key, alarm in local.possible_alarms : key if alarm.on]
  dimensions     = { DomainName = local.domain_name, ClientId = local.account_id }

  alarms = {
    for key in local.alarm_keys : key => merge(
      {
        description         = local.possible_alarms[key].text
        evaluation_periods  = local.possible_alarms[key].periods
        datapoints_to_alarm = local.possible_alarms[key].periods
        comparison_operator = contains(local.falling_alarms, key) ? "LessThanOrEqualToThreshold" : "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, key, local.possible_alarms[key].threshold)
        treat_missing_data  = "notBreaching"
      },
      { for name, value in {
        namespace   = "AWS/ES"
        metric_name = local.possible_alarms[key].metric
        dimensions  = local.dimensions
        statistic   = local.possible_alarms[key].statistic
        period      = local.possible_alarms[key].period
      } : name => value if key != "server_errors" },
      { for name in ["metric_queries"] : name => {
        errors   = { namespace = "AWS/ES", metric_name = "5xx", stat = "Sum", period = 300, dimensions = local.dimensions }
        requests = { namespace = "AWS/ES", metric_name = "OpenSearchRequests", stat = "Sum", period = 300, dimensions = local.dimensions }
        percent  = { expression = "IF(requests > 0, 100 * errors / requests, 0)", label = "Failed requests in percent", return_data = true }
      } if key == "server_errors" },
    ) if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
