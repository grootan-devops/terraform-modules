resource "aws_batch_compute_environment" "this" {
  for_each = var.compute_environments

  name         = "${local.rendered_name}-${each.key}"
  type         = "MANAGED"
  state        = each.value.state
  service_role = each.value.service_role_arn

  compute_resources {
    type               = each.value.fargate_spot ? "FARGATE_SPOT" : "FARGATE"
    max_vcpus          = each.value.max_vcpus
    subnets            = each.value.subnets
    security_group_ids = each.value.security_group_ids
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
