resource "aws_kms_key" "this" {
  description                        = local.description
  key_usage                          = var.key_usage
  customer_master_key_spec           = var.key_spec
  multi_region                       = var.multi_region
  deletion_window_in_days            = var.deletion_window_in_days
  enable_key_rotation                = local.rotation_enabled ? true : null
  rotation_period_in_days            = local.rotation_enabled ? var.rotation.period_in_days : null
  bypass_policy_lockout_safety_check = false
  policy                             = local.policy["primary"]
  tags                               = local.tags

  lifecycle {
    precondition {
      condition     = length(local.foreign_principal_arns) == 0
      error_message = "Role ARNs must be in account ${data.aws_caller_identity.current.account_id} and partition ${data.aws_partition.current.partition}; cross-account principals are not supported. Rejected: ${join(", ", local.foreign_principal_arns)}."
    }
  }
}

resource "aws_kms_alias" "this" {
  name          = local.alias_name
  target_key_id = aws_kms_key.this.key_id
}
