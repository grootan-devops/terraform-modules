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
  alias  = "us_east_1"
  region = "us-east-1"
}

provider "aws" {
  alias  = "workload"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "hub_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "hub"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
  }
}

module "shop_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.1.0.0/24", "eu-west-1b" = "10.1.1.0/24" }
    }
  }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "platform"
  environment = "prod"
  name        = "internal"
  domain_name = "internal.example.com"
  type        = "private"
  main_vpc    = { id = module.hub_vpc.id }

  records = {
    wiki = { description = "Wiki for all teams", name = "wiki", type = "A", values = ["10.0.0.20"] }
  }
}

module "outbound_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-outbound"
  vpc_id      = module.hub_vpc.id

  egress = {
    dns_udp = { cidr_ipv4 = "192.168.0.0/24", protocol = "udp", from_port = 53, to_port = 53, description = "DNS to the data centre" }
    dns_tcp = { cidr_ipv4 = "192.168.0.0/24", protocol = "tcp", from_port = 53, to_port = 53, description = "Large DNS answers of the data centre" }
  }
}

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"
  encryption  = "aws_key"
  query_logs  = { create = true }

  endpoints = {
    outbound = {
      direction          = "OUTBOUND"
      subnet_ids         = module.hub_vpc.subnet_ids["private"]
      security_group_ids = [module.outbound_security_group.id]
    }
  }

  rules = {
    corp = { domain_name = "corp.example.com", endpoint = "outbound", targets = [{ ip = "192.168.0.10" }, { ip = "192.168.0.11" }] }
  }
}

module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  rule_groups = {
    baseline = {
      rules = {
        blocked = { priority = 100, action = "ALERT", domains = ["example.net", "*.example.net"] }
      }
    }
  }
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shared"
  vpc_id      = module.hub_vpc.id
  subnet_ids  = module.hub_vpc.subnet_ids["private"]

  security_group = {
    allowed_cidr_blocks = { all = "10.0.0.0/8" }
  }

  endpoints = {
    ssm = { service = "ssm" }
  }
}

module "dns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"

  application       = "platform"
  environment       = "prod"
  name              = "dns"
  tags              = { Team = "network" }
  private_zones     = { internal = module.zone.arn }
  resolver_rules    = module.resolver.rule_arns
  vpc_endpoints     = module.endpoints.arns
  query_log_configs = { all = module.resolver.query_log_config_arn }
  vpcs              = { hub = module.hub_vpc.id }

  firewall_rule_groups = {
    baseline = { arn = module.dns_firewall.rule_group_arns["baseline"], priority = 200 }
  }
}

module "share" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  shares = {
    profile = {
      resource_arns = [module.dns.arn]
      share_with    = ["444455556666"]
    }
  }
}

module "shop_dns" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"
  providers = { aws = aws.workload }

  application      = "shop"
  environment      = "prod"
  name             = "dns"
  existing_profile = { id = module.dns.id }
  vpcs             = { main = module.shop_vpc.id }

  depends_on = [module.share]
}
