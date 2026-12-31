resource "aws_iam_group_policy" "this" {
  for_each = var.inline_policies

  name   = each.key
  group  = aws_iam_group.this.name
  policy = local.policy_documents[each.key]

  lifecycle {
    precondition {
      condition     = local.inline_policy_characters <= 5120
      error_message = "inline_policies have ${local.inline_policy_characters} characters together, without white space. Allowed: at most 5,120. Put some in a managed policy and attach it with managed_policy_arns."
    }
  }
}

resource "aws_iam_group_policy_attachment" "this" {
  count = length(var.managed_policy_arns)

  group      = aws_iam_group.this.name
  policy_arn = var.managed_policy_arns[count.index]

  lifecycle {
    precondition {
      condition     = split(":", var.managed_policy_arns[count.index])[1] == data.aws_partition.current.partition
      error_message = "managed_policy_arns has ${var.managed_policy_arns[count.index]}. It must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}
