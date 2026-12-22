resource "aws_iam_user_policy" "this" {
  for_each = var.inline_policies

  name   = each.key
  user   = aws_iam_user.this.name
  policy = local.policy_documents[each.key]

  lifecycle {
    precondition {
      condition     = local.inline_policy_characters <= 2048
      error_message = "inline_policies have ${local.inline_policy_characters} characters together, without white space. Allowed: at most 2,048. Put them on a group, or attach a managed policy with managed_policy_arns."
    }
  }
}

resource "aws_iam_user_policy_attachment" "this" {
  count = length(var.managed_policy_arns)

  user       = aws_iam_user.this.name
  policy_arn = var.managed_policy_arns[count.index]

  lifecycle {
    precondition {
      condition     = split(":", var.managed_policy_arns[count.index])[1] == data.aws_partition.current.partition
      error_message = "managed_policy_arns has ${var.managed_policy_arns[count.index]}. It must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}
