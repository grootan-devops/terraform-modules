run "mysql" {
  override_resource {
    target = aws_rds_cluster.this
    values = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:aurora-sbx-dev-it", cluster_resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ", engine_version_actual = "8.0.mysql_aurora.3.10.0" }
  }
}
