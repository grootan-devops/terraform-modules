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

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"
  nat         = { mode = "regional" }

  subnets = {
    public   = { type = "public", cidr_blocks = { "us-east-1a" = "10.20.0.0/24", "us-east-1b" = "10.20.1.0/24" } }
    app      = { type = "private", cidr_blocks = { "us-east-1a" = "10.20.16.0/20", "us-east-1b" = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { "us-east-1a" = "10.20.64.0/24", "us-east-1b" = "10.20.65.0/24" } }
  }
}

module "reporting_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reporting"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"

  subnets = {
    reports = { type = "isolated", cidr_blocks = { "us-east-1a" = "10.30.0.0/24", "us-east-1b" = "10.30.1.0/24" } }
  }
}

locals {
  partners = {
    payments = "203.0.113.0/24"
    shipping = "198.51.100.0/24"
  }
}

module "load_balancer_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "load-balancer"
  description = "Public load balancer of the shop"
  vpc_id      = module.vpc.id
  tags        = { Team = "shop" }

  ingress = merge(
    {
      https      = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "HTTPS from everywhere" }
      https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443, description = "HTTPS from everywhere" }
    },
    { for partner, cidr in local.partners : "callback-${partner}" => { cidr_ipv4 = cidr, from_port = 8443, description = "Callbacks from ${partner}" } },
  )

  egress = {
    app = { security_group_id = module.app_security_group.id, from_port = 8080 }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = {
    load-balancer = { security_group_id = module.load_balancer_security_group.id, from_port = 8080 }
    cluster       = { self = true, protocol = "-1" }
    ping          = { cidr_ipv4 = module.vpc.cidr_block, protocol = "icmp", from_port = 8, to_port = 0 }
  }

  egress = merge(
    {
      database  = { security_group_id = module.database_security_group.id, from_port = 5432 }
      cluster   = { self = true, protocol = "-1" }
      telemetry = { cidr_ipv6 = "2001:db8::/32", protocol = "udp", from_port = 4317, to_port = 4318 }
    },
    { for partner, cidr in local.partners : "https-${partner}" => { cidr_ipv4 = cidr, from_port = 443, description = "HTTPS to ${partner}" } },
  )
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }

  rules_exclusive = true
}

module "agents_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "agents"
  vpc_id      = module.vpc.id

  egress = {
    s3 = { prefix_list_id = "pl-0123456789abcdef0", from_port = 443, description = "S3, a list that AWS maintains" }
  }

  vpc_associations = { reporting = module.reporting_vpc.id }
}
