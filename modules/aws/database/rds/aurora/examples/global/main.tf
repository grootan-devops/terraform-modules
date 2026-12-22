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

# Serves every secondary Region: each secondary resource sets its own region argument, so this
# configuration only selects the credentials. It must reach the primary's account.
provider "aws" {
  alias  = "secondary"
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "Customer managed symmetric key in us-east-1 with the README statements KP1 to KP4."
  type        = string
}

variable "secondary_kms_key_arn" {
  description = "Customer managed symmetric key in us-west-2, same account, with KP1, KP2 (logs.us-west-2 for /aws/rds/cluster/orders-prod-ledger-us-west-2/<type>) and KP4."
  type        = string
}

variable "private_subnet_ids" {
  description = "us-east-1 private subnet IDs in at least two AZs of one VPC, keyed by a stable label."
  type        = map(string)
}

variable "secondary_private_subnet_ids" {
  description = "us-west-2 private subnet IDs in at least two AZs of one VPC, keyed by a stable label."
  type        = map(string)
}

variable "database_security_group_id" {
  description = "us-east-1 security group that allows PostgreSQL (5432) from the application only."
  type        = string
}

variable "secondary_database_security_group_id" {
  description = "us-west-2 security group that allows PostgreSQL (5432) from the application only."
  type        = string
}

variable "master_password" {
  description = "Master password, write-only (never stored in plan or state). Secrets Manager managed passwords are not supported for global databases."
  type        = string
  ephemeral   = true
  sensitive   = true
}

# Aurora PostgreSQL global database: the primary in us-east-1 (writer and reader), the global cluster
# created from it, and a read-only secondary with two instances in us-west-2.
module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  providers = {
    aws           = aws
    aws.secondary = aws.secondary
  }

  application = "orders"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = var.kms_key_arn

  network = {
    subnets            = var.private_subnet_ids
    security_group_ids = [var.database_security_group_id]
  }

  database           = { engine_version = "16.4" }
  master_user        = { manage_password = false, password_wo_version = 1 }
  master_password_wo = var.master_password
  capacity           = { instance_class = "db.r6g.large" }

  global = {
    cluster = "create"
    secondaries = [
      {
        region      = "us-west-2"
        kms_key_arn = var.secondary_kms_key_arn
        network = {
          subnets            = var.secondary_private_subnet_ids
          security_group_ids = [var.secondary_database_security_group_id]
        }
        instance_count = 2
      },
    ]
  }
}

output "global_endpoint" {
  description = "Global writer endpoint; it follows the primary across switchovers and failovers."
  value       = module.aurora.global_endpoint
}

output "regional_endpoints" {
  description = "Writer and reader endpoints per Region."
  value       = module.aurora.regional_endpoints
}
