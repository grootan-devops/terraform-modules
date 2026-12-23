module "failure_schedule_role" {
  source   = "../../security/iam/role"
  for_each = { for test, schedule in local.failure_schedules : test => schedule if schedule.role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-resilience-hub-${each.key}-cron-${data.aws_region.current.region}"
  description              = "Lets EventBridge Scheduler start the failure test ${each.key}."
  tags                     = var.tags
  trusted_services         = ["scheduler.amazonaws.com"]
  managed_policy_arns      = var.failure_tests[each.key].schedule.managed_policy_arns
  permissions_boundary_arn = var.failure_tests[each.key].permissions_boundary_arn

  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:scheduler:${local.region}:${local.account_id}:schedule-group/default"]
    }
  }

  inline_policies = {
    start = { statements = local.failure_schedule_statements[each.key] }
  }
}

resource "aws_scheduler_schedule" "failure_test" {
  for_each = local.failure_schedules

  name                         = "${local.rendered_name}-${each.key}"
  group_name                   = "default"
  description                  = "Starts the failure test ${each.key}."
  schedule_expression          = each.value.expression
  schedule_expression_timezone = each.value.timezone
  state                        = each.value.enabled ? "ENABLED" : "DISABLED"
  kms_key_arn                  = local.kms_key_arn

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:${local.partition}:scheduler:::aws-sdk:fis:startExperiment"
    role_arn = each.value.role != null ? each.value.role.arn : module.failure_schedule_role[each.key].arn
    input    = "{\"ClientToken\":\"<aws.scheduler.execution-id>\",\"ExperimentTemplateId\":\"${aws_fis_experiment_template.this[each.key].id}\"}"

    retry_policy {
      maximum_event_age_in_seconds = 60
      maximum_retry_attempts       = 0
    }
  }
}
