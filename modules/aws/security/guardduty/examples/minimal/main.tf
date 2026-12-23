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

# The key comes from security/kms and the findings bucket from storage/s3/standard, both created at the
# root of the stack. Placeholder ARNs are shown here.
module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "threat"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn = "arn:aws:s3:::shop-dev-guardduty-findings"
}

output "detector_id" {
  value = module.guardduty.detector_id
}
