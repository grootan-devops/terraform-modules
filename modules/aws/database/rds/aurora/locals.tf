locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  cluster_name  = coalesce(var.cluster_name, local.rendered_name)
  region        = data.aws_region.current.region
  is_mysql      = var.engine == "aurora-mysql"
  joins         = var.global == null ? false : !var.global.create
  key_arn       = one(data.aws_kms_key.this[*].arn)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  major_version = local.is_mysql ? substr(var.engine_version, 0, 3) : split(".", var.engine_version)[0]
  family        = "${var.engine}${local.major_version}"

  instances          = var.instances == null ? { for label in ["a", "b"] : label => { instance_class = null, promotion_tier = 1, availability_zone = null } } : var.instances
  instance_classes   = { for label, instance in local.instances : label => coalesce(instance.instance_class, var.instance_class) }
  has_serverless     = contains(values(local.instance_classes), "db.serverless")
  serverless         = var.serverless == null ? { min_capacity = 0, max_capacity = 4, pause_after_seconds = null } : var.serverless
  pause_after        = local.serverless.min_capacity == 0 ? coalesce(local.serverless.pause_after_seconds, 300) : null
  instance_names     = { for label in keys(local.instances) : label => "${local.cluster_name}-${label}" }
  global_name        = "${local.cluster_name}-global"
  cluster_is_there   = contains(flatten(data.aws_rds_clusters.existing[*].cluster_identifiers), local.cluster_name)
  password           = one(ephemeral.aws_secretsmanager_secret_version.master[*].secret_string)
  monitoring_seconds = coalesce(var.enhanced_monitoring.interval_seconds, var.limitless == null ? 0 : 60)
  monitoring_on      = local.monitoring_seconds > 0
  monitoring_role    = !local.monitoring_on ? null : var.role == null ? module.role[0].arn : var.role.arn
  proxy_iam_users    = try(var.proxy.iam_users, null) == null ? var.iam_users : var.proxy.iam_users
  log_types          = !coalesce(var.logs.create, var.limitless != null) ? toset([]) : var.logs.types == null ? toset([local.is_mysql ? "error" : "postgresql"]) : var.logs.types
  log_groups = merge(
    { for type in local.log_types : type => "/aws/rds/cluster/${local.cluster_name}/${type}" },
    { for type in ["shards"] : type => "/aws/rds/cluster/${local.cluster_name}/${local.cluster_name}/postgresql" if var.limitless != null },
  )
  not_with_limitless = [
    for input, is_set in {
      activity_stream                            = var.activity_stream != null
      "associated_roles other than s3"           = length([for feature in keys(var.associated_roles) : feature if !startswith(feature, "s3")]) > 0
      data_api                                   = var.data_api
      endpoints                                  = length(var.endpoints) > 0
      "enhanced_monitoring.interval_seconds = 0" = var.enhanced_monitoring.interval_seconds == null ? false : var.enhanced_monitoring.interval_seconds == 0
      global                                     = var.global != null
      "insights = off"                           = var.insights == "off"
      instance_class                             = var.instance_class != "db.serverless"
      instances                                  = var.instances != null
      integrations                               = length(var.integrations) > 0
      "io_optimized = false"                     = var.io_optimized == null ? false : !var.io_optimized
      "logs.create = false"                      = var.logs.create == null ? false : !var.logs.create
      "logs.types without postgresql"            = var.logs.types == null ? false : !contains(var.logs.types, "postgresql")
      proxy                                      = var.proxy != null
      reader_auto_scaling                        = var.reader_auto_scaling != null
      restore                                    = var.restore != null
      serverless                                 = var.serverless != null
      "updates.allow_major"                      = var.updates.allow_major
    } : input if is_set && var.limitless != null
  ]
}

locals {
  tls_parameters = local.is_mysql ? { require_secure_transport = "ON" } : { "rds.force_ssl" = "1" }

  integration_parameters = {
    aurora-mysql = {
      aurora_enhanced_binlog      = "1"
      binlog_backup               = "0"
      binlog_format               = "ROW"
      binlog_replication_globaldb = "0"
      binlog_row_image            = "full"
      binlog_row_metadata         = "full"
    }
    aurora-postgresql = {
      "aurora.enhanced_logical_replication" = "1"
      "aurora.logical_replication_backup"   = "0"
      "aurora.logical_replication_globaldb" = "0"
      "rds.logical_replication"             = "1"
    }
  }

  parameters = merge(
    { for type, name in { audit = "server_audit_logging", general = "general_log", slowquery = "slow_query_log" } : name => "1" if contains(local.log_types, type) },
    { for name in ["server_audit_events"] : name => "CONNECT,QUERY_DCL" if contains(local.log_types, "audit") },
    var.parameters,
    local.tls_parameters,
    { for name, value in local.integration_parameters[var.engine] : name => value if length(var.integrations) > 0 },
  )

  parameters_without_restart = [
    "idle_in_transaction_session_timeout", "lock_timeout", "log_autovacuum_min_duration", "log_connections", "log_disconnections", "log_lock_waits",
    "log_min_duration_statement", "log_statement", "log_temp_files", "random_page_cost", "ssl_min_protocol_version", "statement_timeout", "timezone", "work_mem",
    "general_log", "innodb_lock_wait_timeout", "innodb_print_all_deadlocks", "interactive_timeout", "long_query_time", "max_allowed_packet",
    "require_secure_transport", "server_audit_events", "server_audit_excl_users", "server_audit_incl_users", "server_audit_logging", "slow_query_log", "wait_timeout",
  ]
}

