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

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine             = "postgres"
  engine_version     = "17"
  instance_class     = "db.t4g.medium"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  master_user = {
    name       = "dbadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-orders-db-AbCdEf"
  }
}
