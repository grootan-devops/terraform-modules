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

module "email" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "email"
  identity    = "dev.example.com"
}

output "dns_records" {
  description = "Create these records in the zone of the domain. AWS verifies the domain with them."
  value       = module.email.dns_records
}
