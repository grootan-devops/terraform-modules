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

# In a real stack the buckets and keys come from storage/s3tables (arn, kms_key_arn), the
# table from storage/s3tables-table (arn), the boundary from your IAM baseline and the topic
# from integration/sns. A destination in another account needs bucket and key policies
# that name role_arn (see the module README). Placeholders are shown.
locals {
  source_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake"
  source_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  orders_table_arn  = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
  orders_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
  alerts_topic_arn  = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
}

module "lake_replication" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-replication?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "lake"
  kms_key_arn             = local.source_key_arn
  source_table_bucket_arn = local.source_bucket_arn

  destinations = {
    dr = {
      table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
      kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
    }
    eu = {
      table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake-eu"
      kms_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/4444abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  # Every table goes to dr. The orders table goes to dr and eu instead.
  bucket_replication = {
    create       = true
    destinations = ["dr"]
  }

  table_replications = {
    orders = {
      table_arn    = local.orders_table_arn
      destinations = ["dr", "eu"]
    }
  }

  role = {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
    source_kms_key_arns      = [local.orders_key_arn]
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
  }

  tags = {
    Team = "data"
  }
}

output "role_arn" {
  value = module.lake_replication.role_arn
}
