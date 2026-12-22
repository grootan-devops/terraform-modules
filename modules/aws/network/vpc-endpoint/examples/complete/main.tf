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

# Production shape: Secrets Manager and SSM as interface endpoints across two Availability Zones with
# scoped policies, plus S3 and DynamoDB gateway endpoints on the private route tables.
module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "network"

  network = {
    vpc_id          = "vpc-0123456789abcdef0"
    subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    route_table_ids = ["rtb-0123456789abcdef0", "rtb-0123456789abcdef1"]
  }

  endpoints = {
    secretsmanager = {
      service_name       = "com.amazonaws.us-east-1.secretsmanager"
      type               = "Interface"
      policy             = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::111122223333:role/orders-api" }, Action = ["secretsmanager:GetSecretValue"], Resource = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-prod-*" }] })
      security_group_ids = ["sg-0123456789abcdef0"]
    }

    ssm = {
      service_name       = "com.amazonaws.us-east-1.ssm"
      type               = "Interface"
      policy             = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::111122223333:role/orders-api" }, Action = ["ssm:GetParameter", "ssm:GetParameters"], Resource = "arn:aws:ssm:us-east-1:111122223333:parameter/orders/prod/*" }] })
      security_group_ids = ["sg-0123456789abcdef0"]
      tags               = { Team = "platform" }
    }

    s3 = {
      service_name = "com.amazonaws.us-east-1.s3"
      type         = "Gateway"
      policy       = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::111122223333:role/orders-api" }, Action = ["s3:GetObject"], Resource = "arn:aws:s3:::orders-prod-artifacts/*" }] })
    }

    dynamodb = {
      service_name = "com.amazonaws.us-east-1.dynamodb"
      type         = "Gateway"
      policy       = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::111122223333:role/orders-api" }, Action = ["dynamodb:GetItem", "dynamodb:Query"], Resource = "arn:aws:dynamodb:us-east-1:111122223333:table/orders-prod-*" }] })
    }
  }

  tags = {
    Owner = "platform"
  }
}

output "dns_entries" {
  value = module.endpoints.dns_entries
}
