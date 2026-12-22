resource "aws_ecs_service" "this" {
  for_each = var.services

  name             = "${local.rendered_name}-${each.key}"
  cluster          = aws_ecs_cluster.this.id
  task_definition  = aws_ecs_task_definition.this[each.key].arn
  desired_count    = each.value.desired_count
  platform_version = each.value.platform_version

  enable_execute_command            = each.value.exec
  force_new_deployment              = true
  propagate_tags                    = "SERVICE"
  enable_ecs_managed_tags           = true
  health_check_grace_period_seconds = length(each.value.load_balancers) > 0 ? each.value.health_check_grace_period_seconds : null

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = each.value.network.subnet_ids
    security_groups  = [aws_security_group.this[each.key].id]
    assign_public_ip = false
  }

  dynamic "capacity_provider_strategy" {
    for_each = { for index, item in local.service_capacity_strategy[each.key] : tostring(index) => item }
    content {
      capacity_provider = capacity_provider_strategy.value.provider
      weight            = capacity_provider_strategy.value.weight
      base              = capacity_provider_strategy.value.base
    }
  }

  dynamic "load_balancer" {
    for_each = { for index, lb in each.value.load_balancers : tostring(index) => lb }
    content {
      target_group_arn = load_balancer.value.target_group_arn
      container_name   = load_balancer.value.container_name
      container_port   = load_balancer.value.container_port
    }
  }

  depends_on = [aws_ecs_cluster_capacity_providers.this]

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
