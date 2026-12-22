resource "aws_rds_cluster_role_association" "this" {
  for_each = var.associated_roles

  db_cluster_identifier = aws_rds_cluster.this.id
  role_arn              = each.value.role_arn
  feature_name          = each.value.feature_name

  lifecycle {
    # V26 (account part)
    precondition {
      condition     = split(":", each.value.role_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "associated_roles.${each.key}.role_arn ${each.value.role_arn} is in account ${split(":", each.value.role_arn)[4]}. Allowed: a role in the cluster's account ${data.aws_caller_identity.current.account_id}."
    }
  }
}