locals {
  connect_policy = {
    Version = "2012-10-17"
    Statement = [{
      Sid      = "LogInWithIam"
      Effect   = "Allow"
      Action   = "rds-db:connect"
      Resource = [for user in sort(var.iam_users) : "arn:${data.aws_partition.current.partition}:rds-db:${local.region}:${data.aws_caller_identity.current.account_id}:dbuser:${aws_rds_cluster.this.cluster_resource_id}/${user}"]
    }]
  }

  event_categories = {
    availability         = ["availability"]
    configuration_change = ["configuration change"]
    deletion             = ["deletion"]
    failover             = ["failover", "global failover"]
    failure              = ["failure"]
    low_storage          = ["low storage"]
    maintenance          = ["maintenance", "security patching"]
    recovery             = ["recovery"]
  }
}

locals {
  metric_alarms = {
    capacity = {
      metric  = var.limitless == null ? "ACUUtilization" : "DBShardGroupACUUtilization"
      default = local.has_serverless ? 90 : null
      text    = "percent of max_capacity is in use. Raise max_capacity, or look for slow queries in Database Insights."
    }
    connections = {
      metric  = "DatabaseConnections"
      default = null
      text    = "connections to one instance. Look for an app that opens a new connection for each request, or use database/rds/proxy."
    }
    cpu = {
      metric  = "CPUUtilization"
      default = 80
      text    = "percent CPU on the busiest instance. Look for slow queries in Database Insights, move reads to the reader endpoint, or take a larger instance_class."
    }
    deadlocks = {
      metric  = "Deadlocks"
      default = null
      text    = "deadlocks each second. Look at the database log for the queries that block each other."
    }
    local_storage = {
      metric  = "FreeLocalStorage"
      less    = true
      default = null
      text    = "bytes are free for temporary files on one instance. Look for large sorts and long queries, or take a larger instance_class."
    }
    memory = {
      metric  = "FreeableMemory"
      less    = true
      default = 268435456
      text    = "bytes of memory are free on one instance. Look at connections and large queries, or take a larger instance_class or max_capacity."
    }
    reader_lag = {
      metric  = "AuroraReplicaLagMaximum"
      default = (var.limitless == null ? length(local.instances) > 1 : var.limitless.standby_copies > 0) ? 1000 : null
      text    = "milliseconds behind: a reader shows old data. Look at the load of the writer and the size of the reader."
    }
    transaction_ids = {
      metric  = "MaximumUsedTransactionIDs"
      default = local.is_mysql ? null : 1000000000
      text    = "transaction IDs without a vacuum. Near 2.1 billion the database stops writes. Look for long transactions and for tables that autovacuum does not finish."
    }
    volume_space = {
      metric  = "AuroraVolumeBytesLeftTotal"
      less    = true
      default = local.is_mysql ? 1099511627776 : null
      text    = "bytes are left until the largest size of an Aurora volume. Delete or move old data."
    }
  }

  thresholds = merge(
    { for key, alarm in local.metric_alarms : key => alarm.default if alarm.default != null },
    { for key in ["global_lag"] : key => 5000 if var.global != null },
    var.alarms.thresholds,
  )

  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = merge(
    {
      for key, alarm in local.metric_alarms : key => {
        description         = "Aurora cluster ${local.cluster_name}: ${lookup(alarm, "less", false) ? "less" : "more"} than ${local.thresholds[key]} ${alarm.text}"
        comparison_operator = lookup(alarm, "less", false) ? "LessThanThreshold" : "GreaterThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = "AWS/RDS"
        metric_name         = alarm.metric
        dimensions          = { (var.limitless == null ? "DBClusterIdentifier" : "DBShardGroupIdentifier") = local.cluster_name }
        statistic           = lookup(alarm, "less", false) ? "Minimum" : "Maximum"
        period              = 300
        evaluation_periods  = 3
        datapoints_to_alarm = 3
        treat_missing_data  = "notBreaching"
        metric_queries      = {}
      } if contains(local.alarm_keys, key)
    },
    {
      for key in ["global_lag"] : key => {
        description         = "Aurora cluster ${local.cluster_name}: more than ${local.thresholds[key]} milliseconds behind the primary Region. A failover would lose this much data. Look at the write load of the primary and the size of this cluster."
        comparison_operator = "GreaterThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = null
        metric_name         = null
        dimensions          = {}
        statistic           = null
        period              = null
        evaluation_periods  = 3
        datapoints_to_alarm = 3
        treat_missing_data  = "notBreaching"

        metric_queries = {
          lag = {
            expression  = "SELECT MAX(AuroraGlobalDBRPOLag) FROM \"AWS/RDS\" WHERE DBClusterIdentifier = '${local.cluster_name}'"
            label       = "Milliseconds behind the primary Region"
            return_data = true
            period      = 300
          }
        }
      } if contains(local.alarm_keys, key)
    },
  )
}
