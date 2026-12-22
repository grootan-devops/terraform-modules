resource "aws_dynamodb_resource_policy" "this" {
  count = local.create_policy ? 1 : 0

  resource_arn = aws_dynamodb_table.this.arn
  policy       = local.policy

  lifecycle {
    # L1
    precondition {
      condition     = alltrue([for arn in values(local.policy_role_arns) : split(":", arn)[4] == data.aws_caller_identity.current.account_id])
      error_message = "Role ARNs ${jsonencode({ for label, arn in local.policy_role_arns : label => arn if split(":", arn)[4] != data.aws_caller_identity.current.account_id })} are not in account ${data.aws_caller_identity.current.account_id}. Allowed: roles in the caller's account; cross-account principals are deferred to Wave 6."
    }
    # L2
    precondition {
      condition     = alltrue([for arn in values(local.policy_role_arns) : split(":", arn)[1] == data.aws_partition.current.partition])
      error_message = "Role ARNs ${jsonencode({ for label, arn in local.policy_role_arns : label => arn if split(":", arn)[1] != data.aws_partition.current.partition })} are not in partition ${data.aws_partition.current.partition}. Allowed: roles in the caller's partition."
    }
    # L3: AWS limits a resource-based policy to 20 KB, whitespace included.
    precondition {
      condition     = length(local.policy) <= 20000
      error_message = "The table resource-based policy has ${length(local.policy)} characters. Allowed: at most 20000 (AWS limit 20 KB). Use fewer reader_role_arns or writer_role_arns, or fewer indexes."
    }
  }
}
