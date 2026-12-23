resource "aws_secretsmanager_secret_policy" "this" {
  count = length(var.reader_arns) + length(var.writer_arns) + length(var.policy_statements) > 0 ? 1 : 0

  secret_arn          = aws_secretsmanager_secret.this.arn
  policy              = local.secret_policy
  block_public_policy = true

  lifecycle {
    precondition {
      condition     = var.encryption == "customer_key" || length(local.other_account_arns) == 0
      error_message = "Another account can read a secret only with encryption customer_key: AWS does not share its own key. ARNs of other accounts: ${join(", ", local.other_account_arns)}."
    }

    precondition {
      condition     = length(local.secret_policy) <= 20480
      error_message = "The policy of the secret has ${length(local.secret_policy)} characters. AWS allows 20,480."
    }
  }
}
