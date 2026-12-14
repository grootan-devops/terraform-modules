terraform {
  required_version = ">= 1.9.0"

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

# The module always needs aws.replica. Without a replica, pass the default provider.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "data"
}

output "key_arn" {
  description = "ARN of the key."
  value       = module.kms.arn
}
