locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  alarm_names = {
    for key in keys(var.alarms) : key => "${local.rendered_name}-${key}"
  }

  composite_alarm_names = {
    for key in keys(var.composite_alarms) : key => "${local.rendered_name}-${key}"
  }

  log_alarm_names = {
    for key in keys(var.log_alarms) : key => "${local.rendered_name}-${key}"
  }

  log_alarm_tags = {
    for key, name in local.log_alarm_names : key => [
      for tag, value in merge(local.tags, { Name = name }) : { Key = tag, Value = value }
    ]
  }

  log_lines_on       = length([for alarm in values(var.log_alarms) : alarm if alarm.log_lines > 0]) > 0
  log_query_role_arn = var.log_alarm_roles.query_role == null ? one(module.log_query_role[*].arn) : var.log_alarm_roles.query_role.arn
  log_lines_role_arn = var.log_alarm_roles.log_lines_role == null ? one(module.log_lines_role[*].arn) : var.log_alarm_roles.log_lines_role.arn

  log_query_groups = flatten([for alarm in values(var.log_alarms) : alarm.log_group_arns])
  log_lines_groups = flatten([for alarm in values(var.log_alarms) : alarm.log_group_arns if alarm.log_lines > 0])
  log_query_keys   = flatten([for alarm in values(var.log_alarms) : alarm.kms_key_arns])

  log_query_statements = concat(
    [
      {
        Sid      = "SearchLogs"
        Effect   = "Allow"
        Action   = ["logs:StartQuery", "logs:GetQueryResults"]
        Resource = distinct(flatten([for arn in local.log_query_groups : [arn, "${arn}:*"]]))
      },
      {
        Sid      = "ActionsWithoutResource"
        Effect   = "Allow"
        Action   = ["logs:StopQuery", "logs:DescribeLogGroups"]
        Resource = "*"
      },
    ],
    [
      for keys in length(local.log_query_keys) > 0 ? [local.log_query_keys] : [] : {
        Sid      = "ReadEncryptedLogs"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:DescribeKey"]
        Resource = distinct(keys)
      }
    ],
  )

  log_lines_statements = [
    {
      Sid      = "ReadLogLines"
      Effect   = "Allow"
      Action   = ["logs:GetQueryResults"]
      Resource = distinct(flatten([for arn in local.log_lines_groups : [arn, "${arn}:*"]]))
    },
  ]

  composite_references = {
    for key, alarm in var.composite_alarms : key => merge(
      { for child in keys(var.alarms) : child => aws_cloudwatch_metric_alarm.this[child].alarm_name },
      local.log_alarm_names,
      alarm.other_alarms,
    )
  }

  composite_rules = {
    for key, alarm in var.composite_alarms : key => join("", [
      for token in regexall("[^A-Za-z0-9_-]+|[A-Za-z0-9_-]+", alarm.rule) :
      contains(keys(local.composite_references[key]), token) ? "\"${local.composite_references[key][token]}\"" : token
    ])
  }

  mute_rule_names = {
    for key in keys(var.mute_rules) : key => "${local.rendered_name}-${key}"
  }

  default_actions = var.sns_topic_arn == null ? [] : [var.sns_topic_arn]
}
