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
module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application                  = "shop"
  environment                  = "prod"
  name                         = "threat"
  kms_key_arn                  = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn          = "arn:aws:s3:::shop-prod-guardduty-findings"
  finding_publishing_frequency = "ONE_HOUR"

  features = {
    S3_DATA_EVENTS         = { status = "ENABLED" }
    EKS_AUDIT_LOGS         = { status = "ENABLED" }
    EBS_MALWARE_PROTECTION = { status = "ENABLED" }
    RDS_LOGIN_EVENTS       = { status = "ENABLED" }
    LAMBDA_NETWORK_LOGS    = { status = "ENABLED" }
    RUNTIME_MONITORING = {
      status = "ENABLED"
      additional_configuration = {
        EKS_ADDON_MANAGEMENT = "ENABLED"
        EC2_AGENT_MANAGEMENT = "ENABLED"
      }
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
  name        = "guardduty-findings"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  policy_statements = module.guardduty.bucket_policy_statements
}

output "features" {
  value = module.guardduty.features
}
