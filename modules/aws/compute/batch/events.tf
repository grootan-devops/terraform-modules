resource "aws_cloudwatch_event_rule" "start" {
  for_each = var.events

  name           = "${local.short_name}-batch-start-${each.key}"
  description    = "Starts ${local.rendered_name}-${each.value.job_definition}"
  event_bus_name = each.value.bus_name
  event_pattern  = each.value.pattern
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = local.tags
}

resource "aws_cloudwatch_event_target" "start" {
  for_each = var.events

  rule           = aws_cloudwatch_event_rule.start[each.key].name
  event_bus_name = each.value.bus_name
  target_id      = "job"
  arn            = aws_batch_job_queue.this[each.value.job_queue].arn
  role_arn       = module.start_role[0].arn
  input          = length(local.event_paths[each.key]) == 0 ? "{}" : null

  batch_target {
    job_name       = "${local.short_name}-${each.key}"
    job_definition = aws_batch_job_definition.this[each.value.job_definition].arn
    job_attempts   = each.value.attempts
    array_size     = each.value.array_size
  }

  dynamic "input_transformer" {
    for_each = length(local.event_paths[each.key]) == 0 ? [] : [local.event_paths[each.key]]

    content {
      input_paths    = input_transformer.value
      input_template = local.event_templates[each.key]
    }
  }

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
