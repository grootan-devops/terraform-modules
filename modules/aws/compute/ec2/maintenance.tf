resource "aws_cloudcontrolapi_resource" "maintenance" {
  count = length(var.maintenance_times) > 0 ? 1 : 0

  type_name = "AWS::EC2::InstanceEventWindow"

  desired_state = jsonencode({
    Name       = local.rendered_name
    TimeRanges = local.maintenance_ranges
    Tags       = [for key, value in local.tags : { Key = key, Value = value }]
  })
}

module "maintenance_role" {
  source = "../../security/iam/role"
  count  = length(var.maintenance_times) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ec2-maintenance-${terraform_data.region.output}"
  description              = "Lets EventBridge Scheduler connect the maintenance times to ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["scheduler.amazonaws.com"]
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:scheduler:${local.region}:${local.account_id}:schedule-group/default"]
    }
  }

  inline_policies = { maintenance = { statements = local.maintenance_statements } }
}

resource "aws_scheduler_schedule" "maintenance" {
  count = length(var.maintenance_times) > 0 ? 1 : 0

  name                = "${local.short_name}-ec2-maintenance"
  group_name          = "default"
  description         = "Connects the maintenance times to the servers of ${local.rendered_name}, now and once a day."
  schedule_expression = "rate(1 day)"
  kms_key_arn         = var.kms_key_arn

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:${local.partition}:scheduler:::aws-sdk:ec2:associateInstanceEventWindow"
    role_arn = module.maintenance_role[0].arn

    input = jsonencode({
      InstanceEventWindowId = local.maintenance_window_id
      AssociationTarget     = { InstanceTags = [{ Key = "Name", Value = local.rendered_name }] }
    })

    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 10
    }
  }
}
