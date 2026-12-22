locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Cluster endpoint. The provider exports no endpoint attribute; AWS documents the form
  # <cluster identifier>.dsql.<region>.on.aws.
  endpoint = "${aws_dsql_cluster.this.identifier}.dsql.${data.aws_region.current.region}.on.aws"

  # storage/backup inputs: one daily rule, an optional copy, and one selection of this cluster by
  # ARN. AWS assigns the identifier, so the ARN is known after the cluster is created.
  backup_vault = {
    create = var.backup.vault == "create"
    arn    = var.backup.vault_arn
  }

  backup_rules = {
    daily = {
      schedule  = var.backup.schedule
      lifecycle = { delete_after = var.backup.retention_days }
      copy_actions = {
        for arn in compact([var.backup.copy_to_vault_arn]) : "copy" => {
          destination_vault_arn = arn
          lifecycle             = { delete_after = var.backup.retention_days }
        }
      }
    }
  }

  backup_selections = {
    dsql = { resources = [aws_dsql_cluster.this.arn] }
  }

  # Cluster resource policy. Resource is "*": in a cluster policy "*" means the cluster that holds
  # the policy, and AWS rejects a restore whose policy names a specific cluster ARN. The deny covers
  # only the connect actions, so management of the cluster and its policy is never restricted.
  # With allowed_vpc_ids, StringNotEquals also denies requests without aws:SourceVpc (public).
  policy = length(var.access.allowed_vpc_ids) == 0 ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyConnectOutsideVpc"
      Effect    = "Deny"
      Principal = { AWS = "*" }
      Action    = ["dsql:DbConnect", "dsql:DbConnectAdmin"]
      Resource  = "*"
      Condition = { Null = { "aws:SourceVpc" = "true" } }
    }]
    }) : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyConnectOutsideAllowedVpcs"
      Effect    = "Deny"
      Principal = { AWS = "*" }
      Action    = ["dsql:DbConnect", "dsql:DbConnectAdmin"]
      Resource  = "*"
      Condition = { StringNotEquals = { "aws:SourceVpc" = sort(tolist(var.access.allowed_vpc_ids)) } }
    }]
  })

  # Alarms. Default thresholds are owner choices, not AWS values; alarms.thresholds overrides by key.
  alarm_defaults = {
    occ_conflicts = {
      metric_name         = "OccConflicts"
      statistic           = "Sum"
      period              = 300
      comparison_operator = "GreaterThanThreshold"
      threshold           = 100
      description         = "Optimistic concurrency conflicts on Aurora DSQL cluster ${local.rendered_name} are above the threshold in 5 minutes. Check that clients retry on SQLSTATE 40001, shorten transactions and spread writes that hit the same keys."
    }
    query_timeouts = {
      metric_name         = "QueryTimeouts"
      statistic           = "Sum"
      period              = 300
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      description         = "Queries on Aurora DSQL cluster ${local.rendered_name} hit the transaction time limit. Find the slow statements, add indexes or split large transactions into smaller batches."
    }
    total_dpu = {
      metric_name         = "TotalDPU"
      statistic           = "Sum"
      period              = 3600
      comparison_operator = "GreaterThanThreshold"
      threshold           = 13699
      description         = "Distributed processing units used by Aurora DSQL cluster ${local.rendered_name} in one hour are above the threshold (cost). Check ReadDPU, WriteDPU and ComputeDPU for the workload that grew and confirm it is expected."
    }
    connection_count = {
      metric_name         = "ClusterConnectionCount"
      statistic           = "Maximum"
      period              = 300
      comparison_operator = "GreaterThanThreshold"
      threshold           = 8000
      description         = "Open connections to Aurora DSQL cluster ${local.rendered_name} are near the per-cluster connection quota. Check clients for connection leaks, use pooling, or request a quota increase."
    }
  }

  # Empty when alarms are off, so the alarm module call creates nothing.
  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_defaults : key => {
      description         = alarm.description
      namespace           = "AWS/AuroraDSQL"
      metric_name         = alarm.metric_name
      dimensions          = { ClusterId = aws_dsql_cluster.this.identifier }
      statistic           = alarm.statistic
      period              = alarm.period
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    }
    if !contains(var.alarms.disabled, key)
  } : {}
}
