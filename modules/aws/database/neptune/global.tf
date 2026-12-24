resource "aws_neptune_global_cluster" "this" {
  count = var.global.create ? 1 : 0

  global_cluster_identifier    = "${local.cluster_name}-global"
  source_db_cluster_identifier = aws_neptune_cluster.this.arn
  deletion_protection          = var.deletion_protection
}

check "global" {
  assert {
    condition     = var.global.id == null ? var.global.create || coalesce(aws_neptune_cluster.this.global_cluster_identifier, "none") == "none" : aws_neptune_cluster.this.global_cluster_identifier == var.global.id
    error_message = "The cluster ${local.cluster_name} is in the global database \"${coalesce(aws_neptune_cluster.this.global_cluster_identifier, "none")}\", and global.id is \"${coalesce(var.global.id, "none")}\". Terraform changes nothing here: a running cluster cannot join, and leaves only by hand. See the README."
  }
}
