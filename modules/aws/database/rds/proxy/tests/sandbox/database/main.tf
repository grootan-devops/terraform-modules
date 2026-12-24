terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "name_prefix" {
  description = "Name of the cluster, and first part of the names of its instances."
  type        = string
  nullable    = false
}

variable "subnet_ids" {
  description = "Subnets for the cluster."
  type        = list(string)
  nullable    = false
}

variable "security_group_ids" {
  description = "Security groups for the cluster."
  type        = list(string)
  nullable    = false
}

variable "secret_arn" {
  description = "Secret that gets a user name and a password, so that the proxy can read it."
  type        = string
  nullable    = false
}

ephemeral "aws_secretsmanager_random_password" "this" {
  exclude_punctuation = true
}

resource "aws_secretsmanager_secret_version" "this" {
  secret_id                = var.secret_arn
  secret_string_wo         = jsonencode({ username = "app", password = ephemeral.aws_secretsmanager_random_password.this.random_password })
  secret_string_wo_version = 1
}

resource "aws_db_subnet_group" "this" {
  name       = var.name_prefix
  subnet_ids = var.subnet_ids
}

#trivy:ignore:AWS-0079
#trivy:ignore:AWS-0343
resource "aws_rds_cluster" "this" {
  cluster_identifier                  = var.name_prefix
  engine                              = "aurora-postgresql"
  master_username                     = "app"
  master_password_wo                  = ephemeral.aws_secretsmanager_random_password.this.random_password
  master_password_wo_version          = 1
  db_subnet_group_name                = aws_db_subnet_group.this.name
  vpc_security_group_ids              = var.security_group_ids
  iam_database_authentication_enabled = true
  storage_encrypted                   = true
  backup_retention_period             = 5
  skip_final_snapshot                 = true
  copy_tags_to_snapshot               = true

  serverlessv2_scaling_configuration {
    min_capacity = 0.5
    max_capacity = 1
  }
}

#trivy:ignore:AWS-0133
resource "aws_rds_cluster_instance" "this" {
  for_each = toset(["a", "b"])

  identifier         = "${var.name_prefix}-${each.key}"
  cluster_identifier = aws_rds_cluster.this.id
  engine             = aws_rds_cluster.this.engine
  instance_class     = "db.serverless"
}

output "cluster_id" {
  description = "Identifier of the cluster, known when both instances exist."
  type        = string
  value       = aws_rds_cluster.this.id
  depends_on  = [aws_rds_cluster_instance.this]
}

output "cluster_resource_id" {
  description = "ID of the cluster that starts with cluster-."
  type        = string
  value       = aws_rds_cluster.this.cluster_resource_id
}
