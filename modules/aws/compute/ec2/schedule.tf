module "schedule_role" {
  source = "../../security/iam/role"
  count  = length(local.schedule_actions) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ec2-schedule-${terraform_data.region.output}"
  description              = "Lets EventBridge Scheduler start and stop ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["scheduler.amazonaws.com"]
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:scheduler:${local.region}:${local.account_id}:schedule-group/default"]
    }
  }

  inline_policies = { schedule = { statements = local.schedule_statements } }
}

resource "aws_scheduler_schedule" "this" {
  for_each = local.schedule_actions

  name                         = "${local.short_name}-ec2-${each.key}"
  group_name                   = "default"
  description                  = "Calls ${each.value.call} for ${local.rendered_name}."
  schedule_expression          = each.value.expression
  schedule_expression_timezone = each.value.timezone
  kms_key_arn                  = var.kms_key_arn

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:${local.partition}:scheduler:::aws-sdk:ec2:${each.value.call}"
    role_arn = module.schedule_role[0].arn
    input    = jsonencode({ InstanceIds = [aws_instance.this["this"].id] })
  }
}
