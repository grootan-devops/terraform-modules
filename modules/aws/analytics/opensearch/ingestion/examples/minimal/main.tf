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

module "logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/ingestion?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "logs"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  source_data = { http = {} }

  sink = {
    domain = {
      arn      = "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-logs"
      endpoint = "https://vpc-shop-dev-logs-abc123.eu-west-1.es.amazonaws.com"
      index    = "logs-%%{yyyy.MM.dd}"
    }
  }

  failed_records = { bucket_arn = "arn:aws:s3:::shop-dev-failed" }

  network = {
    subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    security_group_ids = ["sg-0123456789abcdef0"]
  }
}
