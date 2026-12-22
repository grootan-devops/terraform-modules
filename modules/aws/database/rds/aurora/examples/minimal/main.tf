terraform {
  required_version = ">= 1.11.0"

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
  description = "ARN of a customer managed symmetric key in us-east-1 with the key policy statements from the module README (KP1 for the deploy role, KP2 for /aws/rds/cluster/orders-dev-ledger/postgresql and /iam-db-auth-error)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs in at least two AZs of one VPC, keyed by a stable label."
  type        = map(string)
}

variable "database_security_group_id" {
  description = "Caller-owned security group that allows PostgreSQL (5432) from the application only."
  type        = string
}

# Aurora PostgreSQL Serverless v2 (0.5 to 16 ACUs), a writer and a reader in two AZs, RDS-managed
# master password, IAM auth, TLS enforced, 7-day backups, deletion protection, logs and monitoring.
module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  # aws.secondary serves global secondaries only; without them it maps to the default provider.
  providers = {
    aws           = aws
    aws.secondary = aws
  }

  application = "orders"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = var.kms_key_arn

  network = {
    subnets            = var.private_subnet_ids
    security_group_ids = [var.database_security_group_id]
  }

  database = { engine_version = "16.4" }
}

output "endpoint" {
  description = "Writer endpoint."
  value       = module.aurora.endpoint
}

output "master_user_secret_arn" {
  description = "Secrets Manager secret with the master user credentials."
  value       = module.aurora.master_user_secret_arn
}
