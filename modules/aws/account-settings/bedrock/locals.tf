locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region

  logs_to_cloudwatch = var.invocation_logs.create && var.invocation_logs.cloudwatch
  needs_key          = var.encryption == "customer_key" && (local.logs_to_cloudwatch || var.manage_token_vault_key)

  log_group_name = "/aws/bedrock/${local.rendered_name}/model-invocations"

  log_role_source_arn = "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:*"

  log_role_statements = {
    WriteLogs = {
      actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}:log-stream:aws/bedrock/modelinvocations"]
    }
  }

  use_case_json = var.use_case == null ? null : jsonencode({
    companyName         = var.use_case.company_name
    companyWebsite      = var.use_case.company_website
    intendedUsers       = lookup({ internal = "0", external = "1", both = "2" }, var.use_case.intended_users, "")
    industryOption      = var.use_case.industry
    otherIndustryOption = var.use_case.other_industry
    useCases            = var.use_case.description
  })

  guardrail_scope = var.enforced_guardrail == null ? [] : length(var.enforced_guardrail.included_models) + length(var.enforced_guardrail.excluded_models) == 0 ? [] : [{
    included = length(var.enforced_guardrail.included_models) == 0 ? ["ALL"] : sort(var.enforced_guardrail.included_models)
    excluded = sort(var.enforced_guardrail.excluded_models)
  }]

  possible_alarms = {
    cloudwatch_delivery = {
      on      = local.logs_to_cloudwatch
      metric  = "ModelInvocationLogsCloudWatchDeliveryFailure"
      problem = "logs of model calls do not arrive in CloudWatch Logs. Check the role, the log group and its key"
    }
    s3_delivery = {
      on      = var.invocation_logs.create && var.invocation_logs.s3_bucket != null
      metric  = "ModelInvocationLogsS3DeliveryFailure"
      problem = "logs of model calls do not arrive in the S3 bucket. Check the bucket policy and the key of the bucket"
    }
    large_data_delivery = {
      on      = var.invocation_logs.create && (var.invocation_logs.s3_bucket != null || var.invocation_logs.large_data_bucket != null)
      metric  = "ModelInvocationLargeDataS3DeliveryFailure"
      problem = "images and texts above 100 KB of model calls do not arrive in the S3 bucket. Check the bucket policy and the key of the bucket"
    }
  }

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${local.rendered_name}: ${alarm.problem}. Lost logs do not come back. Threshold: ${lookup(var.alarms.thresholds, key, 1)}."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
      metric_queries      = { q1 = { expression = "SELECT SUM(${alarm.metric}) FROM \"AWS/Bedrock\"", period = 300, return_data = true } }
    } if var.alarms.create && alarm.on && !contains(var.alarms.disabled, key)
  }
}
