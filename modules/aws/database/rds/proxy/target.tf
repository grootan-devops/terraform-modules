resource "aws_db_proxy_target" "this" {
  db_proxy_name          = aws_db_proxy.this.name
  target_group_name      = aws_db_proxy_default_target_group.this.name
  db_instance_identifier = var.target.type == "instance" ? local.target_identifier : null
  db_cluster_identifier  = var.target.type == "cluster" ? local.target_identifier : null

  lifecycle {
    replace_triggered_by = [aws_db_proxy.this.id]
  }
}
