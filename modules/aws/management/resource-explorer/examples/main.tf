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

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  organization = "arn:aws:organizations::123456789012:organization/o-exampleorgid"
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "search"
  tags        = { Team = "platform" }

  index_type    = "AGGREGATOR"
  other_regions = ["eu-central-1", "eu-west-1", "us-west-2"]

  views = {
    all = {
      default = true
    }

    production = {
      filter       = "tag:Environment=prod"
      include_tags = true
    }

    untagged = {
      filter = "-tag.key:Application"
    }

    servers = {
      filter       = "service:ec2 resourcetype:ec2:instance"
      include_tags = false
    }

    organization = {
      scope = local.organization
    }
  }
}

module "search_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"
  providers = { aws = aws.workload }

  application = "orders"
  environment = "prod"
  name        = "search"

  index_type    = "AGGREGATOR"
  other_regions = ["eu-central-1", "eu-west-1", "us-west-2"]
}

module "share_view" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "search"

  shares = {
    organization-view = {
      resource_arns = [module.search.view_arns["organization"]]
      share_with    = [local.organization]
    }
  }
}

output "view_arns" {
  description = "Views, for aws resource-explorer-2 search --view-arn."
  value       = module.search.view_arns
}
