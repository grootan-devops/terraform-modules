resource "aws_iam_role" "this" {
  name                  = local.role_name
  path                  = var.path
  description           = var.description
  assume_role_policy    = local.assume_role_policy
  max_session_duration  = var.max_session_duration
  permissions_boundary  = var.permissions_boundary_arn
  force_detach_policies = false
  tags                  = local.tags

  lifecycle {
    precondition {
      condition     = alltrue([for key, arn in var.managed_policy_arns : split(":", arn)[1] == data.aws_partition.current.partition])
      error_message = "managed_policy_arns must be in the current partition ${data.aws_partition.current.partition}. Other partition: ${join(", ", [for key, arn in var.managed_policy_arns : key if split(":", arn)[1] != data.aws_partition.current.partition])}."
    }

    precondition {
      condition     = var.permissions_boundary_arn == null ? true : split(":", var.permissions_boundary_arn)[1] == data.aws_partition.current.partition
      error_message = "permissions_boundary_arn ${coalesce(var.permissions_boundary_arn, "null")} must be in the current partition ${data.aws_partition.current.partition}."
    }

    precondition {
      condition     = alltrue([for service in var.trusted_services : !endswith(service, ".amazonaws.com.cn") || data.aws_partition.current.partition == "aws-cn"])
      error_message = "trusted_services ending in .amazonaws.com.cn are valid only in the aws-cn partition; the current partition is ${data.aws_partition.current.partition}. Got: ${join(", ", [for service in var.trusted_services : service if endswith(service, ".amazonaws.com.cn")])}."
    }

    precondition {
      condition     = alltrue(flatten([for service, condition in var.trust_conditions : [for arn in condition.source_arns : split(":", arn)[1] == data.aws_partition.current.partition if arn != null]]))
      error_message = "trust_conditions source_arns must be in the current partition ${data.aws_partition.current.partition}. Other partition: ${join(", ", flatten([for service, condition in var.trust_conditions : [for arn in condition.source_arns : "${service}=${arn}" if arn != null && try(split(":", arn)[1] != data.aws_partition.current.partition, false)]]))}."
    }
  }
}

resource "aws_iam_role_policy" "this" {
  for_each = var.inline_policies

  name   = each.key
  role   = aws_iam_role.this.name
  policy = each.value
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = var.managed_policy_arns

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_iam_role_policies_exclusive" "this" {
  role_name    = aws_iam_role.this.name
  policy_names = [for policy in aws_iam_role_policy.this : policy.name]
}

resource "aws_iam_role_policy_attachments_exclusive" "this" {
  role_name   = aws_iam_role.this.name
  policy_arns = [for attachment in aws_iam_role_policy_attachment.this : attachment.policy_arn]
}
