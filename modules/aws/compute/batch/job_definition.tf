resource "aws_batch_job_definition" "this" {
  for_each = var.job_definitions

  name                  = "${local.rendered_name}-${each.key}"
  type                  = "container"
  platform_capabilities = ["FARGATE"]
  propagate_tags        = true
  container_properties  = local.container_properties[each.key]

  retry_strategy {
    attempts = each.value.retry_attempts
  }

  timeout {
    attempt_duration_seconds = each.value.timeout_seconds
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
