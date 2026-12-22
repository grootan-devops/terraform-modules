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

# Shares one subnet with one account in the same organization. In a real stack pass the subnet
# ARN from the network/vpc module's outputs; it must be known at plan time.
module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "network"
  environment = "dev"
  name        = "shared"

  shares = {
    subnets = {
      resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
      principals    = ["222222222222"]
    }
  }
}

output "share_arns" {
  value = module.ram.share_arns
}
