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
  region = "eu-central-1"
}

variable "zone_id" {
  description = "ID of the public Route 53 hosted zone for example.com."
  type        = string
}

variable "saml_metadata" {
  description = "SAML metadata XML of the VPN app in your login provider."
  type        = string
}

variable "self_service_saml_metadata" {
  description = "SAML metadata XML of the self-service portal app. Needed only if your login provider takes one reply URL per app."
  type        = string
}

variable "directory_id" {
  description = "ID of the directory in Directory Service."
  type        = string
}

variable "client_certificate_chain_arn" {
  description = "ARN of a certificate from your own certificate authority, imported into ACM by hand."
  type        = string
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-central-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-central-1:111122223333:*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-central-1:111122223333:platform-prod-network-alarms" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:*" }
}

module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "login"

  saml_providers = {
    vpn    = { metadata_document = var.saml_metadata }
    portal = { metadata_document = var.self_service_saml_metadata }
  }
}

module "connection_check" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application   = "platform"
  environment   = "prod"
  name          = "vpn-check"
  function_name = "AWSClientVPN-platform-prod-check"
  description   = "Allows or refuses each connection"
  runtime       = "nodejs24.x"
  kms_key_arn   = module.kms.arn
}

module "server_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vpn"
  domain_name = "vpn.example.com"
  zone_id     = var.zone_id
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  ipv6        = { enabled = true }
  kms_key_arn = module.kms.arn

  subnets = {
    vpn = {
      type                = "isolated"
      cidr_blocks         = { eu-central-1a = "10.20.0.0/27", eu-central-1b = "10.20.0.32/27" }
      ipv6_subnet_numbers = { eu-central-1a = 0, eu-central-1b = 1 }
    }
    app = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.20.1.0/24", eu-central-1b = "10.20.2.0/24" }
    }
    hub = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.20.3.0/28", eu-central-1b = "10.20.3.16/28" }
    }
  }
}

module "vpn_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vpn"
  vpc_id      = module.vpc.id

  egress = {
    app    = { security_group_id = module.app_security_group.id, from_port = 443 }
    dns    = { cidr_ipv4 = "10.20.0.2/32", protocol = "udp", from_port = 53 }
    office = { cidr_ipv4 = "10.30.0.0/16", from_port = 443 }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = {
    vpn = { security_group_id = module.vpn_security_group.id, from_port = 443 }
    hub = { cidr_ipv4 = "172.17.0.0/22", from_port = 443 }
  }
}

module "client_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "prod"
  name                   = "remote-access"
  tags                   = { CostCentre = "platform" }
  server_certificate_arn = module.server_certificate.arn
  client_cidr            = "172.16.0.0/22"

  authentication = {
    saml = {
      provider_arn              = module.login.saml_provider_arns["vpn"]
      self_service_provider_arn = module.login.saml_provider_arns["portal"]
    }
  }

  vpc = {
    id                 = module.vpc.id
    subnet_ids         = module.vpc.subnet_ids_by_zone["vpn"]
    security_group_ids = [module.vpn_security_group.id]
  }

  authorization_rules = {
    engineers = { cidr = "10.20.0.0/16", group_id = "engineers", description = "Engineers reach the VPC" }
    support   = { cidr = "10.30.0.0/16", group_id = "support", description = "Support reaches the office" }
    dns       = { cidr = "10.20.0.2/32", all_users = true, description = "Everybody may ask for names" }
  }

  routes = {
    office = { cidr = "10.30.0.0/16", description = "Office, behind the transit gateway" }
  }

  split_tunnel                  = true
  session_timeout_hours         = 10
  disconnect_on_session_timeout = true
  client_route_enforcement      = true
  login_banner                  = "Company systems. Your connection is logged."
  dns_servers                   = ["10.20.0.2"]
  transport_protocol            = "udp"
  vpn_port                      = 443
  self_service_portal           = true
  client_connect                = { lambda_arn = module.connection_check.arn }

  connection_logs = { create = true, retention_in_days = 30 }
  encryption      = "customer_key"
  kms_key_arn     = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { authentication_failures = 20, active_connections = 200 }
  }
}

module "client_vpn_dev" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "dev"
  name                   = "remote-access"
  server_certificate_arn = module.server_certificate.arn
  client_cidr            = "172.18.0.0/22"
  ip_types               = { endpoint = "dual-stack", traffic = "dual-stack" }
  authentication         = { saml = { provider_arn = module.login.saml_provider_arns["vpn"] } }
  allow_single_zone      = true

  vpc = {
    id                 = module.vpc.id
    subnet_ids         = { eu-central-1a = module.vpc.subnet_ids_by_zone["vpn"]["eu-central-1a"] }
    security_group_ids = [module.vpn_security_group.id]
  }

  authorization_rules = {
    engineers      = { cidr = "10.20.0.0/16", group_id = "engineers" }
    engineers-ipv6 = { cidr = module.vpc.ipv6_cidr_block, group_id = "engineers" }
  }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application  = "platform"
  environment  = "prod"
  name         = "hub"
  cidr_blocks  = ["10.255.0.0/24"]
  route_tables = ["shared"]

  attachments = {
    main = {
      id           = module.vpc_attachment.id
      route_table  = "shared"
      propagate_to = ["shared"]
    }
    remote-access = {
      id           = module.client_vpn_hub.transit_gateway_attachment_id
      type         = "client-vpn"
      route_table  = "shared"
      propagate_to = ["shared"]
    }
  }
}

module "vpc_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "main"
  transit_gateway_id = module.hub.id
  vpc_id             = module.vpc.id
  subnet_ids         = module.vpc.subnet_ids_by_zone["hub"]

  routes = {
    route_table_ids         = { app = module.vpc.route_table_ids["app"], vpn = module.vpc.route_table_ids["vpn"] }
    destination_cidr_blocks = ["172.17.0.0/22", "10.30.0.0/16"]
  }
}

module "client_vpn_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "prod"
  name                   = "admin-access"
  server_certificate_arn = module.server_certificate.arn
  client_cidr            = "172.17.0.0/22"

  authentication = {
    certificate      = { root_certificate_chain_arn = var.client_certificate_chain_arn }
    active_directory = { directory_id = var.directory_id }
  }

  transit_gateway = {
    id                 = module.hub.id
    availability_zones = ["eu-central-1a", "eu-central-1b"]
  }

  authorization_rules = {
    admins = { cidr = "10.20.0.0/16", group_id = "S-1-5-21-1111111111-2222222222-3333333333-1104" }
  }

  routes = {
    main = { cidr = "10.20.0.0/16" }
  }

  connection_logs = { create = true }
  encryption      = "aws_key"

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["crl_expiry"]
    thresholds    = { authentication_failures = 5 }
  }
}

output "client_vpn_endpoint_id" {
  description = "ID of the endpoint, to export the client file."
  value       = module.client_vpn.id
}

output "self_service_portal_url" {
  description = "Web page where people download the client and their client file."
  value       = module.client_vpn.self_service_portal_url
}
