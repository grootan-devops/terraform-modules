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

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "payments"
  environment = "dev"
  name        = "shub"
  account     = { create = true }

  # Required. A customer managed SYMMETRIC_DEFAULT key in this account, created with security/kms.
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d2b1c5e-7f1a-4b5e-9c3d-2a1b0c9d8e7f"
}

output "security_hub_arn" {
  value = module.security_hub.arn
}
