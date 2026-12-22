# PutResourcePolicy replaces any existing policy, so statements added outside Terraform are reverted.
resource "aws_secretsmanager_secret_policy" "this" {
  for_each = length(var.reader_role_arns) == 0 ? toset([]) : toset(["this"])

  secret_arn          = aws_secretsmanager_secret.this.arn
  policy              = local.reader_policy
  block_public_policy = true

  lifecycle {
    precondition {
      condition = alltrue([
        for arn in values(var.reader_role_arns) :
        split(":", arn)[1] == data.aws_partition.current.partition && split(":", arn)[4] == data.aws_caller_identity.current.account_id
      ])
      error_message = "reader_role_arns must name roles in account ${data.aws_caller_identity.current.account_id} and partition ${data.aws_partition.current.partition}; cross-account readers are not supported. Other: ${join(", ", [for key, arn in var.reader_role_arns : "${key}=${arn}" if !(split(":", arn)[1] == data.aws_partition.current.partition && split(":", arn)[4] == data.aws_caller_identity.current.account_id)])}."
    }
    precondition {
      condition     = length(local.reader_policy) <= 20480
      error_message = "The reader resource policy is ${length(local.reader_policy)} characters. Allowed: at most 20480 (PutResourcePolicy limit). List fewer reader_role_arns."
    }
  }
}
