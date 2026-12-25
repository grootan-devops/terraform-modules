locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  })

  account_id     = data.aws_caller_identity.current.account_id
  arn_suffix     = "${data.aws_region.current.region}:${local.account_id}"
  log_groups_arn = "arn:${data.aws_partition.current.partition}:logs:${local.arn_suffix}:log-group"

  transaction_search = var.transaction_search == null ? false : var.transaction_search.enabled

  roles = merge(
    {
      for key, pipeline in var.pipelines : "pipeline-${key}" => {
        source_arn               = "${local.log_groups_arn}:*"
        managed_policy_arns      = pipeline.managed_policy_arns
        permissions_boundary_arn = pipeline.permissions_boundary_arn
        statements = {
          Process = {
            actions   = ["logs:ProcessWithPipeline"]
            resources = ["${local.log_groups_arn}:*"]
            conditions = [
              { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
              { test = "StringEquals", variable = "logs:data_source_name", values = [pipeline.data_source.name] },
              { test = "StringEquals", variable = "logs:data_source_type", values = [pipeline.data_source.type] },
            ]
          }
        }
      } if pipeline.data_source != null && pipeline.role == null
    },
    {
      for key in var.s3_tables.create && var.s3_tables.role == null ? ["s3-tables"] : [] : key => {
        source_arn               = "${local.log_groups_arn}:*"
        managed_policy_arns      = var.s3_tables.managed_policy_arns
        permissions_boundary_arn = var.s3_tables.permissions_boundary_arn
        statements = {
          WriteTables = {
            actions   = ["logs:IntegrateWithS3Table"]
            resources = ["${local.log_groups_arn}:*"]
            conditions = [
              { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
            ]
          }
        }
      }
    },
  )

  pipeline_bodies = {
    for key, pipeline in var.pipelines : key => pipeline.body != null ? pipeline.body : yamlencode({
      pipeline = merge(
        {
          source = {
            cloudwatch_logs = {
              aws = { sts_role_arn = pipeline.role != null ? pipeline.role.arn : module.role["pipeline-${key}"].arn }
              log_event_metadata = {
                data_source_name = pipeline.data_source.name
                data_source_type = pipeline.data_source.type
              }
            }
          }
          sink = [{ cloudwatch_logs = { log_group = "@original" } }]
        },
        { for name in pipeline.processors == "[]" ? [] : ["processor"] : name => jsondecode(pipeline.processors) },
      )
    })
  }

  possible_alarms = merge(
    {
      for key in keys(var.pipelines) : "${key}_errors" => {
        problem    = "Pipeline ${key} has errors, so logs or metrics pass unchanged or get lost. Look at PipelineErrorsByErrorType in CloudWatch."
        query      = "SELECT SUM(PipelineErrors) FROM SCHEMA(\"AWS/Observability Admin\", PipelineName) WHERE PipelineName = '${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.pipelines) : "${key}_warnings" => {
        problem    = "Pipeline ${key} has warnings, such as too much data at once. Look at PipelineWarningsByWarningType in CloudWatch."
        query      = "SELECT SUM(PipelineWarnings) FROM SCHEMA(\"AWS/Observability Admin\", PipelineName) WHERE PipelineName = '${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 3
        datapoints = 3
        missing    = "notBreaching"
      }
    },
    {
      for key in anytrue([for policy in values(var.log_policies) : try(policy.type == "SUBSCRIPTION_FILTER_POLICY", false)]) ? ["subscription_delivery_errors"] : [] : key => {
        problem    = "Logs do not arrive at the destination of the account subscription. Check that the destination exists, and its role and KMS key."
        query      = "SELECT SUM(DeliveryErrors) FROM \"AWS/Logs\" WHERE PolicyLevel = 'AccountPolicy'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key in anytrue([for policy in values(var.log_policies) : try(policy.type == "SUBSCRIPTION_FILTER_POLICY", false)]) ? ["subscription_delivery_throttling"] : [] : key => {
        problem    = "The destination of the account subscription is too slow. Give it more capacity. AWS tries again for 24 hours, then the lines are lost."
        query      = "SELECT SUM(DeliveryThrottling) FROM \"AWS/Logs\" WHERE PolicyLevel = 'AccountPolicy'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 3
        datapoints = 3
        missing    = "notBreaching"
      }
    },
    {
      for key in anytrue([for policy in values(var.log_policies) : try(policy.type == "TRANSFORMER_POLICY", false)]) ? ["transformation_errors"] : [] : key => {
        problem    = "A transformer policy of the account cannot read some log lines. Compare its parser with a line of the log groups that it covers."
        query      = "SELECT SUM(TransformationErrors) FROM \"AWS/Logs\" WHERE PolicyLevel = 'AccountPolicy'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
  )

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.datapoints
      treat_missing_data  = alarm.missing
      metric_queries      = { q1 = { expression = alarm.query, period = alarm.period, return_data = true } }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
