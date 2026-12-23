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

# Log bucket wired to the trail through storage/s3/standard. The bucket policy statements come from
# this module, so the bucket accepts CloudTrail delivery without a hand-written policy.
module "audit_trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "audit"
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  s3_bucket_name = "shop-prod-cloudtrail-logs"
  s3_key_prefix  = "trail"

  read_write_type = "All"
  data_events = {
    s3_object_bucket_arns = ["arn:aws:s3:::shop-prod-orders/"]
    lambda_function_arns  = ["arn:aws:lambda:us-east-1:111122223333:function:shop-prod-ingest"]
  }

  tags = {
    Team = "platform"
  }
}

module "log_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cloudtrail-logs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  policy_statements = module.audit_trail.bucket_policy_statements
}

output "trail_arn" {
  value = module.audit_trail.arn
}

output "log_bucket_arn" {
  value = module.log_bucket.arn
}
