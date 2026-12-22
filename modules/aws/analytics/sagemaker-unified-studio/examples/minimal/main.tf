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

# The key and the execution role come from the stack. IAM Identity Center must be enabled in the Region.
module "studio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/sagemaker-unified-studio?ref=<version>"

  application               = "shop"
  environment               = "dev"
  name                      = "analytics"
  kms_key_arn               = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  domain_execution_role_arn = "arn:aws:iam::111122223333:role/datazone-domain-execution"
}

output "portal_url" {
  value = module.studio.portal_url
}
