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

# The source bucket and its key come from storage/s3tables in this Region, the destination
# bucket and its key from storage/s3tables in the destination Region. Placeholders are shown.
module "lake_replication" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-replication?ref=<version>"

  application             = "shop"
  environment             = "dev"
  name                    = "lake"
  kms_key_arn             = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  source_table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake"

  destinations = {
    dr = {
      table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-dev-lake-dr"
      kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  bucket_replication = {
    create       = true
    destinations = ["dr"]
  }
}

output "role_arn" {
  value = module.lake_replication.role_arn
}
