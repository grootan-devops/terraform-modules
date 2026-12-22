# The key carries no inline policy: aws_kms_key_policy.this owns it. Until that resource is applied the
# key has the AWS default policy, which trusts only the account root.
resource "aws_kms_key" "this" {
  description                        = local.description
  key_usage                          = var.key_usage
  customer_master_key_spec           = var.key_spec
  is_enabled                         = var.enabled
  multi_region                       = var.multi_region
  custom_key_store_id                = var.custom_key_store_id
  xks_key_id                         = var.xks_key_id
  deletion_window_in_days            = var.deletion_window_in_days
  enable_key_rotation                = local.rotation_enabled ? true : null
  rotation_period_in_days            = local.rotation_enabled ? var.rotation.period_in_days : null
  bypass_policy_lockout_safety_check = var.bypass_policy_lockout_safety_check
  tags                               = local.tags

  timeouts {
    create = var.create_timeout
  }
}
