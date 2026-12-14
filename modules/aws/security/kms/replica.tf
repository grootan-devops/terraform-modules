# Optional multi-Region replica. The Region comes from the caller's aws.replica provider.
# Remove a replica by setting replica.create = false first; remove the provider mapping only afterwards.

resource "aws_kms_replica_key" "this" {
  count    = var.replica.create ? 1 : 0
  provider = aws.replica

  primary_key_arn                    = aws_kms_key.this.arn
  description                        = var.replica.description != null ? var.replica.description : local.description
  deletion_window_in_days            = var.replica.deletion_window_in_days
  bypass_policy_lockout_safety_check = false
  policy                             = local.policy["replica"]

  tags = merge(local.tags, {
    Name = "${local.rendered_name}-replica"
  })

  lifecycle {
    precondition {
      condition     = data.aws_region.replica[0].region != data.aws_region.primary[0].region
      error_message = "The aws.replica provider Region (${data.aws_region.replica[0].region}) must differ from the primary Region (${data.aws_region.primary[0].region})."
    }
  }
}

resource "aws_kms_alias" "replica" {
  count    = var.replica.create ? 1 : 0
  provider = aws.replica

  name          = local.alias_name
  target_key_id = aws_kms_replica_key.this[0].key_id
}
