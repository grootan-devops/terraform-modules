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

module "amplify" {
  source = "git::https://github.com/grootantech/terraform-modules.git//modules/aws/storage/amplify?ref=aws/amplify/v1.0.0"

  application = "core"
  environment = "dev"
  name        = "frontend"
  branches    = ["main"]
}

output "default_domain" {
  value = module.amplify.default_domain
}
