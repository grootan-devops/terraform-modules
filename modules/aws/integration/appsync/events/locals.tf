locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  auth_types = {
    api_key = "API_KEY"
    iam     = "AWS_IAM"
    cognito = "AMAZON_COGNITO_USER_POOLS"
    oidc    = "OPENID_CONNECT"
    lambda  = "AWS_LAMBDA"
  }

  authentication = [
    for item in var.authentication : merge(item, {
      type           = local.auth_types[item.type]
      client_pattern = length(item.client_ids) == 0 ? null : "^(${join("|", [for id in item.client_ids : replace(id, ".", "\\.")])})$"
    })
  ]

  authorizer_arns = [for item in var.authentication : item.function_arn if item.type == "lambda" && item.create_permission]

  allowed_types   = [for item in var.authentication : item.type]
  connect_types   = [for type in var.connect_with == null ? local.allowed_types : tolist(var.connect_with) : local.auth_types[type]]
  publish_types   = [for type in var.publish_with == null ? local.allowed_types : tolist(var.publish_with) : local.auth_types[type]]
  subscribe_types = [for type in var.subscribe_with == null ? local.allowed_types : tolist(var.subscribe_with) : local.auth_types[type]]

  source_types = {
    aurora      = "RELATIONAL_DATABASE"
    bedrock     = "AMAZON_BEDROCK_RUNTIME"
    dynamodb    = "AMAZON_DYNAMODB"
    eventbridge = "AMAZON_EVENTBRIDGE"
    http        = "HTTP"
    lambda      = "AWS_LAMBDA"
    opensearch  = "AMAZON_OPENSEARCH_SERVICE"
  }

  source_kinds = {
    for label, source in var.data_sources : label => one(concat(
      source.aurora == null ? [] : ["aurora"],
      source.bedrock == null ? [] : ["bedrock"],
      source.dynamodb == null ? [] : ["dynamodb"],
      source.eventbridge == null ? [] : ["eventbridge"],
      source.http == null ? [] : ["http"],
      source.lambda == null ? [] : ["lambda"],
      source.opensearch == null ? [] : ["opensearch"],
    ))
  }

  read_table  = ["dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
  write_table = ["dynamodb:BatchWriteItem", "dynamodb:ConditionCheckItem", "dynamodb:DeleteItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]

  source_statements = merge(
    {
      for label, source in var.data_sources : label => concat(
        [{
          Sid      = "UseTable"
          Effect   = "Allow"
          Action   = source.dynamodb.read_only ? local.read_table : concat(local.read_table, local.write_table)
          Resource = [source.dynamodb.table_arn, "${source.dynamodb.table_arn}/index/*"]
        }],
        [for key in [source.dynamodb.kms_key_arn] : {
          Sid       = "UseKeyOfTable"
          Effect    = "Allow"
          Action    = ["kms:Decrypt"]
          Resource  = [key]
          Condition = { StringEquals = { "kms:EncryptionContext:aws:dynamodb:tableName" = split("/", source.dynamodb.table_arn)[1] } }
        } if key != null],
      ) if source.dynamodb != null
    },
    {
      for label, source in var.data_sources : label => [{
        Sid      = "CallFunction"
        Effect   = "Allow"
        Action   = ["lambda:InvokeFunction"]
        Resource = [source.lambda.function_arn]
      }] if source.lambda != null
    },
    {
      for label, source in var.data_sources : label => concat(
        [
          {
            Sid      = "RunSql"
            Effect   = "Allow"
            Action   = ["rds-data:ExecuteStatement"]
            Resource = [source.aurora.cluster_arn]
          },
          {
            Sid      = "ReadSecret"
            Effect   = "Allow"
            Action   = ["secretsmanager:GetSecretValue"]
            Resource = [source.aurora.secret_arn]
          },
        ],
        source.aurora.secret_kms_key_arn == null ? [] : [{
          Sid      = "DecryptSecret"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = [source.aurora.secret_kms_key_arn]
        }],
      ) if source.aurora != null
    },
    {
      for label, source in var.data_sources : label => [{
        Sid      = "SendEvents"
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = [source.eventbridge.event_bus_arn]
      }] if source.eventbridge != null
    },
    {
      for label, source in var.data_sources : label => [{
        Sid      = "UseDomain"
        Effect   = "Allow"
        Action   = ["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPost", "es:ESHttpPut"]
        Resource = ["${source.opensearch.domain_arn}/*"]
      }] if source.opensearch != null
    },
    {
      for label, source in var.data_sources : label => [{
        Sid      = "CallService"
        Effect   = "Allow"
        Action   = source.http.sign.actions
        Resource = source.http.sign.resource_arns
      }] if source.http == null ? false : source.http.sign != null
    },
    {
      for label, source in var.data_sources : label => concat(
        [{
          Sid      = "CallModel"
          Effect   = "Allow"
          Action   = ["bedrock:InvokeModel"]
          Resource = source.bedrock.model_arns
        }],
        length(source.bedrock.guardrail_arns) == 0 ? [] : [{
          Sid      = "UseGuardrail"
          Effect   = "Allow"
          Action   = ["bedrock:ApplyGuardrail"]
          Resource = source.bedrock.guardrail_arns
        }],
        [for key in [source.bedrock.guardrail_kms_key_arn] : {
          Sid      = "UseKeyOfGuardrail"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = [key]
        } if key != null],
      ) if source.bedrock != null
    },
  )

  source_policies   = { for label, statements in local.source_statements : label => jsonencode({ Version = "2012-10-17", Statement = statements }) }
  sources_with_role = { for label, source in var.data_sources : label => source if contains(keys(local.source_statements), label) && source.role == null }

  source_role_arns = merge(
    { for label, role in module.source_role : label => role.arn },
    { for label, source in var.data_sources : label => source.role.arn if source.role != null },
  )

  log_role_arn = !var.api_logs.create ? null : var.api_logs.role == null ? module.log_role[0].arn : var.api_logs.role.arn

  publish_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Connect", Effect = "Allow", Action = ["appsync:EventConnect"], Resource = [aws_appsync_api.this.api_arn] },
      { Sid = "Publish", Effect = "Allow", Action = ["appsync:EventPublish"], Resource = ["${aws_appsync_api.this.api_arn}/channelNamespace/*"] },
    ]
  })

  subscribe_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Connect", Effect = "Allow", Action = ["appsync:EventConnect"], Resource = [aws_appsync_api.this.api_arn] },
      { Sid = "Subscribe", Effect = "Allow", Action = ["appsync:EventSubscribe"], Resource = ["${aws_appsync_api.this.api_arn}/channelNamespace/*"] },
    ]
  })

  alert_events = {
    deleted          = ["DeleteApi"]
    settings_changed = ["UpdateApi"]
    channels_changed = ["CreateChannelNamespace", "CreateDataSource", "DeleteChannelNamespace", "DeleteDataSource", "UpdateChannelNamespace", "UpdateDataSource"]
    keys_changed     = ["CreateApiKey", "DeleteApiKey", "UpdateApiKey"]
  }

  possible_alarms = {
    server_errors     = { metric = "5XXError", function = "SUM", threshold = 5, periods = 1, problem = "Publishing over HTTP fails in AppSync. Turn on api_logs and look at the last change of the handlers and roles." }
    latency           = { metric = "Latency", function = "AVG", threshold = 3000, periods = 3, problem = "Publishing over HTTP is slow, in ms. Look at the handlers and their data sources." }
    failed_events     = { metric = "FailedEvents", function = "SUM", threshold = 1, periods = 1, problem = "A handler fails for some events, so nobody gets them. Turn on api_logs and look at the handler." }
    connection_errors = { metric = "ConnectServerError", function = "SUM", threshold = 5, periods = 1, problem = "Clients cannot connect because of an error in AppSync. Look at the AWS Health Dashboard." }
    dropped_messages  = { metric = "InboundMessageDropped", function = "SUM", threshold = 1, periods = 1, problem = "Events are lost, because a quota is reached. Ask AWS for a higher one, or send less." }
    client_errors     = { metric = "4XXError", function = "SUM", threshold = null, periods = 1, problem = "Many publish requests are refused. Look for expired tokens, a wrong client, throttling or an attack." }
  }

  alarm_thresholds = merge({ for key, alarm in local.possible_alarms : key => alarm.threshold if alarm.threshold != null }, var.alarms.thresholds)

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "AppSync Event API ${local.rendered_name}: ${alarm.problem}"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_thresholds[key]
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.periods
      treat_missing_data  = "notBreaching"

      metric_queries = {
        total = {
          expression  = "SELECT ${alarm.function}(\"${alarm.metric}\") FROM \"AWS/AppSync\" WHERE EventAPIId = '${aws_appsync_api.this.api_id}'"
          label       = alarm.metric
          period      = 300
          return_data = true
        }
      }
    } if var.alarms.create && contains(keys(local.alarm_thresholds), key) && !contains(var.alarms.disabled, key)
  }
}
