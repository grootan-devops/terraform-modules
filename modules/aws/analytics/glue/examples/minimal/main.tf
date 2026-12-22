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

# The key comes from security/kms and the service role from the caller's IAM stack.
# Placeholder ARNs are shown here.
module "orders_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application      = "shop"
  environment      = "dev"
  name             = "orders"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  service_role_arn = "arn:aws:iam::111122223333:role/shop-dev-glue"

  catalog_databases = {
    orders_raw = {}
  }

  crawlers = {
    raw = {
      database_name = "orders_raw"
      s3_targets    = [{ path = "s3://shop-dev-data/raw/orders/" }]
    }
  }
}

output "crawler_names" {
  value = module.orders_catalog.crawler_names
}
