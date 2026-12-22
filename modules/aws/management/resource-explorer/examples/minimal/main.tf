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
  region = "eu-west-1"
}

module "resource_explorer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "search"
}

output "index_arn" {
  value = module.resource_explorer.index_arn
}
