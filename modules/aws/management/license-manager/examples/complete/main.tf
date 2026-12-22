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

module "license_manager" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "licenses"

  configurations = {
    windows-server = {
      description           = "Windows Server Datacenter, counted per socket"
      license_counting_type = "Socket"
      license_count         = 8
      license_rules         = ["#minimumSockets=1", "#allowedTenancy=EC2-DedicatedHost"]
      tags                  = { Vendor = "microsoft" }
    }
    sql-enterprise = {
      description              = "SQL Server Enterprise, counted per vCPU with a hard limit"
      license_counting_type    = "vCPU"
      license_count            = 64
      license_count_hard_limit = true
      license_rules            = ["#minimumVcpus=4"]
    }
  }

  associations = {
    windows-golden-ami = {
      license_configuration_key = "windows-server"
      resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
    }
    sql-golden-ami = {
      license_configuration_key = "sql-enterprise"
      resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0fedcba9876543210"
    }
  }

  tags = {
    CostCentre = "licensing"
  }
}

output "license_configuration_arns" {
  value = module.license_manager.license_configuration_arns
}
