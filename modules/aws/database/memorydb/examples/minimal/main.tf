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

module "orders_db" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine_version     = "7.3"
  node_type          = "db.t4g.small"
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]

  users = {
    app = { access_string = "on ~orders:* -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info" }
  }
}
