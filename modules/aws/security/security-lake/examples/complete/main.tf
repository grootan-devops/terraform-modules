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

# Security Lake with 365-day expiry, VPC flow and CloudTrail sources, and one
# data-access subscriber account. The subscriber account ID and external ID are placeholders.
module "security_lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"

  application                 = "shop"
  environment                 = "prod"
  kms_key_arn                 = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  meta_store_manager_role_arn = "arn:aws:iam::111122223333:role/shop-prod-security-lake-metastore"
  expiration_days             = 365

  log_sources = {
    VPC_FLOW = {
      regions = ["us-east-1"]
    }
    CLOUD_TRAIL = {
      regions = ["us-east-1"]
    }
  }

  subscribers = {
    analytics = {
      account_id  = "444455556666"
      external_id = "shop-prod-analytics-7f3c"
      sources     = ["VPC_FLOW", "CLOUD_TRAIL"]
      description = "Analytics account reads VPC flow and CloudTrail"
    }
  }

  tags = {
    CostCenter = "security"
  }
}

output "subscriber_endpoints" {
  value = module.security_lake.subscriber_endpoints
}
