resource "aws_iam_role_policy" "this" {
  for_each = var.inline_policies

  name   = each.key
  role   = aws_iam_role.this.name
  policy = local.policy_documents.inline[each.key]

  lifecycle {
    precondition {
      condition     = local.inline_policy_characters <= 10240
      error_message = "inline_policies have ${local.inline_policy_characters} characters together, without white space. Allowed: at most 10,240. Move some to managed_policies."
    }
  }
}

resource "aws_iam_policy" "this" {
  for_each = var.managed_policies

  name        = local.managed_policy_names[each.key]
  path        = each.value.path != null ? each.value.path : var.path
  description = each.value.description
  policy      = local.policy_documents.managed[each.key]
  tags        = merge(local.tags, { Name = local.managed_policy_names[each.key] })

  lifecycle {
    precondition {
      condition     = length(replace(local.policy_documents.managed[each.key], "/\\s/", "")) <= 6144
      error_message = "managed_policies[\"${each.key}\"] has ${length(replace(local.policy_documents.managed[each.key], "/\\s/", ""))} characters, without white space. Allowed: at most 6,144. Split it into two entries."
    }
  }
}

resource "aws_iam_role_policy_attachment" "created" {
  for_each = var.managed_policies

  role       = aws_iam_role.this.name
  policy_arn = aws_iam_policy.this[each.key].arn
}

resource "aws_iam_role_policy_attachment" "this" {
  count = length(var.managed_policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = var.managed_policy_arns[count.index]

  lifecycle {
    precondition {
      condition     = split(":", var.managed_policy_arns[count.index])[1] == data.aws_partition.current.partition
      error_message = "managed_policy_arns has ${var.managed_policy_arns[count.index]}. It must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}
