terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_region" "current" {}

resource "terraform_data" "other" {
  input = data.aws_region.current.region
}

module "warehouse" {
  source = "../.."

  application        = "shop"
  environment        = "prod"
  name               = "reports"
  encryption         = "aws_key"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  vpc_routing        = false
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:warehouse-AbCdEf" }
  allowed_sources    = { arns = ["arn:aws:rds:us-east-1:111122223333:cluster:${terraform_data.other.id}"] }
  case_sensitive     = true

  data_access = {
    buckets       = { load = { arn = "arn:aws:s3:::${terraform_data.other.id}", write = true } }
    table_buckets = { lake = { arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/${terraform_data.other.id}", read = ["gold"] } }
    kms_key_arns  = ["arn:aws:kms:us-east-1:111122223333:key/${terraform_data.other.id}"]
  }
}
