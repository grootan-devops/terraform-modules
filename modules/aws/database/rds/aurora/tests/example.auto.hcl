override_resource {
  target = module.ledger_database.aws_rds_cluster.this
  values = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-ledger", cluster_resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ", engine_version_actual = "16.11-limitless" }
}
