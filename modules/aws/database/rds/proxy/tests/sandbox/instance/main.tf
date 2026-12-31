terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "engine" {
  description = "mariadb or sqlserver-ex."
  type        = string
  nullable    = false
}

variable "name_prefix" {
  description = "Name of the instance."
  type        = string
  nullable    = false
}

variable "subnet_ids" {
  description = "Subnets for the instance."
  type        = list(string)
  nullable    = false
}

variable "security_group_ids" {
  description = "Security groups for the instance."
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

#trivy:ignore:AWS-0077
#trivy:ignore:AWS-0080
#trivy:ignore:AWS-0133
#trivy:ignore:AWS-0176
#trivy:ignore:AWS-0177
resource "aws_db_instance" "this" {
  identifier                 = var.name_prefix
  engine                     = var.engine
  license_model              = var.engine == "mariadb" ? null : "license-included"
  instance_class             = "db.t3.small"
  allocated_storage          = 20
  storage_type               = "gp3"
  storage_encrypted          = var.engine == "mariadb"
  username                   = "app"
  password_wo                = ephemeral.aws_secretsmanager_random_password.this.random_password
  password_wo_version        = 1
  db_subnet_group_name       = aws_db_subnet_group.this.name
  vpc_security_group_ids     = var.security_group_ids
  auto_minor_version_upgrade = true
  copy_tags_to_snapshot      = true
  backup_retention_period    = 0
  skip_final_snapshot        = true
}

output "id" {
  description = "Identifier of the instance."
  type        = string
  value       = aws_db_instance.this.identifier
}
