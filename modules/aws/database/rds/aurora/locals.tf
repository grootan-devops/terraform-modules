locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Aurora identifiers: 1 to 63 lowercase letters, digits and single hyphens. Longer names keep a
  # readable prefix (trailing hyphens dropped, so no double hyphen) and a 5-character hash.
  name_hash          = substr(md5(local.rendered_name), 0, 5)
  cluster_identifier = length(local.rendered_name) > 63 ? "${replace(substr(local.rendered_name, 0, 57), "/-+$/", "")}-${local.name_hash}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  is_serverless = var.capacity.instance_class == "db.serverless"
  is_mysql      = var.database.engine == "aurora-mysql"

  # Parameter group names allow letters, digits and hyphens only; aurora-mysql8.0 becomes aurora-mysql8-0.
  parameter_group_suffix = replace(data.aws_rds_engine_version.this.parameter_group_family, "/[^a-z0-9-]/", "-")
  parameter_group_name   = "${local.cluster_identifier}-${local.parameter_group_suffix}"

  # TLS enforcement is fixed. On aurora-postgresql only rds.force_ssl is set: ssl_min_protocol_version
  # waits for the sandbox run (spec O3).
  tls_parameters = local.is_mysql ? {
    require_secure_transport = { value = "ON", apply_method = "pending-reboot" }
    tls_version              = { value = var.access.tls_min_version == "TLSv1.3" ? "TLSv1.3" : "TLSv1.2,TLSv1.3", apply_method = "pending-reboot" }
    } : {
    "rds.force_ssl" = { value = "1", apply_method = "pending-reboot" }
  }

  parameters = merge(var.parameters, local.tls_parameters)

  log_exports = var.logging.exports != null ? var.logging.exports : toset(local.is_mysql ? ["error", "iam-db-auth-error"] : ["postgresql", "iam-db-auth-error"])

  log_group_names = { for type in local.log_exports : type => "/aws/rds/cluster/${local.cluster_identifier}/${type}" }

  monitoring_interval = var.monitoring.enhanced.enabled ? var.monitoring.enhanced.interval_seconds : 0
  monitoring_role_arn = var.monitoring.enhanced.enabled ? module.monitoring_role[0].arn : null

  # i1 is the writer (promotion tier 0); readers i2..iN follow round-robin over the sorted AZs.
  # The AZ applies at create only (ignore_changes on the instance), so a new subnet never moves one.
  availability_zones = sort(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone]))
  instance_keys      = [for index in range(var.ha.reader_count + 1) : "i${index + 1}"]
  instances = {
    for index, key in local.instance_keys : key => {
      identifier        = length("${local.rendered_name}-${key}") > 63 ? "${replace(substr(local.rendered_name, 0, 56 - length(key)), "/-+$/", "")}-${local.name_hash}-${key}" : "${local.rendered_name}-${key}"
      promotion_tier    = index == 0 ? 0 : var.ha.reader_promotion_tier
      availability_zone = local.availability_zones[index % length(local.availability_zones)]
    }
  }

  cluster_arn = "arn:${data.aws_partition.current.partition}:rds:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster:${local.cluster_identifier}"

  # Global database. create names the global cluster; existing joins the caller's.
  global_cluster_identifier = lookup({ create = "${local.rendered_name}-global", existing = var.global.identifier }, var.global.cluster, null)
  global_cluster_id         = var.global.cluster == "create" ? one(aws_rds_global_cluster.this[*].id) : var.global.identifier

  # Secondaries are keyed by Region. Cluster names must be unique across Regions, so each secondary
  # appends its Region; above 63 characters a prefix, the name hash and the Region are kept.
  secondaries = { for secondary in var.global.secondaries : secondary.region => secondary }

  secondary_identifiers = {
    for region in keys(local.secondaries) : region => (
      length("${local.rendered_name}-${region}") > 63
      ? "${replace(substr(local.rendered_name, 0, 56 - length(region)), "/-+$/", "")}-${local.name_hash}-${region}"
      : "${local.rendered_name}-${region}"
    )
  }

  secondary_deletion_protection = { for region, secondary in local.secondaries : region => coalesce(secondary.deletion_protection, var.protection.deletion_protection) }

  member_arns = merge(
    { (data.aws_region.current.region) = local.cluster_arn },
    { for region, identifier in local.secondary_identifiers : region => "arn:${data.aws_partition.current.partition}:rds:${region}:${data.aws_caller_identity.current.account_id}:cluster:${identifier}" },
  )

  secondary_subnets = merge([
    for region, secondary in local.secondaries : {
      for label, id in secondary.network.subnets : "${region}/${label}" => { region = region, id = id }
    }
  ]...)

  # Keyed by list position so unknown security group IDs still plan.
  secondary_security_groups = merge([
    for region, secondary in local.secondaries : {
      for index, id in secondary.network.security_group_ids : "${region}/${index}" => { region = region, index = index, id = id }
    }
  ]...)

  secondary_log_groups = merge([
    for region, identifier in local.secondary_identifiers : {
      for type in local.log_exports : "${region}/${type}" => { region = region, type = type, name = "/aws/rds/cluster/${identifier}/${type}" }
    }
  ]...)

  secondary_availability_zones = {
    for region in keys(local.secondaries) : region => sort(distinct([for key, subnet in data.aws_subnet.secondary : subnet.availability_zone if local.secondary_subnets[key].region == region]))
  }

  # i1 gets promotion tier 0 and is the first candidate after a switchover; all secondary instances
  # are readers until then.
  secondary_instances = merge([
    for region, secondary in local.secondaries : {
      for index in range(secondary.instance_count) : "${region}/i${index + 1}" => {
        region = region
        identifier = (
          length("${local.rendered_name}-${region}-i${index + 1}") > 63
          ? "${replace(substr(local.rendered_name, 0, 55 - length(region) - length("i${index + 1}")), "/-+$/", "")}-${local.name_hash}-${region}-i${index + 1}"
          : "${local.rendered_name}-${region}-i${index + 1}"
        )
        promotion_tier    = index == 0 ? 0 : var.ha.reader_promotion_tier
        availability_zone = local.secondary_availability_zones[region][index % length(local.secondary_availability_zones[region])]
      }
    }
  ]...)

  alarm_definitions = {
    cpu_utilization = {
      applies             = true
      metric_name         = "CPUUtilization"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 80
      dimensions          = { DBClusterIdentifier = local.cluster_identifier, Role = "WRITER" }
      description         = "Writer CPU of Aurora cluster ${local.cluster_identifier} is at or above the threshold (percent) for 15 minutes. Find the top SQL in Performance Insights, tune it or move reads to the reader endpoint, then raise capacity (capacity.instance_class or capacity.serverless.max_acu)."
    }
    freeable_memory = {
      applies             = true
      metric_name         = "FreeableMemory"
      statistic           = "Minimum"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 268435456
      dimensions          = { DBClusterIdentifier = local.cluster_identifier, Role = "WRITER" }
      description         = "Writer freeable memory of Aurora cluster ${local.cluster_identifier} is at or below the threshold (bytes) for 15 minutes. Check connection count and memory-heavy queries, lower per-connection memory parameters, or raise capacity."
    }
    replica_lag = {
      applies             = var.ha.reader_count >= 1
      metric_name         = "AuroraReplicaLagMaximum"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1000
      dimensions          = { DBClusterIdentifier = local.cluster_identifier }
      description         = "Aurora replica lag of cluster ${local.cluster_identifier} is at or above the threshold (milliseconds) for 15 minutes. Check write load on the writer and reader CPU; readers that lag serve stale reads and fail over slower. Give readers the writer's capacity."
    }
    acu_utilization = {
      applies             = local.is_serverless
      metric_name         = "ACUUtilization"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      dimensions          = { DBClusterIdentifier = local.cluster_identifier, Role = "WRITER" }
      description         = "Serverless v2 writer of Aurora cluster ${local.cluster_identifier} runs at or above the threshold (percent of capacity.serverless.max_acu) for 15 minutes. Raise capacity.serverless.max_acu or reduce load."
    }
    volume_bytes_left = {
      applies             = local.is_mysql
      metric_name         = "AuroraVolumeBytesLeftTotal"
      statistic           = "Minimum"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 107374182400
      dimensions          = { DBClusterIdentifier = local.cluster_identifier }
      description         = "Aurora MySQL cluster ${local.cluster_identifier} has at or below the threshold (bytes) of volume space left. Drop or archive unused data and check for long-running transactions holding undo; the volume cannot grow past its limit."
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/RDS"
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      dimensions          = alarm.dimensions
      period              = 300
      evaluation_periods  = 3
      treat_missing_data  = "notBreaching"
    } if alarm.applies && !contains(var.alarms.disabled, key)
  }

  # Consumer policy: the caller attaches it to its own roles. Each entry is included only when it
  # has something to grant.
  consumer_statements = [
    for statement in [
      {
        include = var.master_user.manage_password
        value = {
          Sid      = "ReadMasterUserSecret"
          Effect   = "Allow"
          Action   = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
          Resource = var.master_user.manage_password ? one(aws_rds_cluster.this.master_user_secret[*].secret_arn) : null
        }
      },
      {
        include = var.master_user.manage_password
        value = {
          Sid      = "DecryptMasterUserSecret"
          Effect   = "Allow"
          Action   = "kms:Decrypt"
          Resource = var.kms_key_arn
          Condition = {
            StringEquals = {
              "kms:ViaService" = "secretsmanager.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"
            }
          }
        }
      },
      {
        include = length(var.access.iam_db_users) > 0
        value = {
          Sid    = "ConnectAsIamDatabaseUsers"
          Effect = "Allow"
          Action = "rds-db:connect"
          Resource = concat(
            [for user in sort(var.access.iam_db_users) : "arn:${data.aws_partition.current.partition}:rds-db:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:dbuser:${aws_rds_cluster.this.cluster_resource_id}/${user}"],
            flatten([
              for region, cluster in aws_rds_cluster.secondary : [
                for user in sort(var.access.iam_db_users) : "arn:${data.aws_partition.current.partition}:rds-db:${region}:${data.aws_caller_identity.current.account_id}:dbuser:${cluster.cluster_resource_id}/${user}"
              ]
            ]),
          )
        }
      },
    ] : statement.value if statement.include
  ]

  consumer_policy_json = length(local.consumer_statements) == 0 ? null : jsonencode({
    Version   = "2012-10-17"
    Statement = local.consumer_statements
  })
}
