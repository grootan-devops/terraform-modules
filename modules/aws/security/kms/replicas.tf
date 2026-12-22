# One replica key and alias per var.replicas entry. The region argument places each one, so the caller
# passes no second provider.
resource "aws_kms_replica_key" "this" {
  for_each = var.replicas

  region                             = each.value.region
  primary_key_arn                    = aws_kms_key.this.arn
  description                        = each.value.description != null ? each.value.description : local.description
  enabled                            = each.value.enabled
  deletion_window_in_days            = each.value.deletion_window_in_days
  bypass_policy_lockout_safety_check = each.value.bypass_policy_lockout_safety_check
  policy                             = local.replica_policies[each.key]

  tags = merge(var.tags, each.value.tags, local.governance_tags, {
    Name = "${local.rendered_name}-${each.key}"
  })

  lifecycle {
    precondition {
      condition     = each.value.region != data.aws_region.current[0].region
      error_message = "replicas[\"${each.key}\"].region (${each.value.region}) must differ from the primary key's Region (${data.aws_region.current[0].region})."
    }
  }
}

resource "aws_kms_alias" "replica" {
  for_each = var.replicas

  region        = each.value.region
  name          = aws_kms_alias.this.name
  target_key_id = aws_kms_replica_key.this[each.key].key_id
}
