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

module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "web"
  type               = "application"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  vpc_id             = "vpc-0123456789abcdef0"
  certificate_arn    = "arn:aws:acm:eu-west-1:111122223333:certificate/web"

  target_groups = { web = { port = 8080, health_path = "/health" } }
  listeners     = { https = { port = 443, forward_to = "web" } }
}
