locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  proxy_name    = coalesce(var.proxy_name, local.rendered_name)
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  role_arn      = var.role == null ? module.role[0].arn : var.role.arn
  resource_id   = element(split(":", aws_db_proxy.this.arn), 6)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  engine = {
    mariadb   = { family = "MYSQL", port = 3306, password_type = "MYSQL_NATIVE_PASSWORD" }
    mysql     = { family = "MYSQL", port = 3306, password_type = "MYSQL_CACHING_SHA2_PASSWORD" }
    postgres  = { family = "POSTGRESQL", port = 5432, password_type = "POSTGRES_SCRAM_SHA_256" }
    sqlserver = { family = "SQLSERVER", port = 1433, password_type = "SQL_SERVER_AUTHENTICATION" }
  }[startswith(var.engine, "sqlserver") ? "sqlserver" : replace(trimprefix(var.engine, "aurora-"), "postgresql", "postgres")]

  max_connections_percent = coalesce(var.pool.max_connections_percent, local.engine.family == "SQLSERVER" ? 10 : 100)

  user_arn_prefix = "arn:${local.partition}:rds-db:${local.region}:${data.aws_caller_identity.current.account_id}:dbuser:"
  secret_key_arns = distinct([for secret in values(var.secrets) : secret.kms_key_arn if secret.kms_key_arn != null])

  role_statements = concat(
    [for arns in [[for secret in values(var.secrets) : secret.arn]] : {
      Sid      = "ReadSecrets"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = arns
    } if length(var.secrets) > 0],
    [for arns in [local.secret_key_arns] : {
      Sid       = "DecryptSecrets"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = arns
      Condition = { StringEquals = { "kms:ViaService" = "secretsmanager.${local.region}.${data.aws_partition.current.dns_suffix}" } }
    } if length([for secret in values(var.secrets) : true if secret.kms_key_arn != null]) > 0],
    [for users in [sort(var.iam_users)] : {
      Sid      = "LogInWithIam"
      Effect   = "Allow"
      Action   = ["rds-db:connect"]
      Resource = [for user in users : "${local.user_arn_prefix}${var.target.resource_id}/${user}"]
    } if length(var.iam_users) > 0 && var.role == null],
  )

  connect_users = setunion(var.iam_users, [for user, secret in var.secrets : user if secret.iam_login])

  event_ids = {
    changed        = ["RDS-EVENT-0204", "RDS-EVENT-0207", "RDS-EVENT-0213"]
    deleted        = ["RDS-EVENT-0205", "RDS-EVENT-0208"]
    no_addresses   = ["RDS-EVENT-0243"]
    target_removed = ["RDS-EVENT-0214", "RDS-EVENT-0215"]
    throttled      = ["RDS-EVENT-0275"]
  }

  metric_alarms = {
    availability = {
      metric    = "AvailabilityPercentage"
      statistic = "Average"
      operator  = "LessThanThreshold"
      default   = 99
      query     = "SELECT AVG(AvailabilityPercentage) FROM SCHEMA(\"AWS/RDS\", ProxyName, TargetGroup, TargetRole) WHERE ProxyName = '${local.proxy_name}' AND TargetRole != 'READ_ONLY' AND TargetRole != 'READONLY'"
      text      = "percent of the time the proxy could reach the database for writes. Look at the database, the security groups and aws rds describe-db-proxy-targets."
    }
    borrow_latency = {
      metric    = "DatabaseConnectionsBorrowLatency"
      statistic = "Average"
      default   = null
      scale     = 1000
      text      = "milliseconds until a query gets a database connection. Raise pool.max_connections_percent, use a larger database, or look for pinned sessions."
    }
    client_connections = {
      metric    = "ClientConnections"
      statistic = "Sum"
      default   = null
      text      = "clients are connected to the proxy. Look for an app that opens connections and never closes them."
    }
    connect_failures = {
      metric    = "DatabaseConnectionsSetupFailed"
      statistic = "Sum"
      default   = 0
      period    = 300
      periods   = 2
      text      = "times in 5 minutes the proxy could not log in to the database. Compare the secrets with the database users, and look at the role and the free addresses in the subnets."
    }
    login_failures = {
      metric    = "ClientConnectionsSetupFailedAuth"
      statistic = "Sum"
      default   = 10
      period    = 300
      periods   = 2
      text      = "logins of clients failed in 5 minutes. Look at the role of the app, the token or password, and TLS."
    }
  }

  ratio_alarms = {
    connections = {
      metric  = "DatabaseConnections"
      default = 90
      text    = "percent of the allowed database connections are open. Raise pool.max_connections_percent, use a larger database, or look for pinned sessions."
    }
    pinned = {
      metric  = "DatabaseConnectionsCurrentlySessionPinned"
      default = null
      text    = "percent of the allowed database connections are pinned to one client and cannot be shared. Look for SET, prepared statements and temporary tables in the app."
    }
  }

  thresholds = merge(
    { for key, alarm in merge(local.metric_alarms, local.ratio_alarms) : key => alarm.default if alarm.default != null },
    var.alarms.thresholds,
  )

  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = merge(
    {
      for key, alarm in local.metric_alarms : key => {
        description         = "RDS proxy ${local.proxy_name}: ${lookup(alarm, "operator", "GreaterThanThreshold") == "LessThanThreshold" ? "less" : "more"} than ${local.thresholds[key]} ${alarm.text}"
        comparison_operator = lookup(alarm, "operator", "GreaterThanThreshold")
        threshold           = local.thresholds[key] * lookup(alarm, "scale", 1)
        namespace           = lookup(alarm, "query", null) == null ? "AWS/RDS" : null
        metric_name         = lookup(alarm, "query", null) == null ? alarm.metric : null
        dimensions          = { for name, value in { ProxyName = local.proxy_name } : name => value if lookup(alarm, "query", null) == null }
        statistic           = lookup(alarm, "query", null) == null ? alarm.statistic : null
        period              = lookup(alarm, "query", null) == null ? lookup(alarm, "period", 60) : null
        evaluation_periods  = lookup(alarm, "periods", 5)
        datapoints_to_alarm = lookup(alarm, "periods", 5)
        treat_missing_data  = "notBreaching"
        metric_queries = { for id, query in { availability = lookup(alarm, "query", null) } : id => {
          expression = query, label = "Percent available for writes", return_data = true, metric_name = null, namespace = null, dimensions = {}, period = 60, stat = null
        } if query != null }
      } if contains(local.alarm_keys, key)
    },
    {
      for key, alarm in local.ratio_alarms : key => {
        description         = "RDS proxy ${local.proxy_name}: more than ${local.thresholds[key]} ${alarm.text}"
        comparison_operator = "GreaterThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = null
        metric_name         = null
        dimensions          = {}
        statistic           = null
        period              = null
        evaluation_periods  = 5
        datapoints_to_alarm = 5
        treat_missing_data  = "notBreaching"

        metric_queries = merge(
          { ratio = { expression = "100 * used / allowed", label = "Percent of the allowed connections", return_data = true, metric_name = null, namespace = null, dimensions = {}, period = null, stat = null } },
          { for id, metric in { used = alarm.metric, allowed = "MaxDatabaseConnectionsAllowed" } : id => {
            expression               = null, label = null, return_data = false, metric_name = metric, namespace = "AWS/RDS", dimensions = { ProxyName = local.proxy_name }, period = 60, stat = "Sum"
          } },
        )
      } if contains(local.alarm_keys, key)
    },
  )
}
