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

module "security_hub_cspm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub-cspm?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "cspm"

  standards = ["arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"]
}

output "standards_subscription_arns" {
  value = module.security_hub_cspm.standards_subscription_arns
}
