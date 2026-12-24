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
  region = "eu-west-1"
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "documents"
  engine_version     = "8.0.3"
  instance_class     = "db.serverless"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-documents-AbCdEf" }
}
