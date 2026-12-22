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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "data"
}

output "id" {
  description = "Key ID."
  value       = module.kms.id
}

output "arn" {
  description = "Key ARN. Pass it to kms_key_arn of other modules."
  value       = module.kms.arn
}

output "alias" {
  description = "Alias name."
  value       = module.kms.alias
}
