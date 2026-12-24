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

module "catalog_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "catalog"
  engine             = "aurora-mysql"
  engine_version     = "8.0.mysql_aurora.3.10.0"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  database_name      = "catalog"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-catalog-AbCdEf" }
  associated_roles   = { files = "arn:aws:iam::111122223333:role/shop-prod-catalog-files" }

  parameters = { aws_default_s3_role = "arn:aws:iam::111122223333:role/shop-prod-catalog-files" }

  logs = {
    create = true
    types  = ["audit", "error"]
  }
}
