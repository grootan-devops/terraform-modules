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

# One S3 gateway endpoint on the private route tables of an existing VPC.
module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "network"

  network = {
    vpc_id          = "vpc-0123456789abcdef0"
    route_table_ids = ["rtb-0123456789abcdef0"]
  }

  endpoints = {
    s3 = {
      service_name = "com.amazonaws.us-east-1.s3"
      type         = "Gateway"
      policy       = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = "*", Action = ["s3:GetObject", "s3:PutObject"], Resource = ["arn:aws:s3:::orders-dev-artifacts/*"] }] })
    }
  }
}

output "endpoint_ids" {
  value = module.endpoints.endpoint_ids
}
