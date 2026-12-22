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
  description = "ARN of a customer managed symmetric key in us-east-1 whose key policy (or the applying role's IAM policy) gives the applying role statement KP1 from the module README."
  type        = string
}

# On-demand table with PITR (35 days), deletion protection and the caller's key.
module "dynamodb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "orders"
  kms_key_arn = var.kms_key_arn

  key = {
    hash = { name = "pk", type = "S" }
  }
}

output "table_name" {
  description = "Table name."
  value       = module.dynamodb.name
}

output "table_arn" {
  description = "Table ARN."
  value       = module.dynamodb.arn
}
