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

module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/cluster?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine_version     = "9.1"
  node_type          = "cache.t4g.small"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  users = {
    app = { access_string = "on ~* +@all" }
  }
}
