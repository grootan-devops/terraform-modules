locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  short_name    = length(local.rendered_name) > 45 ? "${substr(local.rendered_name, 0, 39)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name
  role_arn      = var.role != null ? var.role.arn : one(module.role[*].arn)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  network_statement = {
    Sid       = "DenyConnectionsFromOutside"
    Effect    = "Deny"
    Principal = { AWS = "*" }
    Action    = ["dsql:DbConnect", "dsql:DbConnectAdmin"]
    Resource  = "*"
    Condition = { for test, key in length(var.vpc_ids) > 0 ? { StringNotEquals = { "aws:SourceVpc" = sort(var.vpc_ids) } } : { Null = { "aws:SourceVpc" = ["true"] } } : test => key }
  }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [for statement in [local.network_statement] : statement if !var.public_access],
      [for label, statement in var.policy_statements : merge(
        {
          Sid       = label
          Effect    = statement.effect
          Principal = { AWS = statement.principals }
          Action    = statement.actions
          Resource  = "*"
        },
        length(statement.conditions) == 0 ? {} : {
          Condition = { for test in distinct([for condition in statement.conditions : condition.test]) : test => { for condition in statement.conditions : condition.variable => condition.values if condition.test == test } }
        },
      )],
    )
  })

  role_statements = concat(
    [for arns in [distinct([for stream in values(var.streams) : stream.kinesis_stream_arn])] : {
      Sid      = "WriteToKinesis"
      Effect   = "Allow"
      Action   = ["kinesis:PutRecord", "kinesis:PutRecords"]
      Resource = arns
    }],
    [for label, stream in var.streams : {
      Sid      = "EncryptStream${index(keys(var.streams), label) + 1}"
      Effect   = "Allow"
      Action   = ["kms:GenerateDataKey"]
      Resource = [stream.kms_key_arn]
      Condition = {
        StringEquals = {
          "kms:EncryptionContext:aws:kinesis:arn" = stream.kinesis_stream_arn
          "kms:ViaService"                        = "kinesis.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"
        }
      }
    } if stream.kms_key_arn != null],
  )

  connect_policy_json = {
    for user, action in { user = "dsql:DbConnect", admin = "dsql:DbConnectAdmin" } : user => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = user == "admin" ? "ConnectAsAdmin" : "Connect"
        Effect   = "Allow"
        Action   = [action]
        Resource = aws_dsql_cluster.this.arn
      }]
    })
  }

  event_names = {
    changed        = ["UpdateCluster"]
    deleted        = ["DeleteCluster"]
    policy_changed = ["DeleteClusterPolicy", "PutClusterPolicy"]
    stream_deleted = ["DeleteStream"]
  }

  cluster_alarms = {
    conflicts = {
      metric  = "OccConflicts"
      of      = "TotalTransactions"
      default = null
      text    = "percent of the transactions were stopped, because another one changed the same row. The app must try again on SQLSTATE 40001. Make transactions shorter, and do not let many of them write the same row."
    }
    connections = {
      metric    = "ClusterConnectionCount"
      statistic = "Maximum"
      default   = 8000
      text      = "connections are open. AWS allows 10,000 if you did not raise the quota. Look for an app that opens connections and never closes them."
    }
    dpu = {
      metric    = "TotalDPU"
      statistic = "Sum"
      default   = null
      period    = 3600
      periods   = 1
      text      = "DPU were used in an hour, and they cost money. Look for expensive queries with EXPLAIN ANALYZE VERBOSE."
    }
    query_timeouts = {
      metric    = "QueryTimeouts"
      statistic = "Sum"
      default   = 0
      periods   = 1
      text      = "queries in 5 minutes reached the time limit of 5 minutes. Add an index, or split the work into smaller parts."
    }
    storage = {
      metric    = "ClusterStorageSize"
      statistic = "Maximum"
      default   = 8192
      scale     = 1073741824
      period    = 3600
      periods   = 1
      text      = "GiB are stored. AWS allows 10 TiB if you did not raise the quota, and refuses writes above it."
    }
  }

  stream_alarms = merge([
    for label in keys(var.streams) : {
      "${label}_impaired" = {
        stream    = label
        metric    = "IsImpaired"
        statistic = "Maximum"
        default   = 0
        periods   = 1
        missing   = "breaching"
        text      = "(1 means impaired): the stream ${label} cannot write to Kinesis, or it sends no data, because it is lost. Read the reason with aws dsql get-stream, and repair it within a week, or the stream is lost."
      }
      "${label}_lag" = {
        stream    = label
        metric    = "BehindSourceLag"
        statistic = "Average"
        default   = 60
        scale     = 1000
        periods   = 5
        text      = "seconds: so far is the stream ${label} behind the database. Give the Kinesis stream more capacity."
      }
    }
  ]...)

  metric_alarms = merge(local.cluster_alarms, local.stream_alarms)

  thresholds = merge(
    { for key, alarm in local.metric_alarms : key => alarm.default if alarm.default != null },
    var.alarms.thresholds,
  )

  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = {
    for key, alarm in local.metric_alarms : key => {
      description         = "DSQL cluster ${local.rendered_name}: more than ${local.thresholds[key]} ${alarm.text}"
      comparison_operator = "GreaterThanThreshold"
      threshold           = local.thresholds[key] * lookup(alarm, "scale", 1)
      namespace           = lookup(alarm, "of", null) == null ? "AWS/AuroraDSQL" : null
      metric_name         = lookup(alarm, "of", null) == null ? alarm.metric : null
      dimensions          = lookup(alarm, "of", null) == null ? merge({ ClusterId = aws_dsql_cluster.this.identifier }, lookup(alarm, "stream", null) == null ? {} : { StreamId = aws_dsql_stream.this[alarm.stream].stream_identifier }) : {}
      statistic           = lookup(alarm, "statistic", null)
      period              = lookup(alarm, "of", null) == null ? lookup(alarm, "period", contains(keys(alarm), "stream") ? 60 : 300) : null
      evaluation_periods  = lookup(alarm, "periods", 3)
      datapoints_to_alarm = lookup(alarm, "periods", 3)
      treat_missing_data  = lookup(alarm, "missing", "notBreaching")

      metric_queries = lookup(alarm, "of", null) == null ? {} : merge(
        { percent = { expression = "100 * part / total", label = "Percent", return_data = true, metric_name = null, namespace = null, dimensions = {}, period = null, stat = null } },
        { for id, metric in { part = alarm.metric, total = alarm.of } : id => {
          expression               = null, label = null, return_data = false, metric_name = metric, namespace = "AWS/AuroraDSQL", dimensions = { ClusterId = aws_dsql_cluster.this.identifier }, period = 300, stat = "Sum"
        } },
      )
    } if contains(local.alarm_keys, key)
  }
}
