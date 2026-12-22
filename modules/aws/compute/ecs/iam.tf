resource "aws_iam_role" "execution" {
  for_each = var.services

  name = substr("${local.rendered_name}-${each.key}-exec", 0, 64)

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowEcsTasks"
        Effect    = "Allow"
        Principal = { Service = "ecs-tasks.amazonaws.com" }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
          ArnLike      = { "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*" }
        }
      },
    ]
  })

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}-exec" })
}

resource "aws_iam_role_policy" "execution" {
  for_each = var.services

  name   = "${local.rendered_name}-${each.key}-exec"
  role   = aws_iam_role.execution[each.key].id
  policy = local.task_execution_policy[each.key]
}

resource "aws_iam_role" "task" {
  for_each = var.services

  name = substr("${local.rendered_name}-${each.key}-task", 0, 64)

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowEcsTasks"
        Effect    = "Allow"
        Principal = { Service = "ecs-tasks.amazonaws.com" }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
          ArnLike      = { "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*" }
        }
      },
    ]
  })

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}-task" })
}

# The task role gets exec permissions only when exec is on, and the caller's inline JSON when set.
# Every other permission the application needs is the caller's to add.
resource "aws_iam_role_policy" "task" {
  for_each = {
    for key, service in var.services : key => service
    if service.exec || service.role.inline_policy_json != null
  }

  name = "${local.rendered_name}-${each.key}-task"
  role = aws_iam_role.task[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      each.value.exec ? jsondecode(local.task_exec_policy).Statement : [],
      each.value.role.inline_policy_json == null ? [] : try(jsondecode(each.value.role.inline_policy_json).Statement, []),
    )
  })
}
