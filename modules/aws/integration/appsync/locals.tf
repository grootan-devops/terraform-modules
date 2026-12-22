locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  schema = var.schema.definition != null ? var.schema.definition : file(var.schema.file)

  # The first provider is the API's default mode; AppSync takes the rest as additional providers.
  default_auth    = var.authentication[0]
  additional_auth = slice(var.authentication, 1, length(var.authentication))

  # AppSync writes to this fixed name; the module creates the group so it carries the key and retention.
  log_group_name = "/aws/appsync/apis/${aws_appsync_graphql_api.this.id}"

  logging_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "WriteApiLogs"
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = ["${module.log_group.arn}:*"]
    }]
  })

  dynamodb_read_actions  = ["dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
  dynamodb_write_actions = ["dynamodb:BatchWriteItem", "dynamodb:ConditionCheckItem", "dynamodb:DeleteItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]

  # One statement list per data source type; every statement has the same shape so the maps merge.
  data_source_statements = merge(
    {
      for key, source in var.data_sources : key => [{
        Sid      = "InvokeFunction"
        Effect   = "Allow"
        Action   = ["lambda:InvokeFunction"]
        Resource = length(split(":", source.lambda.function_arn)) == 7 ? [source.lambda.function_arn, "${source.lambda.function_arn}:*"] : [source.lambda.function_arn]
      }] if source.type == "AWS_LAMBDA"
    },
    {
      for key, source in var.data_sources : key => concat(
        [{
          Sid      = "TableAccess"
          Effect   = "Allow"
          Action   = source.dynamodb.read_only ? local.dynamodb_read_actions : concat(local.dynamodb_read_actions, local.dynamodb_write_actions)
          Resource = concat([source.dynamodb.table_arn], [for index in sort(source.dynamodb.index_names) : "${source.dynamodb.table_arn}/index/${index}"])
        }],
        source.dynamodb.delta_sync == null ? [] : [{
          Sid      = "DeltaSyncTableAccess"
          Effect   = "Allow"
          Action   = concat(local.dynamodb_read_actions, local.dynamodb_write_actions)
          Resource = [source.dynamodb.delta_sync.table_arn]
        }]
      ) if source.type == "AMAZON_DYNAMODB"
    },
    {
      for key, source in var.data_sources : key => [{
        Sid      = "DomainHttpAccess"
        Effect   = "Allow"
        Action   = ["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPost", "es:ESHttpPut"]
        Resource = ["${source.opensearch.domain_arn}/*"]
      }] if source.type == "AMAZON_OPENSEARCH_SERVICE"
    },
    {
      for key, source in var.data_sources : key => [{
        Sid      = "SignedHttpAccess"
        Effect   = "Allow"
        Action   = sort(source.http.iam_signing.actions)
        Resource = sort(source.http.iam_signing.resource_arns)
      }] if source.type == "HTTP" && try(source.http.iam_signing, null) != null
    },
    {
      for key, source in var.data_sources : key => concat(
        [
          {
            Sid      = "DataApi"
            Effect   = "Allow"
            Action   = ["rds-data:BatchExecuteStatement", "rds-data:BeginTransaction", "rds-data:CommitTransaction", "rds-data:ExecuteStatement", "rds-data:RollbackTransaction"]
            Resource = [source.rds.cluster_arn]
          },
          {
            Sid      = "ReadSecret"
            Effect   = "Allow"
            Action   = ["secretsmanager:GetSecretValue"]
            Resource = [source.rds.secret_arn]
          },
        ],
        source.rds.secret_kms_key_arn == null ? [] : [{
          Sid      = "DecryptSecret"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = [source.rds.secret_kms_key_arn]
        }]
      ) if source.type == "RELATIONAL_DATABASE"
    },
    {
      for key, source in var.data_sources : key => [{
        Sid      = "PutEvents"
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = [source.eventbridge.event_bus_arn]
      }] if source.type == "AMAZON_EVENTBRIDGE"
    },
  )

  data_source_policies = {
    for key, statements in local.data_source_statements : key => jsonencode({
      Version   = "2012-10-17"
      Statement = statements
    })
  }

  data_source_role_arns = { for key, role in module.data_source_role : key => role.arn }

  cache         = { for key, cache in { this = var.cache } : key => cache if var.cache.create }
  custom_domain = { for key, domain in { this = var.custom_domain } : key => domain if var.custom_domain.create }

  alarm_default_thresholds = {
    server_errors = 1
    client_errors = 100
    latency       = 3000
  }

  alarm_thresholds = merge(local.alarm_default_thresholds, var.alarms.thresholds)

  alarm_definitions = {
    server_errors = {
      description         = "AppSync API ${local.rendered_name} returned 5XX errors (Sum of 5XXError >= ${local.alarm_thresholds.server_errors} in 5 minutes). Check the API log group ${local.log_group_name} for failing resolvers, data source permissions and Cognito or OIDC settings, then fix or roll back the last change."
      metric_name         = "5XXError"
      statistic           = "Sum"
      extended_statistic  = null
      threshold           = local.alarm_thresholds.server_errors
      evaluation_periods  = 1
      datapoints_to_alarm = 1
    }
    client_errors = {
      description         = "AppSync API ${local.rendered_name} returned many 4XX errors (Sum of 4XXError >= ${local.alarm_thresholds.client_errors} in 5 minutes). Check the log group ${local.log_group_name} for authorization failures, malformed queries or throttling; fix the client or raise the request token quota."
      metric_name         = "4XXError"
      statistic           = "Sum"
      extended_statistic  = null
      threshold           = local.alarm_thresholds.client_errors
      evaluation_periods  = 1
      datapoints_to_alarm = 1
    }
    latency = {
      description         = "AppSync API ${local.rendered_name} p99 latency is at or above ${local.alarm_thresholds.latency} ms for 15 minutes. Check X-Ray traces and the log group ${local.log_group_name} for slow resolvers or data sources; add caching, indexes or capacity."
      metric_name         = "Latency"
      statistic           = null
      extended_statistic  = "p99"
      threshold           = local.alarm_thresholds.latency
      evaluation_periods  = 3
      datapoints_to_alarm = 3
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/AppSync"
      metric_name         = alarm.metric_name
      dimensions          = { GraphQLAPIId = aws_appsync_graphql_api.this.id }
      statistic           = alarm.statistic
      extended_statistic  = alarm.extended_statistic
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = alarm.threshold
      period              = 300
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.datapoints_to_alarm
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
