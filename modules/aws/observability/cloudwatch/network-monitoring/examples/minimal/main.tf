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

module "network" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "net"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  internet_monitors = {
    web = { resource_arns = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"] }
  }
}
