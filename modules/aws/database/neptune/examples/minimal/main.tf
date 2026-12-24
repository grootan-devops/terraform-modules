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
  region = "eu-central-1"
}

module "graph" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "graph"
  engine_version     = "1.5.0.1"
  instance_class     = "db.serverless"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
