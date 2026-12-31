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

module "groups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"
  tags        = { Team = "orders" }

  groups = {
    all = {
      description = "Everything of the orders app"
      match_tags  = { Application = ["orders"], Environment = ["prod"] }
    }

    servers = {
      description    = "Servers to patch"
      match_tags     = { Application = ["orders", "payments"], Patch = [] }
      resource_types = ["AWS::EC2::Instance"]
    }

    dedicated-hosts = {
      description = "Hosts for licenses that need them"

      configuration = {
        "AWS::EC2::HostManagement" = {
          allowed-host-families                = ["m7i"]
          any-host-based-license-configuration = ["true"]
          auto-allocate-host                   = ["true"]
          auto-release-host                    = ["true"]
        }

        "AWS::ResourceGroups::Generic" = {
          allowed-resource-types = ["AWS::EC2::Host"]
          deletion-protection    = ["UNLESS_EMPTY"]
        }
      }

      resource_arns = { first = "arn:aws:ec2:us-east-1:111122223333:dedicated-host/h-0123456789abcdef0" }
    }
  }
}

resource "aws_ssm_maintenance_window" "sunday" {
  name     = "orders-prod-patch"
  schedule = "cron(0 3 ? * SUN *)"
  duration = 3
  cutoff   = 1
}

resource "aws_ssm_maintenance_window_target" "servers" {
  window_id     = aws_ssm_maintenance_window.sunday.id
  name          = "orders-servers"
  resource_type = "RESOURCE_GROUP"

  targets {
    key    = "resource-groups:Name"
    values = [module.groups.group_names["servers"]]
  }
}

output "group_arns" {
  description = "ARN of each group."
  value       = module.groups.group_arns
}
