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

# Placeholder ARNs. The key comes from security/kms, the registration role is created by the
# stack and must trust lakeformation.amazonaws.com, and the bucket belongs to the data platform.
module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "lake"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  data_lake_admins = ["arn:aws:iam::111122223333:role/lake-admin"]

  locations = {
    sales = {
      s3_arn   = "arn:aws:s3:::shop-prod-lake/sales"
      role_arn = "arn:aws:iam::111122223333:role/lake-registration"
    }
  }

  database_grants = {
    analysts = {
      principal_arn = "arn:aws:iam::111122223333:role/analyst"
      database_name = "sales"
      permissions   = ["DESCRIBE"]
    }
  }

  table_grants = {
    analysts_select = {
      principal_arn = "arn:aws:iam::111122223333:role/analyst"
      database_name = "sales"
      table_name    = "orders"
      permissions   = ["SELECT"]
    }
  }

  location_grants = {
    analysts = {
      principal_arn = "arn:aws:iam::111122223333:role/analyst"
      location_arn  = "arn:aws:s3:::shop-prod-lake/sales"
    }
  }
}

output "location_arns" {
  value = module.lake.location_arns
}
