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

# Findings bucket wired through storage/s3/standard. Its policy statements come from this module.
module "macie" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/macie?ref=<version>"

  application                  = "shop"
  environment                  = "prod"
  name                         = "sensitive"
  kms_key_arn                  = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn          = "arn:aws:s3:::shop-prod-macie-findings"
  findings_key_prefix          = "macie-findings"
  finding_publishing_frequency = "ONE_HOUR"

  classification_jobs = {
    monthly-customer-data = {
      job_type            = "SCHEDULED"
      account_id          = "111122223333"
      bucket_names        = ["shop-prod-customer-data"]
      sampling_percentage = 100
      description         = "Monthly scan of customer data buckets."
      schedule = {
        frequency   = "MONTHLY"
        monthly_day = 1
      }
    }
    onboarding-scan = {
      job_type            = "ONE_TIME"
      account_id          = "111122223333"
      bucket_names        = ["shop-prod-uploads"]
      sampling_percentage = 25
    }
  }

  tags = {
    Team = "security"
  }
}

module "findings_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "macie-findings"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  policy_statements = module.macie.bucket_policy_statements
}

output "job_ids" {
  value = module.macie.job_ids
}
