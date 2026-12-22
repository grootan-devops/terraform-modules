# The replica is created in the Region of the aws.replica provider. The primary stays in
# security/kms; this module never changes it.
resource "aws_kms_replica_key" "this" {
  provider = aws.replica

  primary_key_arn                    = var.primary_key_arn
  description                        = local.description
  deletion_window_in_days            = var.deletion_window_in_days
  bypass_policy_lockout_safety_check = false
  policy                             = var.policy

  tags = local.tags

  lifecycle {
    precondition {
      condition     = split(":", var.primary_key_arn)[3] == data.aws_region.primary.name
      error_message = "primary_key_arn is in Region ${split(":", var.primary_key_arn)[3]}, but the default provider is in ${data.aws_region.primary.name}. Run this module with the primary Region as the default provider."
    }

    precondition {
      condition     = data.aws_region.replica.name != data.aws_region.primary.name
      error_message = "The aws.replica provider Region (${data.aws_region.replica.name}) must differ from the primary Region (${data.aws_region.primary.name})."
    }
  }
}

resource "aws_kms_alias" "replica" {
  provider = aws.replica

  name          = local.alias_name
  target_key_id = aws_kms_replica_key.this.key_id
}
