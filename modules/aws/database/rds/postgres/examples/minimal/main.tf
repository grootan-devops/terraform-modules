terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy carries the statements in the module README (logs.us-east-1.amazonaws.com for /aws/rds/instance/orders-dev-ledger/postgresql and /upgrade, and the Terraform role)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Two or more private subnet IDs in one VPC, in at least two AZs."
  type        = list(string)
}

variable "database_security_group_id" {
  description = "Security group (sg-...) that admits PostgreSQL clients on 5432; not the VPC default group."
  type        = string
}

# Multi-AZ PostgreSQL 17 on gp3, RDS-managed master password, TLS only, deletion protection on,
# 7-day automated backups, postgresql and upgrade logs kept 90 days, Enhanced Monitoring every 60 s.
module "postgres" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/postgres?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = var.kms_key_arn

  network = {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [var.database_security_group_id]
  }

  database = {
    instance_class = "db.t4g.medium"
    engine_version = "17"
  }
}

output "endpoint" {
  description = "Connection endpoint (address:port)."
  value       = module.postgres.endpoint
}

output "master_user_secret_arn" {
  description = "Secrets Manager secret with the RDS-managed master credentials."
  value       = module.postgres.master_user_secret_arn
}
