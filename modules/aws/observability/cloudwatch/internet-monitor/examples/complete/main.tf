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

# The log bucket is created by the caller (for example storage/s3 at the stack root).
module "internet_monitor" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/internet-monitor?ref=<version>"

  application                   = "shop"
  environment                   = "prod"
  name                          = "web"
  resources                     = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"]
  traffic_percentage_to_monitor = 50
  max_city_networks_to_monitor  = 500
  status                        = "ACTIVE"

  internet_measurements_s3 = {
    bucket_name         = "shop-prod-internet-measurements"
    bucket_prefix       = "internet-monitor/"
    log_delivery_status = "ENABLED"
  }

  tags = {
    Team = "platform"
  }
}

output "monitor_arn" {
  value = module.internet_monitor.arn
}
