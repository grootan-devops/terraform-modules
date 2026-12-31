resource "aws_batch_scheduling_policy" "this" {
  for_each = var.scheduling_policies

  name = "${local.rendered_name}-${each.key}"
  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  fair_share_policy {
    share_decay_seconds = each.value.decay_seconds
    compute_reservation = each.value.reserve_percent

    dynamic "share_distribution" {
      for_each = each.value.weights

      content {
        share_identifier = share_distribution.key
        weight_factor    = share_distribution.value
      }
    }
  }
}

resource "aws_batch_job_queue" "this" {
  for_each = var.job_queues

  name                  = "${local.rendered_name}-${each.key}"
  state                 = each.value.enabled ? "ENABLED" : "DISABLED"
  priority              = each.value.priority
  scheduling_policy_arn = each.value.scheduling_policy == null ? null : aws_batch_scheduling_policy.this[each.value.scheduling_policy].arn
  tags                  = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "compute_environment_order" {
    for_each = each.value.compute_environments

    content {
      order               = compute_environment_order.key
      compute_environment = aws_batch_compute_environment.this[compute_environment_order.value].arn
    }
  }

  dynamic "job_state_time_limit_action" {
    for_each = each.value.cancel_stuck_after

    content {
      action           = "CANCEL"
      state            = "RUNNABLE"
      reason           = local.stuck_reasons[job_state_time_limit_action.key]
      max_time_seconds = job_state_time_limit_action.value
    }
  }

  depends_on = [aws_eks_access_policy_association.this]
}
