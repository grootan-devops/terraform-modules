locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # arn:<partition>:rds:<region>:<account>:<db|cluster>:<identifier>; unknown while the ARN is.
  target_parts      = split(":", var.target.arn)
  target_arn_type   = { instance = "db", cluster = "cluster" }[var.target.type]
  target_identifier = local.target_parts[6]

  subnet_ids = sort(values(var.network.subnets))

  # The VPC of the first subnet; V19 on the proxy checks that every subnet is in it.
  subnet_vpc_ids = distinct([for subnet in data.aws_subnet.this : subnet.vpc_id])
  vpc_id         = local.subnet_vpc_ids[0]

  # RDS Proxy is not available in these Availability Zone IDs; a subnet in one gives a permanent diff.
  unsupported_az_ids = ["use1-az3", "usw1-az2"]

  # Keys deduplicated: several secrets can share one key.
  secret_key_arns = sort(distinct([for key in data.aws_kms_key.secret : key.arn]))

  role_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadProxySecrets"
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = sort(values(var.secret_arns))
      },
      {
        Sid      = "DecryptProxySecrets"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = local.secret_key_arns
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"
          }
        }
      },
    ]
  })

  max_idle_connections_percent = coalesce(var.connection.max_idle_connections_percent, floor(var.connection.max_connections_percent / 2))

  alarm_defaults = {
    availability = {
      description         = "RDS Proxy ${local.rendered_name} default read/write target availability fell below the threshold (percent). Check the target database status, the proxy target health (DescribeDBProxyTargets), the secrets and the security group rules between proxy and database."
      comparison_operator = "LessThanThreshold"
      threshold           = 99
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      namespace           = "AWS/RDS"
      metric_name         = "AvailabilityPercentage"
      treat_missing_data  = "notBreaching"
      statistic           = "Average"
      period              = 60
      dimensions = {
        ProxyName   = aws_db_proxy.this.name
        TargetGroup = "default"
        TargetRole  = "READ_WRITE"
      }
    }
    database_connections_setup_failed = {
      description         = "RDS Proxy ${local.rendered_name} failed to open database connections. Check that each secret's username and password match a database user, that the database is available, and that the proxy subnets have free IP addresses."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 0
      evaluation_periods  = 2
      datapoints_to_alarm = 2
      namespace           = "AWS/RDS"
      metric_name         = "DatabaseConnectionsSetupFailed"
      treat_missing_data  = "notBreaching"
      statistic           = "Sum"
      period              = 300
      dimensions          = { ProxyName = aws_db_proxy.this.name }
    }
    client_connections_setup_failed_auth = {
      description         = "Clients of RDS Proxy ${local.rendered_name} failed authentication or TLS. Check the client sslmode (TLS is required), the IAM token and rds-db:connect permission when iam_auth is REQUIRED, and the secret."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 0
      evaluation_periods  = 2
      datapoints_to_alarm = 2
      namespace           = "AWS/RDS"
      metric_name         = "ClientConnectionsSetupFailedAuth"
      treat_missing_data  = "notBreaching"
      statistic           = "Sum"
      period              = 300
      dimensions          = { ProxyName = aws_db_proxy.this.name }
    }
    connection_pool_saturation = {
      description         = "RDS Proxy ${local.rendered_name} uses at least the threshold percent of its allowed database connections. Raise connection.max_connections_percent, scale the database, or reduce session pinning."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
      metric_queries = {
        saturation = {
          expression  = "100 * connections / allowed"
          label       = "Database connections used (percent of allowed)"
          return_data = true
        }
        connections = {
          metric_name = "DatabaseConnections"
          namespace   = "AWS/RDS"
          stat        = "Sum"
          period      = 60
          dimensions  = { ProxyName = aws_db_proxy.this.name }
        }
        allowed = {
          metric_name = "MaxDatabaseConnectionsAllowed"
          namespace   = "AWS/RDS"
          stat        = "Sum"
          period      = 60
          dimensions  = { ProxyName = aws_db_proxy.this.name }
        }
      }
    }
  }

  alarms_enabled = {
    for key, alarm in local.alarm_defaults : key => merge(alarm, {
      threshold = lookup(var.alarms.thresholds, key, alarm.threshold)
    }) if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
