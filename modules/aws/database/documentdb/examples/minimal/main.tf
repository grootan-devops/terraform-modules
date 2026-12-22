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
  description = "ARN of a customer managed symmetric key in us-east-1 with the key policy statements from the module README (KP1 for the deploy role, KP2 for /aws/docdb/orders-dev-catalog/audit)."
  type        = string
}

variable "vpc_id" {
  description = "VPC of the private subnets."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs in at least two AZs of the VPC."
  type        = list(string)
}

variable "master_password" {
  description = "Master user password. Ephemeral: never stored in plan or state. Keep it in Secrets Manager and pass it with TF_VAR_master_password."
  type        = string
  ephemeral   = true
  sensitive   = true
}

# Three db.r6g.large instances of DocumentDB 5.0.0, TLS 1.2 and later, audit log (DDL) to an
# encrypted log group, 7-day backups, deletion protection and a final snapshot. No client is allowed
# in until network.ingress_security_group_ids lists one.
module "documentdb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application     = "orders"
  environment     = "dev"
  name            = "catalog"
  kms_key_arn     = var.kms_key_arn
  engine_version  = "5.0.0"
  master_username = "docdbadmin"
  master_password = var.master_password

  network = {
    vpc_id     = var.vpc_id
    subnet_ids = var.private_subnet_ids
  }
}

output "endpoint" {
  description = "Cluster endpoint."
  value       = module.documentdb.endpoint
}
