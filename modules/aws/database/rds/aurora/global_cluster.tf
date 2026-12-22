resource "aws_rds_global_cluster" "this" {
  count = var.global.cluster == "create" ? 1 : 0

  global_cluster_identifier = local.global_cluster_identifier
  # The global cluster inherits engine, version and encryption from the primary, so turning global
  # on for an existing cluster never replaces it.
  source_db_cluster_identifier = aws_rds_cluster.this.arn
  # Required with source_db_cluster_identifier: destroy first removes the members from the global cluster.
  force_destroy       = true
  deletion_protection = var.protection.deletion_protection

  tags = merge(local.tags, { Name = local.global_cluster_identifier })
}
