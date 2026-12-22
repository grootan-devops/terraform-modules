resource "aws_ecs_task_definition" "this" {
  for_each = var.services

  family                   = "${local.rendered_name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = tostring(each.value.task.cpu)
  memory                   = tostring(each.value.task.memory)
  execution_role_arn       = aws_iam_role.execution[each.key].arn
  task_role_arn            = aws_iam_role.task[each.key].arn
  container_definitions    = local.container_definitions[each.key]

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = each.value.task.architecture
  }

  ephemeral_storage {
    size_in_gib = each.value.task.ephemeral_storage_gib
  }

  # Every change makes a new revision. Old revisions stay active so a rollback can use them (D6).
  skip_destroy = true

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
