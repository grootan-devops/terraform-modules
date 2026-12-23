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

# Delivery bucket wired through storage/s3/standard. Its policy statements come from this module.
module "config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"

  application          = "shop"
  environment          = "prod"
  name                 = "baseline"
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  delivery_bucket_name = "shop-prod-config-logs"
  delivery_key_prefix  = "config"
  sns_topic_arn        = "arn:aws:sns:us-east-1:111122223333:shop-prod-config-changes"

  recording = {
    all_supported                 = true
    include_global_resource_types = true
  }

  rules = {
    s3-public = {
      identifier     = "S3_BUCKET_PUBLIC_READ_PROHIBITED"
      description    = "No public read on buckets."
      resource_types = ["AWS::S3::Bucket"]
    }
    encrypted-volumes = {
      identifier     = "ENCRYPTED_VOLUMES"
      resource_types = ["AWS::EC2::Volume"]
    }
    mfa = {
      identifier = "IAM_USER_MFA_ENABLED"
    }
    cloudtrail-enabled = {
      identifier = "CLOUD_TRAIL_ENABLED"
    }
  }

  tags = {
    Team = "platform"
  }
}

module "config_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "config-logs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  policy_statements = module.config.bucket_policy_statements
}

output "rule_arns" {
  value = module.config.rule_arns
}
