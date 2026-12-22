terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The one Region in the account that holds the aggregator index. Every other Region runs its own
# instance of this module with the default LOCAL index.
provider "aws" {
  region = "eu-west-1"
}

module "resource_explorer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "search"

  index = { type = "AGGREGATOR" }

  views = {
    all-resources = {
      default_view = true
    }
    ec2-with-tags = {
      filters             = "service:ec2"
      included_properties = ["tags"]
      tags                = { Purpose = "inventory" }
    }
  }

  tags = {
    CostCentre = "platform"
  }
}

output "view_arns" {
  value = module.resource_explorer.view_arns
}
