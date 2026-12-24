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

module "servers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "servers"

  associations = {
    agent = {
      document = "AWS-UpdateSSMAgent"
      targets  = { all_nodes = true }
      schedule = "rate(14 days)"
    }
  }
}
