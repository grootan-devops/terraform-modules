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

# The key comes from security/kms and the metastore role from security/iam-role,
# both created at the root of the stack. Placeholder ARNs are shown here.
module "security_lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"

  application                 = "shop"
  environment                 = "dev"
  kms_key_arn                 = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  meta_store_manager_role_arn = "arn:aws:iam::111122223333:role/shop-dev-security-lake-metastore"
}

output "s3_bucket_arn" {
  value = module.security_lake.s3_bucket_arn
}
