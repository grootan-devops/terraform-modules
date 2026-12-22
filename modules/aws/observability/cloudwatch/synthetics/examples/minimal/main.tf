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

# The key comes from security/kms and the artifact and script buckets from storage/s3,
# all created at the root of the stack. Placeholder ARNs and names are shown here.
module "homepage_canary" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/synthetics?ref=<version>"

  application          = "shop"
  environment          = "dev"
  name                 = "homepage"
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  artifact_s3_location = "s3://shop-dev-canary-artifacts/homepage"

  code = {
    s3_bucket = "shop-dev-canary-scripts"
    s3_key    = "homepage/canary.zip"
    handler   = "index.handler"
  }
}

output "canary_arn" {
  value = module.homepage_canary.arn
}
