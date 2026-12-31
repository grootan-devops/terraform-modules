resource "aws_ssm_maintenance_window" "this" {
  for_each = var.maintenance_windows

  name                       = "${local.rendered_name}-${each.key}"
  description                = each.value.description
  enabled                    = each.value.enabled
  schedule                   = each.value.schedule
  schedule_timezone          = each.value.timezone
  schedule_offset            = each.value.offset_days
  start_date                 = each.value.start_date
  end_date                   = each.value.end_date
  duration                   = each.value.duration_hours
  cutoff                     = each.value.cutoff_hours
  allow_unassociated_targets = false
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_ssm_maintenance_window_target" "this" {
  for_each = { for key, window in var.maintenance_windows : key => window if window.targets != null }

  window_id     = aws_ssm_maintenance_window.this[each.key].id
  name          = "${local.rendered_name}-${each.key}"
  description   = substr("Nodes of the maintenance window ${local.rendered_name}-${each.key}.", 0, 128)
  resource_type = each.value.targets.resource_group == null ? "INSTANCE" : "RESOURCE_GROUP"

  dynamic "targets" {
    for_each = local.window_targets[each.key]

    content {
      key    = targets.value.key
      values = targets.value.values
    }
  }
}

resource "aws_ssm_maintenance_window_task" "this" {
  for_each = local.window_tasks

  window_id        = aws_ssm_maintenance_window.this[each.value.window].id
  name             = "${local.rendered_name}-${each.value.name}"
  description      = each.value.description
  task_type        = each.value.type
  task_arn         = local.document_names[coalesce(each.value.document, each.value.runbook)]
  priority         = each.value.priority
  service_role_arn = local.window_role_arn
  cutoff_behavior  = each.value.cancel_at_cutoff ? "CANCEL_TASK" : "CONTINUE_TASK"
  max_concurrency  = each.value.with_targets ? each.value.max_concurrency : null
  max_errors       = each.value.with_targets ? each.value.max_errors : null

  dynamic "targets" {
    for_each = each.value.with_targets ? [each.value.window] : []

    content {
      key    = "WindowTargetIds"
      values = [aws_ssm_maintenance_window_target.this[targets.value].id]
    }
  }

  task_invocation_parameters {
    dynamic "run_command_parameters" {
      for_each = each.value.type == "RUN_COMMAND" ? [each.value] : []

      content {
        document_version     = run_command_parameters.value.document_version
        timeout_seconds      = run_command_parameters.value.timeout_seconds
        output_s3_bucket     = try(run_command_parameters.value.output.bucket_name, null)
        output_s3_key_prefix = try(run_command_parameters.value.output.prefix, null)

        dynamic "parameter" {
          for_each = run_command_parameters.value.parameters

          content {
            name   = parameter.key
            values = parameter.value
          }
        }

        dynamic "cloudwatch_config" {
          for_each = module.task_log_group

          content {
            cloudwatch_log_group_name = cloudwatch_config.value.name
            cloudwatch_output_enabled = true
          }
        }
      }
    }

    dynamic "automation_parameters" {
      for_each = each.value.type == "AUTOMATION" ? [each.value] : []

      content {
        document_version = automation_parameters.value.document_version

        dynamic "parameter" {
          for_each = merge(local.automation_role_in_use ? { AutomationAssumeRole = [local.automation_role_arn] } : {}, automation_parameters.value.parameters)

          content {
            name   = parameter.key
            values = parameter.value
          }
        }
      }
    }
  }

  depends_on = [module.window_role, module.automation_role]
}

module "task_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.task_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-tasks"
  tags              = var.tags
  log_group_name    = "/aws/ssm/${local.rendered_name}/tasks"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.task_logs.retention_in_days
}
