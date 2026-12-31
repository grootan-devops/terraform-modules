resource "aws_glue_workflow" "this" {
  for_each = var.workflows

  name                   = "${local.rendered_name}-${each.key}"
  description            = each.value.description
  max_concurrent_runs    = each.value.concurrent_runs
  default_run_properties = each.value.properties
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_glue_trigger" "this" {
  for_each = var.triggers

  name              = "${local.rendered_name}-${each.key}"
  type              = local.trigger_types[each.key]
  schedule          = each.value.schedule
  workflow_name     = each.value.workflow == null ? null : aws_glue_workflow.this[each.value.workflow].name
  enabled           = each.value.enabled && local.trigger_types[each.key] != "ON_DEMAND"
  start_on_creation = contains(["SCHEDULED", "CONDITIONAL"], local.trigger_types[each.key]) && each.value.enabled ? true : null
  tags              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "actions" {
    for_each = each.value.jobs

    content {
      job_name  = aws_glue_job.this[actions.value].name
      arguments = each.value.arguments
    }
  }

  dynamic "actions" {
    for_each = each.value.crawlers

    content {
      crawler_name = aws_glue_crawler.this[actions.value].name
    }
  }

  dynamic "event_batching_condition" {
    for_each = each.value.event == null ? [] : [each.value.event]

    content {
      batch_size   = event_batching_condition.value.batch_size
      batch_window = event_batching_condition.value.batch_window_seconds
    }
  }

  dynamic "predicate" {
    for_each = each.value.after == null ? [] : [each.value.after]

    content {
      logical = predicate.value.any ? "ANY" : "AND"

      dynamic "conditions" {
        for_each = predicate.value.jobs

        content {
          job_name = aws_glue_job.this[conditions.value].name
          state    = predicate.value.state
        }
      }

      dynamic "conditions" {
        for_each = predicate.value.crawlers

        content {
          crawler_name = aws_glue_crawler.this[conditions.value].name
          crawl_state  = predicate.value.state
        }
      }
    }
  }
}
