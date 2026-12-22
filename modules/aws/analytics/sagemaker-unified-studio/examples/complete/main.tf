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

# Placeholder ARNs. The key comes from security/kms and both roles are created by the stack with a
# trust policy for datazone.amazonaws.com.
module "studio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/sagemaker-unified-studio?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "analytics"
  description               = "Analytics domain for the shop data platform."
  kms_key_arn               = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  domain_execution_role_arn = "arn:aws:iam::111122223333:role/datazone-domain-execution"
  service_role_arn          = "arn:aws:iam::111122223333:role/datazone-service"

  user_assignment = "AUTOMATIC"

  tags = {
    Team = "data-platform"
  }
}

output "domain_id" {
  value = module.studio.id
}
