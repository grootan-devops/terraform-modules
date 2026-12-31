locals {
  schedules = { for label, trigger in var.triggers : label => trigger if trigger.schedule != null }

  patterns = merge(
    { for label, trigger in var.triggers : label => {
      source        = ["aws.s3"]
      "detail-type" = ["Object Created"]
      detail = merge(
        { bucket = { name = [trigger.s3.bucket] } },
        { for limited in ["${trigger.s3.prefix}${trigger.s3.suffix}" != ""] : "object" => { key = [{ wildcard = "${trigger.s3.prefix}*${trigger.s3.suffix}" }] } if limited },
      )
    } if trigger.s3 != null },
    { for label, trigger in var.triggers : label => {
      source        = ["aws.states"]
      "detail-type" = ["Step Functions Execution Status Change"]
      detail        = { status = sort(trigger.pipeline.statuses), stateMachineArn = [trigger.pipeline.arn] }
    } if trigger.pipeline != null },
    { for label, trigger in var.triggers : label => jsondecode(trigger.event.pattern) if trigger.event != null },
  )

  pipes = {
    for label, trigger in var.triggers : label => {
      arn        = trigger.queue != null ? trigger.queue.arn : trigger.stream.arn
      batch_size = trigger.queue != null ? trigger.queue.batch_size : trigger.stream.batch_size
      filters    = trigger.queue != null ? trigger.queue.filters : trigger.stream.filters
      stream     = trigger.queue != null ? null : { starting_position = trigger.stream.starting_position }
      keys       = { for key in [trigger.queue != null ? trigger.queue.kms_key : trigger.stream.kms_key] : "source" => key.arn if key != null }
      paused     = !trigger.enabled
    } if trigger.queue != null || trigger.stream != null
  }

  rules = {
    for label, pattern in local.patterns : label => {
      pattern     = jsonencode(pattern)
      description = "Starts the pipeline ${local.rendered_name}."
      enabled     = var.triggers[label].enabled
      targets     = { pipeline = { type = "step-functions", arn = module.workflow.arn, input = var.triggers[label].input } }
    }
  }

  trigger_alarms = { create = var.alarms.create, sns_topic_arn = var.alarms.sns_topic_arn }
}

module "schedules" {
  source = "../../integration/eventbridge/scheduler"
  count  = length(local.schedules) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = var.name
  tags                     = var.tags
  encryption               = var.encryption
  kms_key_arn              = var.kms_key_arn
  permissions_boundary_arn = var.permissions_boundary_arn
  alarms                   = local.trigger_alarms

  schedules = {
    for label, trigger in local.schedules : label => {
      expression              = trigger.schedule.expression
      timezone                = trigger.schedule.timezone
      flexible_window_minutes = trigger.schedule.flexible_window_minutes
      enabled                 = trigger.enabled
      description             = "Starts the pipeline ${local.rendered_name}."
      target = {
        type  = "step-functions"
        arn   = module.workflow.arn
        input = coalesce(trigger.input, jsonencode({ trigger = label }))
      }
    }
  }
}

module "rules" {
  source = "../../integration/eventbridge/rules"
  count  = length(local.patterns) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = var.name
  tags                     = var.tags
  encryption               = "aws_key"
  permissions_boundary_arn = var.permissions_boundary_arn
  alarms                   = local.trigger_alarms

  rules = local.rules
}

module "pipes" {
  source   = "../../integration/eventbridge/pipe"
  for_each = local.pipes

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-${each.key}"
  tags                     = var.tags
  description              = "Starts the pipeline ${local.rendered_name}."
  encryption               = var.encryption
  kms_key_arn              = var.kms_key_arn
  paused                   = each.value.paused
  connected_kms_key_arns   = each.value.keys
  permissions_boundary_arn = var.permissions_boundary_arn
  alarms                   = local.trigger_alarms

  event_source = {
    arn        = each.value.arn
    batch_size = each.value.batch_size
    filters    = each.value.filters
    stream     = each.value.stream
  }

  target = { arn = module.workflow.arn, wait_for_result = false }
}
