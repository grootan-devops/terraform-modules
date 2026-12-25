resource "aws_scheduler_schedule_group" "this" {
  count = length(var.schedules) > 0 ? 1 : 0

  name = local.schedule_group
  tags = local.tags
}

resource "aws_scheduler_schedule" "this" {
  for_each = var.schedules

  name                         = each.key
  group_name                   = aws_scheduler_schedule_group.this[0].name
  description                  = "Starts ${local.rendered_name}-${each.value.job_definition}."
  schedule_expression          = each.value.expression
  schedule_expression_timezone = each.value.timezone
  state                        = each.value.enabled ? "ENABLED" : "DISABLED"
  kms_key_arn                  = var.kms_key_arn

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:${local.partition}:scheduler:::aws-sdk:batch:submitJob"
    role_arn = module.start_role[0].arn
    input    = jsonencode({ for key, value in local.schedule_inputs[each.key] : key => value if value != null })

    retry_policy {
      maximum_event_age_in_seconds = each.value.retry.max_age_seconds
      maximum_retry_attempts       = each.value.retry.max_attempts
    }

    dynamic "dead_letter_config" {
      for_each = var.dead_letter_queue[*]

      content {
        arn = dead_letter_config.value.arn
      }
    }
  }
}
