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
  for_each = var.managed_policy_arns

  user       = aws_iam_user.this.name
  policy_arn = each.value

  lifecycle {
    precondition {
      condition     = split(":", each.value)[1] == data.aws_partition.current.partition
      error_message = "managed_policy_arns[\"${each.key}\"] is ${each.value}. It must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}

resource "aws_iam_user_policies_exclusive" "this" {
  count = var.remove_unlisted_inline_policies ? 1 : 0

  user_name    = aws_iam_user.this.name
  policy_names = setunion([for policy in aws_iam_user_policy.this : policy.name], var.keep_inline_policy_names)
}

resource "aws_iam_user_policy_attachments_exclusive" "this" {
  count = var.remove_unlisted_policy_attachments ? 1 : 0

  user_name   = aws_iam_user.this.name
  policy_arns = setunion([for attachment in aws_iam_user_policy_attachment.this : attachment.policy_arn], var.keep_policy_arns)

  lifecycle {
    precondition {
      condition     = alltrue([for arn in var.keep_policy_arns : split(":", arn)[1] == data.aws_partition.current.partition])
      error_message = "keep_policy_arns must be in the current partition ${data.aws_partition.current.partition}. Got: ${join(", ", var.keep_policy_arns)}."
    }
  }
}
