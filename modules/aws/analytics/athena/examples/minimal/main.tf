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

# The key comes from security/kms and the results bucket from the caller's storage stack.
# Placeholder ARNs are shown here.
module "analytics_workgroup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application     = "shop"
  environment     = "dev"
  name            = "analysts"
  kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  output_location = "s3://shop-dev-athena-results/"
}

output "workgroup_name" {
  value = module.analytics_workgroup.workgroup_name
}
