resource "aws_batch_job_queue" "this" {
  for_each = var.job_queues

  name     = "${local.rendered_name}-${each.key}"
  state    = each.value.state
  priority = each.value.priority

  scheduling_policy_arn = each.value.scheduling_policy_key == null ? null : aws_batch_scheduling_policy.this[each.value.scheduling_policy_key].arn

  dynamic "compute_environment_order" {
    for_each = { for index, key in each.value.compute_environment_keys : tostring(index) => key }
    content {
      order               = tonumber(compute_environment_order.key)
      compute_environment = aws_batch_compute_environment.this[compute_environment_order.value].arn
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
