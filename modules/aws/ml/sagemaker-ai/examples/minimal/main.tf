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

# The key comes from security/kms and the subnets from the stack's VPC.
module "sagemaker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ml/sagemaker-ai?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "ml"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  network = {
    vpc_id             = "vpc-0a1b2c3d4e5f60708"
    subnet_ids         = ["subnet-0a1b2c3d", "subnet-1a2b3c4d"]
    security_group_ids = ["sg-0a1b2c3d"]
  }

  domain = {
    create             = true
    execution_role_arn = "arn:aws:iam::111122223333:role/sagemaker-domain"
  }
}

output "domain_id" {
  value = module.sagemaker.domain_id
}
