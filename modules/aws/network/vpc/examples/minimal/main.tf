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

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets logs.us-east-1.amazonaws.com use it for /aws/vpc/orders-dev-core/flow-logs (see the module README)."
  type        = string
}

# Three AZs, a regional NAT gateway in auto mode, flow logs on (90 days), default resources locked down.
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "core"
  kms_key_arn = var.kms_key_arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.id
}

output "private_subnet_ids" {
  description = "Private subnet IDs in AZ order."
  value       = module.vpc.subnet_ids["private"]
}
