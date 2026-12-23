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
  alias  = "data"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform-network"
  }
}

module "vpc_app" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"

  cidr_block            = "10.10.0.0/16"
  secondary_cidr_blocks = ["10.11.0.0/16"]
  ipv6                  = { enabled = true }
  encryption            = "aws_key"

  subnets = {
    private = {
      type                = "private"
      cidr_blocks         = { "us-east-1a" = "10.10.0.0/20", "us-east-1b" = "10.10.16.0/20" }
      ipv6_subnet_numbers = { "us-east-1a" = 0, "us-east-1b" = 1 }
    }
  }
}

module "vpc_tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "tools"

  cidr_block = "10.30.0.0/16"
  encryption = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.30.0.0/20", "us-east-1b" = "10.30.16.0/20" }
    }
  }
}

module "vpc_data" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  providers = { aws = aws.data }

  application = "shop"
  environment = "prod"
  name        = "data"

  cidr_block = "10.20.0.0/16"
  ipv6       = { enabled = true }
  encryption = "aws_key"

  subnets = {
    private = {
      type                = "private"
      cidr_blocks         = { "eu-west-1a" = "10.20.0.0/20", "eu-west-1b" = "10.20.16.0/20" }
      ipv6_subnet_numbers = { "eu-west-1a" = 0, "eu-west-1b" = 1 }
    }
  }
}

module "app_to_data" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"

  providers = { aws.accepter = aws.data }

  application = "shop"
  environment = "prod"
  name        = "app-to-data"
  tags        = { Team = "network" }

  requester = {
    vpc_id           = module.vpc_app.id
    cidr_blocks      = module.vpc_app.cidr_blocks
    ipv6_cidr_blocks = [module.vpc_app.ipv6_cidr_block]
    region           = "us-east-1"

    routes = {
      route_table_ids              = module.vpc_app.route_table_ids
      destination_cidr_blocks      = ["10.20.0.0/20", "10.20.16.0/20"]
      destination_ipv6_cidr_blocks = [module.vpc_data.ipv6_cidr_block]
    }
  }

  accepter = {
    vpc_id           = module.vpc_data.id
    cidr_blocks      = module.vpc_data.cidr_blocks
    ipv6_cidr_blocks = [module.vpc_data.ipv6_cidr_block]
    region           = "eu-west-1"
    accept           = true

    routes = { route_table_ids = module.vpc_data.route_table_ids }
  }

  dns_resolution = true
}

module "app_to_tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"

  providers = { aws.accepter = aws }

  application = "shop"
  environment = "prod"
  name        = "app-to-tools"

  requester = {
    vpc_id      = module.vpc_app.id
    cidr_blocks = module.vpc_app.cidr_blocks
    routes      = { route_table_ids = module.vpc_app.route_table_ids }
  }

  accepter = {
    vpc_id      = module.vpc_tools.id
    cidr_blocks = module.vpc_tools.cidr_blocks
    routes      = { route_table_ids = module.vpc_tools.route_table_ids }
  }
}

module "app_to_partner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"

  providers = { aws.accepter = aws }

  application = "shop"
  environment = "prod"
  name        = "app-to-partner"

  requester = {
    vpc_id      = module.vpc_app.id
    cidr_blocks = module.vpc_app.cidr_blocks
    routes      = { route_table_ids = module.vpc_app.route_table_ids }
  }

  accepter = {
    vpc_id      = "vpc-0123456789abcdef2"
    cidr_blocks = ["10.40.0.0/16"]
    account_id  = "777788889999"
    accept      = false
  }
}
