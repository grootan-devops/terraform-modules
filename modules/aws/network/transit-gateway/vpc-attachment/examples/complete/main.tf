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

provider "aws" {
  alias  = "network"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::111122223333:role/terraform"
  }
}

module "hub" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"
  providers = { aws = aws.network }

  application                = "platform"
  environment                = "prod"
  name                       = "hub"
  security_group_referencing = true
  route_tables               = ["shared"]

  attachments = {
    orders = {
      id           = module.attachment.id
      accept       = true
      route_table  = "shared"
      propagate_to = ["shared"]
    }
  }
}

module "ram" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.network }

  application = "platform"
  environment = "prod"
  name        = "network"

  shares = {
    hub = {
      resource_arns = [module.hub.arn]
      share_with    = ["444455556666"]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.1.0.0/16"
  ipv6        = { enabled = true }
  encryption  = "aws_key"

  subnets = {
    app = {
      type                = "isolated"
      cidr_blocks         = { eu-west-1a = "10.1.0.0/20", eu-west-1b = "10.1.16.0/20" }
      ipv6_subnet_numbers = { eu-west-1a = 0, eu-west-1b = 1 }
    }
    hub = {
      type                = "isolated"
      cidr_blocks         = { eu-west-1a = "10.1.255.0/28", eu-west-1b = "10.1.255.16/28" }
      ipv6_subnet_numbers = { eu-west-1a = 2, eu-west-1b = 3 }
    }
  }
}

module "attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "main"
  tags        = { Team = "orders" }

  transit_gateway_id         = module.hub.id
  vpc_id                     = module.vpc.id
  subnet_ids                 = module.vpc.subnet_ids_by_zone["hub"]
  allow_single_zone          = false
  appliance_mode             = false
  dns_support                = true
  ipv6_support               = true
  security_group_referencing = true

  routes = {
    route_table_ids              = { for key, id in module.vpc.route_table_ids : key => id if startswith(key, "app") }
    destination_cidr_blocks      = ["10.0.0.0/8"]
    destination_ipv6_cidr_blocks = ["2001:db8:100::/40"]
    destination_prefix_list_ids  = { offices = "pl-0123456789abcdef0" }
  }

  depends_on = [module.ram]
}

output "id" {
  description = "ID of the attachment. The network team puts it into attachments of the hub."
  value       = module.attachment.id
}

output "arn" {
  description = "ARN of the attachment."
  value       = module.attachment.arn
}
