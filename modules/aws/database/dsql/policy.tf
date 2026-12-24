resource "aws_dsql_cluster_policy" "this" {
  count = var.public_access && length(var.policy_statements) == 0 ? 0 : 1

  identifier = aws_dsql_cluster.this.identifier
  policy     = local.policy

  lifecycle {
    precondition {
      condition     = alltrue(flatten([for statement in values(var.policy_statements) : [for principal in statement.principals : principal == "*" || try(split(":", principal)[4] == data.aws_caller_identity.current.account_id, false)] if statement.effect == "Allow"]))
      error_message = "policy_statements with Allow take only roles and users of the account ${data.aws_caller_identity.current.account_id}. AWS does not let other accounts in with this policy: give them a role in this account. Got ${jsonencode({ for label, statement in var.policy_statements : label => statement.principals })}."
    }

    precondition {
      condition     = length(local.policy) <= 20480
      error_message = "The policy of the cluster has ${length(local.policy)} characters. AWS allows 20,480."
    }
  }

  depends_on = [aws_dsql_cluster_peering.this]
}
