resource "aws_iam_role" "execution" {
  name = local.execution_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowEcsTasks"
        Effect    = "Allow"
        Principal = { Service = "ecs-tasks.amazonaws.com" }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
    ]
  })

  tags = merge(local.tags, { Name = local.execution_role_name })
}

resource "aws_iam_role_policy" "execution" {
  name   = "${local.rendered_name}-batch-exec"
  role   = aws_iam_role.execution.id
  policy = local.execution_policy
}
