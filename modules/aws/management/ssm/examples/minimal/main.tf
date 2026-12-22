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

module "ssm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/ssm?ref=<version>"

  application = "shop"
  environment = "dev"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  parameters = {
    "config/log-level" = { type = "String", value = "info" }
  }
}

output "log_level_path" {
  value = module.ssm.parameter_names["config/log-level"]
}
