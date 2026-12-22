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

# The table bucket, its namespace and its key come from storage/s3tables (arn,
# namespaces, kms_key_arn). Placeholders are shown.
module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-table?ref=<version>"

  application      = "shop"
  environment      = "dev"
  name             = "orders"
  namespace        = "sales"
  table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

output "table_arn" {
  value = module.orders.arn
}
