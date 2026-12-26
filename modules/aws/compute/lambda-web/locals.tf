locals {
  rendered_name  = "${var.application}-${var.environment}-${var.name}"
  connector_full = "${local.rendered_name}-web"
  connector_name = length(local.connector_full) <= 64 ? local.connector_full : "${substr(local.connector_full, 0, 58)}-${substr(md5(local.connector_full), 0, 5)}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id   = data.aws_caller_identity.current.account_id
  partition    = data.aws_partition.current.partition
  region       = data.aws_region.current.region
  function_arn = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:web-function/${local.rendered_name}"

  own_connector = var.network == null ? false : var.network.connector == null
  connector_arn = local.own_connector ? one(aws_lambdacore_network_connector.this[*].latest_version_arn) : try(var.network.connector.version_arn, null)

  own_execution_role = var.execution_role == null ? false : length(var.execution_role.managed_policy_arns) + length(var.execution_role.inline_policies) == 0
  execution_role_arn = local.own_execution_role ? var.execution_role.arn : one(module.execution_role[*].arn)

  log_group_name = "/aws/lambda/web/${local.rendered_name}"
  other_regions  = setsubtract(flatten([for endpoint in values(var.endpoints) : tolist(endpoint.regions)]), [local.region])

  execution_statements = {
    WriteLogs = {
      actions = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      resources = [
        "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}:*",
        "arn:${local.partition}:logs:*:${local.account_id}:log-group:${local.log_group_name}.local:*",
      ]
    }
  }

  connector_statements = {
    CreateNetworkCards = {
      actions = ["ec2:CreateNetworkInterface"]
      resources = concat(
        ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:network-interface/*"],
        [for id in try(var.network.subnet_ids, []) : "arn:${local.partition}:ec2:${local.region}:*:subnet/${id}"],
        [for id in try(var.network.security_group_ids, []) : "arn:${local.partition}:ec2:${local.region}:*:security-group/${id}"],
      )
      conditions = []
    }
    TagNetworkCards = {
      actions    = ["ec2:CreateTags"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:network-interface/*"]
      conditions = [{ test = "StringEquals", variable = "ec2:ManagedResourceOperator", values = ["network-connectors.lambda.amazonaws.com"] }]
    }
  }

  endpoint_weights = {
    for label, endpoint in var.endpoints : label => length(endpoint.weights) > 0 ? endpoint.weights : { for revision in slice(keys(var.revisions), 0, 1) : revision => 100 }
  }

  private_endpoints = [for label, endpoint in var.endpoints : label if !endpoint.public]

  caller_principals = {
    for label, caller in var.callers : label => (
      length(caller.role_arns) > 0 ? { AWS = sort(caller.role_arns) } :
      length(caller.account_ids) > 0 ? { AWS = [for id in sort(caller.account_ids) : "arn:${local.partition}:iam::${id}:root"] } :
      length(caller.cloudfront_distribution_arns) > 0 ? { Service = ["cloudfront.amazonaws.com"] } :
      { AWS = ["*"] }
    )
  }

  caller_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for label, caller in var.callers : merge(
        {
          Sid       = "Caller${substr(md5(label), 0, 12)}"
          Effect    = "Allow"
          Principal = local.caller_principals[label]
          Action    = "lambda:InvokeWebFunctionEndpoint"
          Resource  = [for endpoint in sort(length(caller.endpoints) > 0 ? tolist(caller.endpoints) : local.private_endpoints) : "${local.function_arn}/endpoint/${endpoint}"]
        },
        caller.organization_id == null ? {} : { Condition = { StringEquals = { "aws:PrincipalOrgID" = caller.organization_id } } },
        length(caller.cloudfront_distribution_arns) == 0 ? {} : { Condition = { ArnEquals = { "aws:SourceArn" = caller.cloudfront_distribution_arns } } },
      )
    ]
  })

  alarm_catalog = merge(concat(
    [
      for label, endpoint in var.endpoints : {
        "${label}_errors"               = { usage = false, metric = "HTTPResponseStatusClass5XX", statistic = "Sum", threshold = 5, endpoint = label, text = "Callers of the endpoint ${label} of ${local.rendered_name} get errors 5xx. Look at the logs, and move the traffic back to the earlier revision if there is a new one." }
        "${label}_rate_limited"         = { usage = true, metric = "EndpointRequestThrottles", statistic = "Sum", threshold = 1, endpoint = label, text = "The endpoint ${label} of ${local.rendered_name} refuses requests with 429 because of requests_per_second. Raise it, or find the caller." }
        "${label}_environments_limited" = { usage = true, metric = "EndpointActiveEnvironmentThrottles", statistic = "Sum", threshold = 1, endpoint = label, text = "The endpoint ${label} of ${local.rendered_name} refuses requests with 429 because of max_environments. Raise it, or make the requests faster." }
        "${label}_account_rate_limited" = { usage = true, metric = "AccountRequestThrottles", statistic = "Sum", threshold = 1, endpoint = label, text = "The endpoint ${label} of ${local.rendered_name} refuses requests with 429 because the account reached its requests per second. Ask for more in Service Quotas." }
        "${label}_account_vcpu_limited" = { usage = true, metric = "AccountActiveVCPUArm64Throttles", statistic = "Sum", threshold = 1, endpoint = label, text = "The endpoint ${label} of ${local.rendered_name} refuses requests with 429 because the account has no more vCPUs for web functions. Ask for more in Service Quotas." }
        "${label}_client_errors"        = { usage = false, metric = "HTTPResponseStatusClass4XX", statistic = "Sum", threshold = null, endpoint = label, text = "Callers of the endpoint ${label} of ${local.rendered_name} get many errors 4xx. Look for a broken client, a missing right or an attack." }
        "${label}_requests"             = { usage = false, metric = "ExecutedRequests", statistic = "Sum", threshold = null, endpoint = label, text = "The endpoint ${label} of ${local.rendered_name} gets more requests than planned, which costs money. Look at who calls it." }
        "${label}_environments"         = { usage = true, metric = "EndpointActiveEnvironments", statistic = "Maximum", threshold = try(ceil(endpoint.max_environments * 0.8), null), endpoint = label, text = "The endpoint ${label} of ${local.rendered_name} runs nearly as many environments as max_environments allows. Raise it before requests are refused." }
      }
    ],
    [{
      memory = { usage = false, metric = "EnvironmentMaxMemoryUsage", statistic = "Maximum", threshold = 1843, endpoint = null, text = "An environment of ${local.rendered_name} uses nearly all of its 2 GB of memory. Look for a leak, or lower requests_per_environment." }
    }],
  )...)

  alarm_keys = sort(keys(local.alarm_catalog))

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description = alarm.text
      namespace   = alarm.usage ? "AWS/Lambda/Web/Usage" : "AWS/Lambda/Web"
      metric_name = alarm.metric
      dimensions = merge(
        { FunctionName = aws_lambdaweb_function.this.function_name },
        alarm.endpoint == null ? {} : { EndpointName = alarm.endpoint },
        alarm.usage ? { ExecutionRegion = local.region } : {},
      )
      statistic           = alarm.statistic
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
