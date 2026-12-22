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

module "license_manager" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "licenses"

  configurations = {
    windows-server = { license_counting_type = "Socket", license_count = 4 }
  }
}

output "license_configuration_arns" {
  value = module.license_manager.license_configuration_arns
}
