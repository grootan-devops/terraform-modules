resource "aws_docdb_cluster_instance" "this" {
  for_each = local.instances

  identifier         = each.value
  cluster_identifier = aws_docdb_cluster.this.id
  engine             = aws_docdb_cluster.this.engine
  # Read through the orderable lookup so the class check runs before any instance.
  instance_class    = data.aws_docdb_orderable_db_instance.this.instance_class
  apply_immediately = var.maintenance.apply_immediately

  tags = merge(local.tags, { Name = each.value })
}
