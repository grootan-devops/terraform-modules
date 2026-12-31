locals {
  rendered_name  = "${var.application}-${var.environment}-${var.name}"
  warehouse_name = coalesce(var.warehouse_name, local.rendered_name)

  is_cluster = var.type == "cluster"

  serverless = var.serverless != null ? var.serverless : { base_capacity = null, max_capacity = 32, price_performance = null, custom_domain = null }

  smallest_base_capacity_regions = ["ap-northeast-1", "ap-south-1", "ap-southeast-1", "ap-southeast-2", "eu-north-1", "eu-west-1", "us-east-1", "us-east-2", "us-west-1", "us-west-2"]
  base_capacity                  = coalesce(local.serverless.base_capacity, contains(local.smallest_base_capacity_regions, local.region) ? 4 : 8)

  cluster = var.cluster != null ? var.cluster : {
    node_type             = "rg.large"
    nodes                 = 1
    multi_az              = false
    change_zone           = true
    schedules             = {}
    schedule_role         = { managed_policy_arns = [], permissions_boundary_arn = null }
    endpoint_accounts     = {}
    maintenance_window    = null
    backup_retention_days = 7
    manual_snapshot_days  = -1
    backup_schedule       = []
    backup_copy           = null
    final_snapshot        = true
    restore               = null
  }

  zones_needed = (local.is_cluster ? local.cluster.multi_az : var.vpc_routing) ? 3 : 2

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
  glue_arn   = "arn:${local.partition}:glue:${local.region}:${local.account_id}"

  password  = one(ephemeral.aws_secretsmanager_secret_version.master[*].secret_string)
  log_types = var.logs.create ? var.logs.types : toset([])
  zones     = distinct(data.aws_subnet.this[*].availability_zone)

  database_sources = concat(var.allowed_sources.arns, [for integration in values(var.integrations) : integration.source_arn if !strcontains(integration.source_arn, ":s3:::")])
  all_sources      = concat(var.allowed_sources.arns, [for integration in values(var.integrations) : integration.source_arn])

  own_role_arn     = one(module.data_role[*].arn)
  all_role_arns    = concat(local.own_role_arn[*], var.role_arns)
  default_role_arn = var.data_access != null || length(var.role_arns) > 0 ? local.all_role_arns[0] : null

  long_endpoint_names = { for label in keys(var.endpoints) : label => "${local.warehouse_name}-${label}" }
  endpoint_names      = { for label, name in local.long_endpoint_names : label => length(name) <= 30 ? name : "${trimsuffix(substr(name, 0, 23), "-")}-${substr(md5(name), 0, 6)}" }

  node_ranges = {
    "rg.large"     = [1, 16]
    "rg.xlarge"    = [2, 32]
    "rg.4xlarge"   = [2, 64]
    "rg.12xlarge"  = [2, 128]
    "ra3.large"    = [1, 16]
    "ra3.xlplus"   = [1, 32]
    "ra3.4xlarge"  = [2, 64]
    "ra3.16xlarge" = [2, 128]
  }

  fixed_parameters = {
    enable_case_sensitive_identifier = tostring(var.case_sensitive)
    enable_user_activity_logging     = "true"
    require_ssl                      = "true"
    use_fips_ssl                     = tostring(var.fips)
  }

  serverless_parameters = merge(
    { auto_mv = "true", datestyle = "ISO, MDY", query_group = "default", search_path = "$user, public" },
    var.parameters,
    local.fixed_parameters,
    { max_query_execution_time = tostring(var.max_query_seconds) },
  )

  cluster_parameters = merge(var.parameters, local.fixed_parameters, { statement_timeout = tostring(var.max_query_seconds * 1000) })

  serverless_usage_types = {
    compute              = { api = "serverless-compute", dimension = "SERVERLESS_COMPUTE" }
    cross_region_sharing = { api = "cross-region-datasharing", dimension = "CROSS_REGION_DATASHARING" }
  }

  cluster_usage_types = {
    concurrency_scaling  = { api = "concurrency-scaling", dimension = "CONCURRENCY_SCALING" }
    cross_region_sharing = { api = "cross-region-datasharing", dimension = "CROSS_REGION_DATASHARING" }
    spectrum             = { api = "spectrum", dimension = "SPECTRUM" }
  }

  usage_types = local.is_cluster ? tomap(local.cluster_usage_types) : tomap(local.serverless_usage_types)

  usage_actions   = { log = "log", metric = "emit-metric", stop = local.is_cluster ? "disable" : "deactivate" }
  usage_limit_ids = merge({ for label, limit in aws_redshiftserverless_usage_limit.this : label => limit.id }, { for label, limit in aws_redshift_usage_limit.this : label => limit.id })

  warehouse = local.is_cluster ? {
    arn           = one(aws_redshift_cluster.this[*].arn)
    namespace_arn = one(aws_redshift_cluster.this[*].cluster_namespace_arn)
    namespace_id  = one([for cluster in aws_redshift_cluster.this : element(split(":", cluster.cluster_namespace_arn), 6)])
    backup_arn    = one(aws_redshift_cluster.this[*].arn)
    id            = one(aws_redshift_cluster.this[*].cluster_identifier)
    endpoint      = one(aws_redshift_cluster.this[*].dns_name)
    database_name = one(aws_redshift_cluster.this[*].database_name)
    } : {
    arn           = one(aws_redshiftserverless_workgroup.this[*].arn)
    namespace_arn = one(aws_redshiftserverless_namespace.this[*].arn)
    namespace_id  = one(aws_redshiftserverless_namespace.this[*].namespace_id)
    backup_arn    = one(aws_redshiftserverless_namespace.this[*].arn)
    id            = one(aws_redshiftserverless_workgroup.this[*].workgroup_name)
    endpoint      = one(flatten(aws_redshiftserverless_workgroup.this[*].endpoint[*].address))
    database_name = one(aws_redshiftserverless_namespace.this[*].db_name)
  }

  workgroup_dimensions = { Workgroup = local.warehouse_name }
  cluster_dimensions   = { ClusterIdentifier = local.warehouse_name }

  alarm_catalog = merge(
    { for key, alarm in {
      capacity         = { metric = "ComputeCapacity", statistic = "Average", dimensions = local.workgroup_dimensions, default = local.serverless.max_capacity, periods = 1, below = false, text = "units of compute were in use on average in 30 minutes, the most that serverless.max_capacity allows. Queries wait or get slow. Look for heavy queries, or raise serverless.max_capacity." }
      compute_seconds  = { metric = "ComputeSeconds", statistic = "Maximum", dimensions = local.workgroup_dimensions, default = null, periods = 1, below = false, text = "unit-seconds were used in 30 minutes, and you pay for them. Look for heavy or too many queries." }
      connections      = { metric = "DatabaseConnections", statistic = "Maximum", dimensions = local.workgroup_dimensions, default = 1600, periods = 3, below = false, text = "connections are open. AWS allows 2000. Close them in the app, or use the Data API." }
      queries_failed   = { metric = "QueriesFailed", statistic = "Sum", dimensions = null, default = null, periods = 1, below = false, text = "queries failed in 5 minutes. Look at SYS_QUERY_HISTORY for the errors." }
      queries_queued   = { metric = "QueriesQueued", statistic = "Maximum", dimensions = null, default = null, periods = 3, below = false, text = "queries of one type wait. Look for heavy queries, or raise serverless.max_capacity." }
      stored_megabytes = { metric = "DataStorage", statistic = "Maximum", dimensions = { Namespace = local.warehouse_name }, default = null, periods = 1, below = false, text = "megabytes are stored, more than you expect. Delete old data, or raise the threshold." }
    } : key => alarm if !local.is_cluster },
    { for key, alarm in {
      commit_queue = { metric = "CommitQueueLength", statistic = "Maximum", dimensions = local.cluster_dimensions, default = null, periods = 3, below = false, text = "transactions wait to be saved. Load data in fewer and bigger steps." }
      connections  = { metric = "DatabaseConnections", statistic = "Maximum", dimensions = local.cluster_dimensions, default = 1600, periods = 3, below = false, text = "connections are open. AWS allows 2000. Close them in the app, or use the Data API." }
      cpu          = { metric = "CPUUtilization", statistic = "Average", dimensions = local.cluster_dimensions, default = 80, periods = 3, below = false, text = "percent CPU. Look for heavy queries, or take more or bigger nodes." }
      disk         = { metric = "PercentageDiskSpaceUsed", statistic = "Maximum", dimensions = local.cluster_dimensions, default = 80, periods = 3, below = false, text = "percent of the storage is used. Delete old data and run VACUUM, or take more nodes." }
      unhealthy    = { metric = "HealthStatus", statistic = "Minimum", dimensions = local.cluster_dimensions, default = 1, periods = 3, below = true, text = "means that the cluster does not answer. Look at its events, and restart it if it does not come back." }
    } : key => alarm if local.is_cluster },
    { for label, limit in var.usage_limits : "usage_${label}" => {
      metric    = "UsageLimitConsumed"
      statistic = "Maximum"
      dimensions = merge(
        { UsageLimitId = lookup(local.usage_limit_ids, label, "") },
        local.is_cluster ? local.cluster_dimensions : local.workgroup_dimensions,
        { (local.is_cluster ? "FeatureType" : "UsageType") = try(local.usage_types[limit.type].dimension, "") },
      )
      default = limit.amount * 0.8
      periods = 1
      below   = false
      text    = "of the ${limit.amount} of usage_limits.${label} are used. ${limit.action == "stop" ? "At the limit AWS refuses more." : "Look at what runs."}"
    } },
  )

  thresholds = merge({ for key, alarm in local.alarm_catalog : key => alarm.default if alarm.default != null }, var.alarms.thresholds)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = "Redshift ${var.type} ${local.warehouse_name}: ${alarm.below ? "less than" : "at least"} ${local.thresholds[key]} ${alarm.text}"
      namespace           = alarm.dimensions == null ? null : local.is_cluster ? "AWS/Redshift" : "AWS/Redshift-Serverless"
      metric_name         = alarm.dimensions == null ? null : alarm.metric
      dimensions          = alarm.dimensions == null ? {} : { for name, value in alarm.dimensions : name => value }
      statistic           = alarm.dimensions == null ? null : alarm.statistic
      period              = alarm.dimensions == null ? null : 300
      comparison_operator = alarm.below ? "LessThanThreshold" : "GreaterThanOrEqualToThreshold"
      threshold           = local.thresholds[key]
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.periods
      treat_missing_data  = "notBreaching"

      metric_queries = { for name in ["query"] : name => {
        expression  = "SELECT ${alarm.statistic == "Sum" ? "SUM" : "MAX"}(${alarm.metric}) FROM SCHEMA(\"AWS/Redshift-Serverless\", QueryType, Workgroup) WHERE Workgroup = '${local.warehouse_name}'"
        period      = 300
        return_data = true
      } if alarm.dimensions == null }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && contains(keys(local.thresholds), key)
  }

  client_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "Login"
        Effect   = "Allow"
        Action   = local.is_cluster ? ["redshift:GetClusterCredentialsWithIAM"] : ["redshift-serverless:GetCredentials", "redshift-serverless:GetWorkgroup"]
        Resource = [local.is_cluster ? "${replace(local.warehouse.arn, ":cluster:", ":dbname:")}/*" : local.warehouse.arn]
      },
      {
        Sid      = "RunSql"
        Effect   = "Allow"
        Action   = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"]
        Resource = [local.warehouse.arn]
      },
      {
        Sid       = "ReadOwnResults"
        Effect    = "Allow"
        Action    = ["redshift-data:CancelStatement", "redshift-data:DescribeStatement", "redshift-data:GetStatementResult", "redshift-data:ListStatements"]
        Resource  = ["*"]
        Condition = { StringEquals = { "redshift-data:statement-owner-iam-userid" = "$${aws:userid}" } }
      },
    ]
  })
}
