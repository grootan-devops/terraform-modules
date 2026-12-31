mock_provider "aws" {
  mock_resource "aws_rds_cluster" {
    defaults = { id = "proxy-sbx-dev-it", cluster_resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
  }
}

variables {
  name_prefix        = "proxy-sbx-dev-it"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  secret_arn         = "arn:aws:secretsmanager:us-east-1:111122223333:secret:proxy-sbx-dev-user-AbCdEf"
}

run "database" {
  command = apply

  assert {
    condition     = output.cluster_id == "proxy-sbx-dev-it" && output.cluster_resource_id == "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" && length(aws_rds_cluster_instance.this) == 2 && aws_rds_cluster.this.iam_database_authentication_enabled
    error_message = "The helper must make a cluster with two instances and IAM login."
  }

  assert {
    condition     = aws_rds_cluster.this.master_password == null && aws_secretsmanager_secret_version.this.secret_string == null
    error_message = "The state must have no password."
  }
}
