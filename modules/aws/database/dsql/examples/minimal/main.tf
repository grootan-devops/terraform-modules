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
  description = "ARN of a customer managed symmetric key in this account whose key policy holds the Aurora DSQL statements from the module README (KP1 and KP2)."
  type        = string
}

# Single-Region cluster with deletion protection, the caller's key and the default-deny policy
# (connections only through a VPC endpoint).
module "dsql" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = var.kms_key_arn
}

output "cluster_arn" {
  description = "Cluster ARN, for consumer IAM policies (dsql:DbConnect)."
  value       = module.dsql.arn
}

output "vpc_endpoint_service_name" {
  description = "Service name for the interface VPC endpoint clients connect through."
  value       = module.dsql.vpc_endpoint_service_name
}

output "endpoint" {
  description = "Cluster endpoint <id>.dsql.us-east-1.on.aws."
  value       = module.dsql.endpoint
}
