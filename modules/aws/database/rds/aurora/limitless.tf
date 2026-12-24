resource "aws_rds_shard_group" "this" {
  count = var.limitless == null ? 0 : 1

  db_cluster_identifier     = aws_rds_cluster.this.id
  db_shard_group_identifier = local.cluster_name
  min_acu                   = var.limitless.min_capacity
  max_acu                   = var.limitless.max_capacity
  compute_redundancy        = var.limitless.standby_copies
  publicly_accessible       = var.public_access
  tags                      = local.tags

  lifecycle {
    ignore_changes = [publicly_accessible]

    postcondition {
      condition     = self.publicly_accessible == var.public_access
      error_message = "public_access of a Limitless Database is ${self.publicly_accessible} and cannot change. Keep it: another value would delete all instances and make them again."
    }
  }

  depends_on = [aws_rds_cluster_role_association.this]
}
