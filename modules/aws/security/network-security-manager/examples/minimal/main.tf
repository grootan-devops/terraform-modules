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

# The VPC comes from network/vpc. Its ARN is passed to the scope.
module "nsm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/network-security-manager?ref=<version>"

  application = "shop"
  environment = "dev"

  scopes = {
    core = {
      vpc_arns = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0a1b2c3d4e5f67890"]
    }
  }
}

output "scope_arns" {
  value = module.nsm.scope_arns
}
