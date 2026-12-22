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

# The key comes from security/kms at the root of the stack.
module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application      = "shop"
  environment      = "dev"
  name             = "lake"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  data_lake_admins = ["arn:aws:iam::111122223333:role/lake-admin"]
}

output "catalog_arn" {
  value = module.lake.arn
}
