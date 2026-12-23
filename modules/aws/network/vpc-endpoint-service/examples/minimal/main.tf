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

module "endpoint_service" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint-service?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"

  network_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/orders-prod-api/0123456789abcdef" }
  allowed_principals         = { spoke = "arn:aws:iam::444455556666:root" }
}

output "service_name" {
  description = "Name that consumers give in their endpoint."
  value       = module.endpoint_service.service_name
}
