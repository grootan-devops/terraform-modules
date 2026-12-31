resource "aws_kms_key_policy" "this" {
  key_id                             = aws_kms_key.this.key_id
  policy                             = local.policy
  bypass_policy_lockout_safety_check = var.bypass_policy_lockout_safety_check

  lifecycle {
    precondition {
      condition     = length(local.foreign_principal_arns) == 0
      error_message = "administrator_arns, key_user_arns, decrypt_only_arns and grant_user_arns must be in account ${data.aws_caller_identity.current.account_id} and partition ${data.aws_partition.current.partition}. Use key_policy_statements for another account. Rejected: ${join(", ", local.foreign_principal_arns)}."
    }
  }
}
