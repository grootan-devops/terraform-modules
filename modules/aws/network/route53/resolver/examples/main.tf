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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/vendedlogs/route53resolver/platform-prod-*"] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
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

module "inbound_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-inbound"
  vpc_id      = module.hub_vpc.id

  ingress = {
    dns_udp   = { cidr_ipv4 = "192.168.0.0/16", protocol = "udp", from_port = 53, to_port = 53, description = "DNS from the data centre" }
    dns_tcp   = { cidr_ipv4 = "192.168.0.0/16", protocol = "tcp", from_port = 53, to_port = 53, description = "Large DNS answers for the data centre" }
    dns_https = { cidr_ipv4 = "192.168.0.0/16", protocol = "tcp", from_port = 443, to_port = 443, description = "DNS over HTTPS from the data centre" }
  }
}

module "outbound_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-outbound"
  vpc_id      = module.hub_vpc.id

  egress = {
    dns_udp   = { cidr_ipv4 = "192.168.0.0/24", protocol = "udp", from_port = 53, to_port = 53, description = "DNS to the data centre" }
    dns_tcp   = { cidr_ipv4 = "192.168.0.0/24", protocol = "tcp", from_port = 53, to_port = 53, description = "Large DNS answers of the data centre" }
    dns_https = { cidr_ipv4 = "192.168.0.0/24", protocol = "tcp", from_port = 443, to_port = 443, description = "DNS over HTTPS to the data centre" }
  }
}

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"
  kms_key_arn = module.kms.arn
  tags        = { Team = "network" }

  endpoints = {
    inbound = {
      direction          = "INBOUND"
      subnet_ids         = module.hub_vpc.subnet_ids["private"]
      security_group_ids = [module.inbound_security_group.id]
      protocols          = ["Do53", "DoH"]
      fixed_ips          = [{ ip = "10.0.0.10" }, { ip = "10.0.1.10" }]
      address_metrics    = true
    }
    outbound = {
      direction          = "OUTBOUND"
      subnet_ids         = module.hub_vpc.subnet_ids["private"]
      security_group_ids = [module.outbound_security_group.id]
      protocols          = ["Do53", "DoH"]
      target_metrics     = true
    }
  }

  rules = {
    corp = {
      domain_name = "corp.example.com"
      endpoint    = "outbound"
      targets     = [{ ip = "192.168.0.2" }, { ip = "192.168.0.3", protocol = "DoH" }]
      vpc_ids     = { hub = module.hub_vpc.id }
    }
    cloud = {
      domain_name = "cloud.corp.example.com"
      type        = "SYSTEM"
      vpc_ids     = { hub = module.hub_vpc.id }
    }
  }

  vpc_settings = {
    hub = { vpc_id = module.hub_vpc.id, dnssec_validation = true, reverse_dns = true }
  }

  query_logs = {
    create            = true
    vpc_ids           = { hub = module.hub_vpc.id }
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["inbound_unhealthy_addresses"]
    thresholds    = { outbound_capacity = 2 }
  }
}

module "private_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "platform"
  environment = "prod"
  name        = "cloud"
  domain_name = "cloud.corp.example.com"
  type        = "private"
  main_vpc    = { id = module.hub_vpc.id }

  records = {
    wiki = { description = "Wiki, also for the data centre through the inbound endpoint", name = "wiki", type = "A", values = ["10.0.0.50"] }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  shares = {
    dns = {
      resource_arns = [module.resolver.rule_arns["corp"], module.resolver.query_log_config_arn]
      share_with    = ["444455556666"]
    }
  }
}

module "workload_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "app"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.1.0.0/24", "eu-west-1b" = "10.1.1.0/24" }
    }
  }
}

module "workload_resolver" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "dns"
  encryption  = "aws_key"

  shared_rules = {
    corp = { rule_id = module.resolver.rule_ids["corp"], vpc_ids = { app = module.workload_vpc.id } }
  }

  shared_query_logs = {
    central = { config_id = module.resolver.query_log_config_id, vpc_ids = { app = module.workload_vpc.id } }
  }

  depends_on = [module.ram]
}
